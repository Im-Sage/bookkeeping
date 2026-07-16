import 'package:flutter/foundation.dart';

import '../models/category_model.dart';
import '../repositories/category_repository.dart';

class CategoryProvider extends ChangeNotifier {
  CategoryProvider({CategoryRepository? repository})
    : _repository = repository ?? CategoryRepository();
  final CategoryRepository _repository;
  List<CategoryModel> income = const [];
  List<CategoryModel> expense = const [];
  bool isLoading = false;
  Object? error;

  List<CategoryModel> byType(String type) =>
      type == 'income' ? income : expense;

  Future<void> load() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final values = await Future.wait([
        _repository.getIncomeCategories(),
        _repository.getExpenseCategories(),
      ]);
      income = values[0];
      expense = values[1];
    } catch (caught) {
      error = caught;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> create(String name, String type) =>
      _change(() => _repository.createCategory(name: name, type: type));
  Future<String?> rename(CategoryModel item, String name) =>
      _change(() => _repository.updateCategory(item.id!, name, item.type));
  Future<String?> delete(CategoryModel item) =>
      _change(() => _repository.softDeleteCategory(item.id!));

  Future<void> move(String type, int from, int to) async {
    final items = List<CategoryModel>.of(byType(type));
    if (to < 0 || to >= items.length) return;
    final item = items.removeAt(from);
    items.insert(to, item);
    await _repository.updateCategorySortOrder(
      items.map((item) => item.id!).toList(),
    );
    await load();
  }

  Future<String?> _change(Future<Object?> Function() action) async {
    try {
      await action();
      await load();
      return null;
    } catch (caught) {
      return caught is StateError ? caught.message : '操作失败，请重试';
    }
  }
}
