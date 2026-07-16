class CategoryExpenseStat {
  const CategoryExpenseStat({
    required this.categoryName,
    required this.totalCents,
  });

  final String categoryName;
  final int totalCents;
}

class DailyExpenseStat {
  const DailyExpenseStat({required this.date, required this.totalCents});

  final DateTime date;
  final int totalCents;
}

class MonthlyFinanceStat {
  const MonthlyFinanceStat({
    required this.month,
    required this.incomeCents,
    required this.expenseCents,
  });

  final DateTime month;
  final int incomeCents;
  final int expenseCents;
  int get balanceCents => incomeCents - expenseCents;
}

class StatisticsSnapshot {
  const StatisticsSnapshot({
    required this.monthExpenseCents,
    required this.monthIncomeCents,
    required this.categoryExpenses,
    required this.dailyExpenses,
    required this.monthlyFinances,
  });

  final int monthExpenseCents;
  final int monthIncomeCents;
  final List<CategoryExpenseStat> categoryExpenses;
  final List<DailyExpenseStat> dailyExpenses;
  final List<MonthlyFinanceStat> monthlyFinances;
  int get monthBalanceCents => monthIncomeCents - monthExpenseCents;
}
