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

  List<CategoryModel> get allActive => [...expense, ...income];

  List<CategoryModel> byType(String type) =>
      type == 'income' ? income : expense;

  void reset() {
    income = const [];
    expense = const [];
    isLoading = false;
    error = null;
    notifyListeners();
  }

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

  Future<String?> create(String name, String type, {String? icon}) => _change(
    () => _repository.createCategory(name: name, type: type, icon: icon),
  );

  Future<String?> rename(
    CategoryModel item,
    String name, {
    String? icon,
    bool updateIcon = false,
  }) => _change(
    () => _repository.updateCategory(
      item.id!,
      name,
      item.type,
      icon: icon,
      updateIcon: updateIcon,
    ),
  );

  Future<String?> delete(CategoryModel item) =>
      _change(() => _repository.softDeleteCategory(item.id!));

  Future<String?> move(String type, int from, int to) async {
    final items = List<CategoryModel>.of(byType(type));
    if (to < 0 || to >= items.length) return null;
    final item = items.removeAt(from);
    items.insert(to, item);
    return _change(
      () => _repository.updateCategorySortOrder(
        items.map((item) => item.id!).toList(),
      ),
    );
  }

  Future<String?> _change(Future<Object?> Function() action) async {
    try {
      await action();
      await load();
      return null;
    } catch (caught) {
      return caught is StateError ? caught.message : '操作失败：$caught';
    }
  }
}
