import '../../../core/database/app_database.dart';
import '../models/category_model.dart';

class CategoryRepository {
  CategoryRepository({AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  Future<List<CategoryModel>> getActiveCategoriesByType(String type) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'categories',
      where: 'type = ? AND is_deleted = 0',
      whereArgs: [type],
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  Future<List<CategoryModel>> getByType(String type) =>
      getActiveCategoriesByType(type);

  Future<List<CategoryModel>> getAllActiveCategories() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'categories',
      where: 'is_deleted = 0',
      orderBy: 'type ASC, sort_order ASC, id ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  Future<int> createCategory({
    required String name,
    required String type,
  }) async {
    final db = await _appDatabase.database;
    final duplicate = await db.query(
      'categories',
      columns: ['id'],
      where: 'type = ? AND name = ? AND is_deleted = 0',
      whereArgs: [type, name.trim()],
      limit: 1,
    );
    if (duplicate.isNotEmpty) throw StateError('同一类型下已存在该分类');
    final maxRows = await db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS value FROM categories WHERE type = ? AND is_deleted = 0',
      [type],
    );
    final nextOrder = (maxRows.first['value'] as num).toInt() + 1;
    return db.insert('categories', {
      'name': name.trim(),
      'type': type,
      'sort_order': nextOrder,
      'is_deleted': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> updateCategory(int id, String name, String type) async {
    final db = await _appDatabase.database;
    final duplicate = await db.query(
      'categories',
      columns: ['id'],
      where: 'type = ? AND name = ? AND is_deleted = 0 AND id != ?',
      whereArgs: [type, name.trim(), id],
      limit: 1,
    );
    if (duplicate.isNotEmpty) throw StateError('同一类型下已存在该分类');
    await db.update(
      'categories',
      {'name': name.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> softDeleteCategory(int id) async {
    final db = await _appDatabase.database;
    await db.update(
      'categories',
      {'is_deleted': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateCategorySortOrder(List<int> orderedIds) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update(
          'categories',
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [orderedIds[i]],
        );
      }
    });
  }

  Future<List<CategoryModel>> getExpenseCategories() =>
      getActiveCategoriesByType('expense');
  Future<List<CategoryModel>> getIncomeCategories() =>
      getActiveCategoriesByType('income');
}
