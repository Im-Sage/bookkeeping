class CategoryModel {
  const CategoryModel({
    this.id,
    required this.name,
    required this.type,
    this.icon,
    this.sortOrder = 0,
    this.isDeleted = false,
    required this.createdAt,
    this.updatedAt,
  });

  final String? id;
  final String name;
  final String type;
  final String? icon;
  final int sortOrder;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? updatedAt;

  factory CategoryModel.fromMap(Map<String, Object?> map) {
    final rawDeleted = map['is_deleted'];
    final isDeleted = rawDeleted is bool
        ? rawDeleted
        : (rawDeleted as num? ?? 0) == 1;
    final rawUpdated = map['updated_at'] as String?;
    return CategoryModel(
      id: map['id']?.toString(),
      name: map['name'] as String,
      type: map['type'] as String,
      icon: map['icon'] as String?,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isDeleted: isDeleted,
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      updatedAt: rawUpdated == null ? null : DateTime.parse(rawUpdated).toLocal(),
    );
  }

  Map<String, Object?> toInsertMap() => {
    'name': name.trim(),
    'type': type,
    'icon': icon,
    'sort_order': sortOrder,
    'is_deleted': isDeleted,
  };
}
