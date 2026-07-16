class TransactionFilter {
  const TransactionFilter({
    this.startDate,
    this.endDate,
    this.type,
    this.categoryId,
    this.keyword,
  });
  final DateTime? startDate;
  final DateTime? endDate;
  final String? type;
  final int? categoryId;
  final String? keyword;

  TransactionFilter copyWith({
    DateTime? startDate,
    DateTime? endDate,
    String? type,
    int? categoryId,
    String? keyword,
    bool clearType = false,
    bool clearCategory = false,
    bool clearKeyword = false,
  }) => TransactionFilter(
    startDate: startDate ?? this.startDate,
    endDate: endDate ?? this.endDate,
    type: clearType ? null : type ?? this.type,
    categoryId: clearCategory ? null : categoryId ?? this.categoryId,
    keyword: clearKeyword ? null : keyword ?? this.keyword,
  );
}

class FilterSummary {
  const FilterSummary({required this.incomeCents, required this.expenseCents});
  final int incomeCents;
  final int expenseCents;
  int get balanceCents => incomeCents - expenseCents;
}
