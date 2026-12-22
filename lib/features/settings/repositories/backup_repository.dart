import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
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
  const BackupExport({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

class ValidatedLegacyBackup {
  const ValidatedLegacyBackup({
    required this.categories,
    required this.transactions,
  });

  final List<Map<String, Object?>> categories;
  final List<Map<String, Object?>> transactions;

  int get activeTransactionCount =>
      transactions.where((item) => (item['is_deleted'] as int? ?? 0) == 0).length;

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

/// Validates legacy `bookkeeping_backup_*.json` files and migrates them
/// incrementally into Supabase via the atomic `import_legacy_backup` RPC.
class BackupRepository {
  BackupRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  Future<BackupExport> createBackup() => Future.error(
    StateError('新版全量 JSON / CSV 云端备份导出将在 Phase 4 提供。'),
  );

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
