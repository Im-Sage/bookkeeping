import 'package:bookkeeping/features/category/models/category_model.dart';
import 'package:bookkeeping/features/category/providers/category_provider.dart';
import 'package:bookkeeping/features/category/repositories/category_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCategoryRepository extends CategoryRepository {
  final List<CategoryModel> _items = [];

  @override
  Future<List<CategoryModel>> getActiveCategoriesByType(String type) async =>
      _items
          .where((item) => item.type == type && !item.isDeleted)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  Future<String> createCategory({
    required String name,
    required String type,
    String? icon,
  }) async {
    final trimmed = name.trim();
    if (_items.any((i) => !i.isDeleted && i.type == type && i.name == trimmed)) {
      throw StateError('同一类型下已存在该分类');
    }
    final id = 'cat-${_items.length + 1}';
    _items.add(
      CategoryModel(
        id: id,
        name: trimmed,
        type: type,
        sortOrder: _items.length,
        createdAt: DateTime(2026, 7, 11),
      ),
    );
    return id;
  }

  @override
  Future<void> updateCategorySortOrder(List<String> orderedIds) async {
    for (var i = 0; i < orderedIds.length; i++) {
      final index = _items.indexWhere((item) => item.id == orderedIds[i]);
      if (index != -1) {
        final old = _items[index];
        _items[index] = CategoryModel(
          id: old.id,
          name: old.name,
          type: old.type,
          sortOrder: i,
          createdAt: old.createdAt,
        );
      }
    }
  }
}

void main() {
  test('supports creating, duplicate detection and reordering categories', () async {
    final provider = CategoryProvider(repository: _FakeCategoryRepository());

    expect(await provider.create('餐饮', 'expense'), isNull);
    expect(await provider.create('交通', 'expense'), isNull);
    expect(await provider.create('餐饮', 'expense'), '同一类型下已存在该分类');
    expect(provider.expense.map((e) => e.name), ['餐饮', '交通']);

    expect(await provider.move('expense', 1, 0), isNull);
    expect(provider.expense.map((e) => e.name), ['交通', '餐饮']);
  });
}
