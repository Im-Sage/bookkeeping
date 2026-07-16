import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BackupRepository {
  BackupRepository({AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  Future<BackupExport> createBackup() async {
    final db = await _appDatabase.database;
    final categories = await db.query('categories', orderBy: 'id ASC');
    final transactions = await db.query('transactions', orderBy: 'id ASC');
    final exportedAt = DateTime.now();
    final content = const JsonEncoder.withIndent('  ').convert({
      'app_version': '1.0.0',
      'exported_at': exportedAt.toIso8601String(),
      'categories': categories,
      'transactions': transactions,
    });
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(exportedAt);
    return BackupExport(
      fileName: 'bookkeeping_backup_$timestamp.json',
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
  }

  Future<void> importBackupBytes(List<int> bytes) async {
    final backup = _validateBackup(utf8.decode(bytes));
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('categories');
      for (final category in backup.categories) {
        await txn.insert('categories', category);
      }
      for (final transaction in backup.transactions) {
        await txn.insert('transactions', transaction);
      }
    });
  }

  Future<void> clearTransactions() async {
    final db = await _appDatabase.database;
    await db.transaction((txn) => txn.delete('transactions'));
  }

  _ValidatedBackup _validateBackup(String source) {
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
    return _ValidatedBackup(categories: categories, transactions: transactions);
  }

  bool _isIsoDate(Object? value) =>
      value is String && DateTime.tryParse(value) != null;
}

class BackupExport {
  const BackupExport({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

class _ValidatedBackup {
  const _ValidatedBackup({
    required this.categories,
    required this.transactions,
  });

  final List<Map<String, Object?>> categories;
  final List<Map<String, Object?>> transactions;
}
