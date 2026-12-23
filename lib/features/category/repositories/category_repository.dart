import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../models/category_model.dart';

class CategoryRepository {
  CategoryRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  Future<List<CategoryModel>> getActiveCategoriesByType(String type) async {
    final rows = await _db
        .from('categories')
        .select()
        .eq('type', type)
        .eq('is_deleted', false)
        .order('sort_order', ascending: true)
        .order('created_at', ascending: true);
    return rows
        .map((row) => CategoryModel.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<List<CategoryModel>> getByType(String type) =>
      getActiveCategoriesByType(type);

  Future<List<CategoryModel>> getAllActiveCategories() async {
    final rows = await _db
        .from('categories')
        .select()
        .eq('is_deleted', false)
        .order('type', ascending: true)
        .order('sort_order', ascending: true)
        .order('created_at', ascending: true);
    return rows
        .map((row) => CategoryModel.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<List<CategoryModel>> getExpenseCategories() =>
      getActiveCategoriesByType('expense');

  Future<List<CategoryModel>> getIncomeCategories() =>
      getActiveCategoriesByType('income');

  Future<String> createCategory({
    required String name,
    required String type,
    String? icon,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('分类名称不能为空');

    final existing = await _db
        .from('categories')
        .select('id')
        .eq('type', type)
        .eq('name', trimmed)
        .eq('is_deleted', false)
        .limit(1);
    if (existing.isNotEmpty) throw StateError('同一类型下已存在该分类');

    final maxRows = await _db
        .from('categories')
        .select('sort_order')
        .eq('type', type)
        .eq('is_deleted', false)
        .order('sort_order', ascending: false)
        .limit(1);
    final nextOrder = maxRows.isEmpty
        ? 0
        : ((maxRows.first['sort_order'] as num?)?.toInt() ?? -1) + 1;

    try {
      final inserted = await _db
          .from('categories')
          .insert({
            'name': trimmed,
            'type': type,
            'icon': icon,
            'sort_order': nextOrder,
            'is_deleted': false,
          })
          .select('id')
          .single();
      return inserted['id'] as String;
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        throw StateError('同一类型下已存在该分类');
      }
      rethrow;
    }
  }

  Future<void> updateCategory(
    String id,
    String name,
    String type, {
    String? icon,
    bool updateIcon = false,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('分类名称不能为空');

    final duplicate = await _db
        .from('categories')
        .select('id')
        .eq('type', type)
        .eq('name', trimmed)
        .eq('is_deleted', false)
        .neq('id', id)
        .limit(1);
    if (duplicate.isNotEmpty) throw StateError('同一类型下已存在该分类');

    final payload = <String, Object?>{
      'name': trimmed,
      if (updateIcon || icon != null) 'icon': icon,
    };

    try {
      await _db.from('categories').update(payload).eq('id', id);
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        throw StateError('同一类型下已存在该分类');
      }
      rethrow;
    }
  }

  Future<void> softDeleteCategory(String id) async {
    await _db.from('categories').update({'is_deleted': true}).eq('id', id);
  }

  Future<void> updateCategorySortOrder(List<String> orderedIds) async {
    await Future.wait([
      for (var i = 0; i < orderedIds.length; i++)
        _db
            .from('categories')
            .update({'sort_order': i})
            .eq('id', orderedIds[i]),
    ]);
  }
}
