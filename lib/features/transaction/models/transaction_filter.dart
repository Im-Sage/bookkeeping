class TransactionFilter {
  const TransactionFilter({
    this.startDate,
    this.endDate,
    this.type,
    this.categoryId,
    this.accountId,
    this.keyword,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final String? type;
  final String? categoryId;
  final String? accountId;
  final String? keyword;

  TransactionFilter copyWith({
    DateTime? startDate,
    DateTime? endDate,
    String? type,
    String? categoryId,
    String? accountId,
    String? keyword,
    bool clearStartDate = false,
    bool clearEndDate = false,
    bool clearType = false,
    bool clearCategory = false,
    bool clearAccount = false,
    bool clearKeyword = false,
  }) => TransactionFilter(
    startDate: clearStartDate ? null : startDate ?? this.startDate,
    endDate: clearEndDate ? null : endDate ?? this.endDate,
    type: clearType ? null : type ?? this.type,
    categoryId: clearCategory ? null : categoryId ?? this.categoryId,
    accountId: clearAccount ? null : accountId ?? this.accountId,
    keyword: clearKeyword ? null : keyword ?? this.keyword,
  );
}

class FilterSummary {
  const FilterSummary({required this.incomeCents, required this.expenseCents});

  final int incomeCents;
  final int expenseCents;
  int get balanceCents => incomeCents - expenseCents;
}
