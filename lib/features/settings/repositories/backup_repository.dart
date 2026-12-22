import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../../core/utils/money_utils.dart';
import '../../../core/utils/uuid_v5.dart';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LegacyMigrationResult {
  const LegacyMigrationResult({
    required this.categoriesInserted,
    required this.categoriesReused,
    required this.transactionsInserted,
    required this.transactionsSkipped,
    required this.balanceDeltaCents,
  });

  final int categoriesInserted;
  final int categoriesReused;
  final int transactionsInserted;
  final int transactionsSkipped;
  final int balanceDeltaCents;

  factory LegacyMigrationResult.fromMap(Map<String, Object?> map) =>
      LegacyMigrationResult(
        categoriesInserted: (map['categories_inserted'] as num?)?.toInt() ?? 0,
        categoriesReused: (map['categories_reused'] as num?)?.toInt() ?? 0,
        transactionsInserted:
            (map['transactions_inserted'] as num?)?.toInt() ?? 0,
        transactionsSkipped: (map['transactions_skipped'] as num?)?.toInt() ?? 0,
        balanceDeltaCents: (map['balance_delta_cents'] as num?)?.toInt() ?? 0,
      );
}

class BackupExport {
  const BackupExport({
    required this.fileName,
    required this.bytes,
    required this.mimeType,
    required this.extension,
  });

  final String fileName;
  final Uint8List bytes;
  final String mimeType;
  final String extension;
}

class ValidatedLegacyBackup {
  const ValidatedLegacyBackup({
    required this.categories,
    required this.transactions,
  });

  final List<Map<String, Object?>> categories;
  final List<Map<String, Object?>> transactions;

  int get activeTransactionCount => transactions
      .where((item) => (item['is_deleted'] as int? ?? 0) == 0)
      .length;

  int get deletedTransactionCount =>
      transactions.length - activeTransactionCount;

  DateTime? get earliestOccurredAt {
    DateTime? min;
    for (final tx in transactions) {
      final parsed = DateTime.parse(tx['occurred_at'] as String).toLocal();
      if (min == null || parsed.isBefore(min)) min = parsed;
    }
    return min;
  }

  DateTime? get latestOccurredAt {
    DateTime? max;
    for (final tx in transactions) {
      final parsed = DateTime.parse(tx['occurred_at'] as String).toLocal();
      if (max == null || parsed.isAfter(max)) max = parsed;
    }
    return max;
  }
}

/// Handles legacy `bookkeeping_backup_*.json` incremental migration and full
/// cloud JSON / CSV backup exports via Supabase + `file_selector`.
class BackupRepository {
  BackupRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  /// Exports all 5 Supabase tables into a versioned full JSON backup.
  Future<BackupExport> createBackup() async {
    final results = await Future.wait([
      _db.from('categories').select().order('created_at', ascending: true),
      _db.from('accounts').select().order('created_at', ascending: true),
      _db.from('transactions').select().order('occurred_at', ascending: true),
      _db.from('wealth_holdings').select().order('created_at', ascending: true),
      _db.from('asset_snapshots').select().order('snapshot_date', ascending: true),
    ]);
    final exportedAt = DateTime.now();
    final content = buildFullCloudJsonContent(
      exportedAt: exportedAt,
      categories: results[0],
      accounts: results[1],
      transactions: results[2],
      wealthHoldings: results[3],
      assetSnapshots: results[4],
    );
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(exportedAt);
    return BackupExport(
      fileName: 'light_bookkeeping_full_$timestamp.json',
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: 'application/json',
      extension: 'json',
    );
  }

  /// Exports all cloud transactions to UTF-8 BOM CSV (Excel friendly).
  Future<BackupExport> createTransactionsCsv() async {
    final rows = await _db
        .from('transactions')
        .select(
          'id, occurred_at, type, amount_cents, direction, note, is_deleted, '
          'category:categories!category_id(name), '
          'from_account:accounts!from_account_id(name, bank_name), '
          'to_account:accounts!to_account_id(name, bank_name)',
        )
        .order('occurred_at', ascending: false);

    final csv = buildTransactionsCsvContent(rows);
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return BackupExport(
      fileName: 'light_bookkeeping_transactions_$timestamp.csv',
      bytes: Uint8List.fromList(utf8.encode(csv)),
      mimeType: 'text/csv',
      extension: 'csv',
    );
  }

