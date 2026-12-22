import 'dart:convert';
import 'dart:typed_data';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Validates legacy `bookkeeping_backup_*.json` files and reserves the
/// repository contract for Phase 2 Supabase migration & Phase 4 export.
class BackupRepository {
  BackupRepository();

  static const _notMigratedMessage =
      '本地 SQLite 已移除，云端备份导出与旧版 JSON 迁移将在 Phase 2 / Phase 4 接入 Supabase。';

  Future<BackupExport> createBackup() =>
      Future.error(StateError(_notMigratedMessage));

  Future<void> importBackupBytes(List<int> bytes) async {
    validateLegacyBackup(utf8.decode(bytes));
    throw StateError(_notMigratedMessage);
  }

  Future<void> clearTransactions() =>
      Future.error(StateError(_notMigratedMessage));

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
}
