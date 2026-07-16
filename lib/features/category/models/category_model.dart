class CategoryModel {
  const CategoryModel({
    this.id,
    required this.name,
    required this.type,
    this.icon,
    this.sortOrder = 0,
    this.isDeleted = false,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final String type;
  final String? icon;
  final int sortOrder;
  final bool isDeleted;
  final DateTime createdAt;

  factory CategoryModel.fromMap(Map<String, Object?> map) => CategoryModel(
    id: map['id'] as int?,
    name: map['name'] as String,
    type: map['type'] as String,
    icon: map['icon'] as String?,
    sortOrder: map['sort_order'] as int? ?? 0,
    isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
    createdAt: DateTime.parse(map['created_at'] as String),
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'type': type,
    'icon': icon,
    'sort_order': sortOrder,
    'is_deleted': isDeleted ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
  };
}