  static String buildFullCloudJsonContent({
    required DateTime exportedAt,
    required List<Map<String, dynamic>> categories,
    required List<Map<String, dynamic>> accounts,
    required List<Map<String, dynamic>> transactions,
    required List<Map<String, dynamic>> wealthHoldings,
    required List<Map<String, dynamic>> assetSnapshots,
  }) => const JsonEncoder.withIndent('  ').convert({
    'schema_version': '2.0.0',
    'exported_at': exportedAt.toUtc().toIso8601String(),
    'tables': {
      'categories': categories,
      'accounts': accounts,
      'transactions': transactions,
      'wealth_holdings': wealthHoldings,
      'asset_snapshots': assetSnapshots,
    },
  });

  static String buildTransactionsCsvContent(
    Iterable<Map<String, dynamic>> rows,
  ) {
    String escapeCsv(Object? raw) {
      final text = (raw ?? '').toString();
      if (text.contains(',') ||
          text.contains('"') ||
          text.contains('\n') ||
          text.contains('\r')) {
        return '"${text.replaceAll('"', '""')}"';
      }
      return text;
    }

    String formatAccount(Object? raw) {
      if (raw is! Map) return '';
      final name = (raw['name'] ?? '').toString();
      final bank = (raw['bank_name'] ?? '').toString().trim();
      return bank.isEmpty ? name : '$bank · $name';
    }

    final buffer = StringBuffer('\uFEFF');
    buffer.writeln(
      'id,occurred_at,type,category,from_account,to_account,amount_yuan,direction,note,is_deleted',
    );
    for (final row in rows) {
      final category = row['category'];
      final categoryName = category is Map ? category['name'] : '';
      final amountCents = (row['amount_cents'] as num?)?.toInt() ?? 0;
      buffer.writeln(
        [
          row['id'],
          row['occurred_at'],
          row['type'],
          categoryName,
          formatAccount(row['from_account']),
          formatAccount(row['to_account']),
          formatCentsPlain(amountCents),
          row['direction'] ?? '',
          row['note'] ?? '',
          row['is_deleted'] ?? false,
        ].map(escapeCsv).join(','),
      );
    }
    return buffer.toString();
  }

  /// Kept for backward compatibility with existing validation tests.
  Future<void> importBackupBytes(List<int> bytes) async {
    validateLegacyBackup(utf8.decode(bytes));
    throw StateError('请通过旧版备份迁移向导选择默认活期账户后导入。');
  }

  ValidatedLegacyBackup decodeAndValidateBytes(List<int> bytes) =>
      validateLegacyBackup(utf8.decode(bytes));

  /// Converts a validated legacy backup into the payload expected by
  /// PostgreSQL RPC `public.import_legacy_backup`.
  ///
  /// Deterministic UUID v5 seeds (strictly NO `exported_at`):
  /// - category:    `user_id + ':category:' + legacy_id`
  /// - transaction: `user_id + ':tx:' + legacy_id + ':' + created_at`
  static ({
    List<Map<String, Object?>> categories,
    List<Map<String, Object?>> transactions,
  }) buildLegacyMigrationPayload({
    required ValidatedLegacyBackup backup,
    required String userId,
  }) {
    String toUtcIso(String raw) => DateTime.parse(raw).toUtc().toIso8601String();

    final categoriesPayload = [
      for (final item in backup.categories)
        {
          'legacy_id': '${item['id']}',
          'id': UuidV5.legacyCategoryUuid(
            userId: userId,
            legacyId: item['id'] as int,
          ),
          'name': (item['name'] as String).trim(),
          'type': item['type'],
          'icon': item['icon'],
          'sort_order': item['sort_order'],
          'is_deleted': (item['is_deleted'] as int? ?? 0) == 1,
          'created_at': toUtcIso(item['created_at'] as String),
          'updated_at': toUtcIso(item['created_at'] as String),
        },
    ];

    final transactionsPayload = [
      for (final item in backup.transactions)
        {
          'id': UuidV5.legacyTransactionUuid(
            userId: userId,
            legacyId: item['id'] as int,
            createdAt: item['created_at'] as String,
          ),
          'type': item['type'],
          'legacy_category_id': '${item['category_id']}',
          'amount_cents': item['amount_cents'],
          'note': item['note'],
          'occurred_at': toUtcIso(item['occurred_at'] as String),
          'created_at': toUtcIso(item['created_at'] as String),
          'updated_at': toUtcIso(item['updated_at'] as String),
          'is_deleted': (item['is_deleted'] as int? ?? 0) == 1,
        },
    ];

    return (categories: categoriesPayload, transactions: transactionsPayload);
  }

