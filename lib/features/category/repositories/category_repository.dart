import '../models/category_model.dart';

/// Legacy stub kept compilable during Phase 1 after removing `sqflite`.
///
/// Phase 2 replaces every method with Supabase PostgREST queries + Realtime.
class CategoryRepository {
  CategoryRepository();

  static const _notMigratedMessage =
      '本地 SQLite 已移除，分类管理将在 Phase 2 接入 Supabase 云端数据库。';

  Future<List<CategoryModel>> getActiveCategoriesByType(String type) =>
      Future.error(StateError(_notMigratedMessage));

  Future<List<CategoryModel>> getByType(String type) =>
      getActiveCategoriesByType(type);

  Future<List<CategoryModel>> getAllActiveCategories() =>
      Future.error(StateError(_notMigratedMessage));

  Future<int> createCategory({
    required String name,
    required String type,
  }) =>
      Future.error(StateError(_notMigratedMessage));

  Future<void> updateCategory(int id, String name, String type) =>
      Future.error(StateError(_notMigratedMessage));

  Future<void> softDeleteCategory(int id) =>
      Future.error(StateError(_notMigratedMessage));

  Future<void> updateCategorySortOrder(List<int> orderedIds) =>
      Future.error(StateError(_notMigratedMessage));

  Future<List<CategoryModel>> getExpenseCategories() =>
      getActiveCategoriesByType('expense');

  Future<List<CategoryModel>> getIncomeCategories() =>
      getActiveCategoriesByType('income');
}
