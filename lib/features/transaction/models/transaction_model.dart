class TransactionModel {
  const TransactionModel({
    this.id,
    required this.type,
    required this.categoryId,
    required this.amountCents,
    this.note,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
    this.categoryName,
    this.isDeleted = false,
  });

  final int? id;
  final String type;
  final int categoryId;
  final int amountCents;
  final String? note;
  final DateTime occurredAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? categoryName;
  final bool isDeleted;

  bool get isExpense => type == 'expense';

  factory TransactionModel.fromMap(Map<String, Object?> map) =>
      TransactionModel(
        id: map['id'] as int?,
        type: map['type'] as String,
        categoryId: map['category_id'] as int,
        amountCents: map['amount_cents'] as int,
        note: map['note'] as String?,
        occurredAt: DateTime.parse(map['occurred_at'] as String),
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: DateTime.parse(map['updated_at'] as String),
        categoryName: map['category_name'] as String?,
        isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'type': type,
    'category_id': categoryId,
    'amount_cents': amountCents,
    'note': note?.trim().isEmpty == true ? null : note?.trim(),
    'occurred_at': occurredAt.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'is_deleted': isDeleted ? 1 : 0,
  };

  TransactionModel copyWith({
    String? type,
    int? categoryId,
    int? amountCents,
    String? note,
    DateTime? occurredAt,
    DateTime? updatedAt,
  }) => TransactionModel(
    id: id,
    type: type ?? this.type,
    categoryId: categoryId ?? this.categoryId,
    amountCents: amountCents ?? this.amountCents,
    note: note ?? this.note,
    occurredAt: occurredAt ?? this.occurredAt,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    categoryName: categoryName,
    isDeleted: isDeleted,
  );
}