  Future<LegacyMigrationResult> importLegacyBackup({
    required ValidatedLegacyBackup backup,
    required String userId,
    String? defaultAccountId,
    required bool recalculateBalance,
  }) async {
    final payload = buildLegacyMigrationPayload(
      backup: backup,
      userId: userId,
    );
    final raw = await _db.rpc(
      'import_legacy_backup',
      params: {
        'p_categories': payload.categories,
        'p_transactions': payload.transactions,
        'p_default_account_id': defaultAccountId,
        'p_recalculate_balance': recalculateBalance,
      },
    );
    return LegacyMigrationResult.fromMap(
      Map<String, Object?>.from(raw as Map),
    );
  }

  ValidatedLegacyBackup validateLegacyBackup(String source) {
    Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const BackupFormatException('文件不是有效的 JSON');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupFormatException('备份文件根节点格式错误');
    }
    for (final key in const [
      'app_version',
      'exported_at',
      'categories',
      'transactions',
    ]) {
      if (!decoded.containsKey(key)) {
        throw BackupFormatException('备份缺少字段：$key');
      }
    }
    if (decoded['app_version'] is! String ||
        decoded['exported_at'] is! String ||
        DateTime.tryParse(decoded['exported_at'] as String) == null) {
      throw const BackupFormatException('备份版本或导出时间格式错误');
    }
    final rawCategories = decoded['categories'];
    final rawTransactions = decoded['transactions'];
    if (rawCategories is! List || rawTransactions is! List) {
      throw const BackupFormatException('categories 和 transactions 必须是数组');
    }

    final categories = <Map<String, Object?>>[];
    final categoryIds = <int>{};
    for (final value in rawCategories) {
      if (value is! Map) {
        throw const BackupFormatException('分类数据格式错误');
      }
      final item = Map<String, Object?>.from(value);
      final id = item['id'];
      final name = item['name'];
      final type = item['type'];
      final sortOrder = item['sort_order'];
      final createdAt = item['created_at'];
      if (id is! int ||
          id <= 0 ||
          name is! String ||
          name.trim().isEmpty ||
          (type != 'income' && type != 'expense') ||
          sortOrder is! int ||
          createdAt is! String ||
          DateTime.tryParse(createdAt) == null ||
          !categoryIds.add(id)) {
        throw const BackupFormatException('分类字段无效或存在重复 ID');
      }
      final icon = item['icon'];
      final isDeleted = item['is_deleted'] ?? 0;
      if (icon != null && icon is! String) {
        throw const BackupFormatException('分类图标字段格式错误');
      }
      if (isDeleted is! int || (isDeleted != 0 && isDeleted != 1)) {
        throw const BackupFormatException('分类删除状态格式错误');
      }
      categories.add({
        'id': id,
        'name': name,
        'type': type,
        'icon': icon,
        'sort_order': sortOrder,
        'is_deleted': isDeleted,
        'created_at': createdAt,
      });
    }
    if (categories.isEmpty) {
      throw const BackupFormatException('备份中没有分类数据');
    }

    final transactions = <Map<String, Object?>>[];
    final transactionIds = <int>{};
    for (final value in rawTransactions) {
      if (value is! Map) {
        throw const BackupFormatException('交易数据格式错误');
      }
      final item = Map<String, Object?>.from(value);
      final id = item['id'];
      final type = item['type'];
      final categoryId = item['category_id'];
      final amountCents = item['amount_cents'];
      final note = item['note'];
      final occurredAt = item['occurred_at'];
      final createdAt = item['created_at'];
      final updatedAt = item['updated_at'];
      final isDeleted = item['is_deleted'] ?? 0;
      if (id is! int ||
          id <= 0 ||
          !transactionIds.add(id) ||
          (type != 'income' && type != 'expense') ||
          categoryId is! int ||
          !categoryIds.contains(categoryId) ||
          amountCents is! int ||
          amountCents <= 0 ||
          (note != null && note is! String) ||
          !_isIsoDate(occurredAt) ||
          !_isIsoDate(createdAt) ||
          !_isIsoDate(updatedAt)) {
        throw const BackupFormatException('交易字段无效或引用了不存在的分类');
      }
      if (isDeleted is! int || (isDeleted != 0 && isDeleted != 1)) {
        throw const BackupFormatException('交易删除状态格式错误');
      }
      final categoryType = categories.firstWhere(
        (category) => category['id'] == categoryId,
      )['type'];
      if (categoryType != type) {
        throw const BackupFormatException('交易类型与分类类型不一致');
      }
      transactions.add({
        'id': id,
        'type': type,
        'category_id': categoryId,
        'amount_cents': amountCents,
        'note': note,
        'occurred_at': occurredAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'is_deleted': isDeleted,
      });
    }
    return ValidatedLegacyBackup(
      categories: categories,
      transactions: transactions,
    );
  }

  bool _isIsoDate(Object? value) =>
      value is String && DateTime.tryParse(value) != null;
}
