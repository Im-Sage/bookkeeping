class TransactionTypes {
  TransactionTypes._();

  static const String expense = 'expense';
  static const String income = 'income';
  static const String transfer = 'transfer';
  static const String valuationAdjust = 'valuation_adjust';

  static String label(String type) {
    switch (type) {
      case expense:
        return '支出';
      case income:
        return '收入';
      case transfer:
        return '内部转账';
      case valuationAdjust:
        return '估值校准';
      default:
        return type;
    }
  }
}

class TransactionModel {
  const TransactionModel({
    this.id,
    required this.type,
    this.categoryId,
    this.fromAccountId,
    this.toAccountId,
    required this.amountCents,
    this.direction,
    this.note,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
    this.categoryName,
    this.fromAccountName,
    this.toAccountName,
    this.isDeleted = false,
  });

  final String? id;
  final String type;
  final String? categoryId;
  final String? fromAccountId;
  final String? toAccountId;
  final int amountCents;
  final String? direction;
  final String? note;
  final DateTime occurredAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? categoryName;
  final String? fromAccountName;
  final String? toAccountName;
  final bool isDeleted;

  bool get isExpense => type == TransactionTypes.expense;
  bool get isIncome => type == TransactionTypes.income;
  bool get isTransfer => type == TransactionTypes.transfer;
  bool get isValuationAdjust => type == TransactionTypes.valuationAdjust;

  factory TransactionModel.fromMap(Map<String, Object?> map) {
    final rawDeleted = map['is_deleted'];
    final isDeleted = rawDeleted is bool
        ? rawDeleted
        : (rawDeleted as num? ?? 0) == 1;

    String? nestedAccountName(Object? raw) {
      if (raw is! Map) return null;
      final name = raw['name'] as String?;
      final bank = (raw['bank_name'] as String?)?.trim();
      if (name == null || name.isEmpty) return null;
      if (bank == null || bank.isEmpty) return name;
      return '$bank · $name';
    }

    String? nestedCategoryName(Object? raw) {
      if (raw is Map) return raw['name'] as String?;
      return null;
    }

    return TransactionModel(
      id: map['id']?.toString(),
      type: map['type'] as String,
      categoryId: map['category_id']?.toString(),
      fromAccountId: map['from_account_id']?.toString(),
      toAccountId: map['to_account_id']?.toString(),
      amountCents: (map['amount_cents'] as num).toInt(),
      direction: map['direction'] as String?,
      note: map['note'] as String?,
      occurredAt: DateTime.parse(map['occurred_at'] as String).toLocal(),
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toLocal(),
      categoryName:
          map['category_name'] as String? ??
          nestedCategoryName(map['category']),
      fromAccountName:
          map['from_account_name'] as String? ??
          nestedAccountName(map['from_account']),
      toAccountName:
          map['to_account_name'] as String? ??
          nestedAccountName(map['to_account']),
      isDeleted: isDeleted,
    );
  }
}
