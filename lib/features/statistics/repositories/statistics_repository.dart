import '../../../core/database/app_database.dart';
import '../models/statistics_models.dart';

class StatisticsRepository {
  StatisticsRepository({AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  Future<StatisticsSnapshot> getStatistics({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final db = await _appDatabase.database;
    final monthStart = DateTime(current.year, current.month);
    final nextMonthStart = DateTime(current.year, current.month + 1);
    final today = DateTime(current.year, current.month, current.day);
    final sevenDayStart = today.subtract(const Duration(days: 6));
    final tomorrow = today.add(const Duration(days: 1));
    final twelveMonthStart = DateTime(current.year, current.month - 11);

    final totals = await db.rawQuery(
      '''SELECT type, COALESCE(SUM(amount_cents), 0) AS total_cents
         FROM transactions
         WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
         GROUP BY type''',
      [monthStart.toIso8601String(), nextMonthStart.toIso8601String()],
    );
    var monthExpense = 0;
    var monthIncome = 0;
    for (final row in totals) {
      final total = (row['total_cents'] as num?)?.toInt() ?? 0;
      if (row['type'] == 'expense') monthExpense = total;
      if (row['type'] == 'income') monthIncome = total;
    }

    final categoryRows = await db.rawQuery(
      '''SELECT c.name AS category_name,
                SUM(t.amount_cents) AS total_cents
         FROM transactions t
         JOIN categories c ON c.id = t.category_id
         WHERE t.is_deleted = 0 AND t.type = 'expense'
           AND t.occurred_at >= ? AND t.occurred_at < ?
         GROUP BY t.category_id, c.name
         ORDER BY total_cents DESC, c.name ASC''',
      [monthStart.toIso8601String(), nextMonthStart.toIso8601String()],
    );
    final categoryExpenses = categoryRows
        .map(
          (row) => CategoryExpenseStat(
            categoryName: row['category_name'] as String,
            totalCents: (row['total_cents'] as num).toInt(),
          ),
        )
        .toList();

    final dailyRows = await db.rawQuery(
      '''SELECT substr(occurred_at, 1, 10) AS day,
                SUM(amount_cents) AS total_cents
         FROM transactions
         WHERE is_deleted = 0 AND type = 'expense'
           AND occurred_at >= ? AND occurred_at < ?
         GROUP BY day''',
      [sevenDayStart.toIso8601String(), tomorrow.toIso8601String()],
    );
    final dailyTotals = {
      for (final row in dailyRows)
        row['day'] as String: (row['total_cents'] as num).toInt(),
    };
    final dailyExpenses = List.generate(7, (index) {
      final date = sevenDayStart.add(Duration(days: index));
      final key = date.toIso8601String().substring(0, 10);
      return DailyExpenseStat(date: date, totalCents: dailyTotals[key] ?? 0);
    });

    final monthlyRows = await db.rawQuery(
      '''SELECT substr(occurred_at, 1, 7) AS month, type,
                SUM(amount_cents) AS total_cents
         FROM transactions
         WHERE is_deleted = 0 AND occurred_at >= ? AND occurred_at < ?
         GROUP BY month, type''',
      [twelveMonthStart.toIso8601String(), nextMonthStart.toIso8601String()],
    );
    final monthlyTotals = <String, Map<String, int>>{};
    for (final row in monthlyRows) {
      final month = row['month'] as String;
      monthlyTotals.putIfAbsent(month, () => {})[row['type'] as String] =
          (row['total_cents'] as num).toInt();
    }
    final monthlyFinances = List.generate(12, (index) {
      final month = DateTime(current.year, current.month - index);
      final key = '${month.year}-${month.month.toString().padLeft(2, '0')}';
      final values = monthlyTotals[key] ?? const {};
      return MonthlyFinanceStat(
        month: month,
        incomeCents: values['income'] ?? 0,
        expenseCents: values['expense'] ?? 0,
      );
    });

    return StatisticsSnapshot(
      monthExpenseCents: monthExpense,
      monthIncomeCents: monthIncome,
      categoryExpenses: categoryExpenses,
      dailyExpenses: dailyExpenses,
      monthlyFinances: monthlyFinances,
    );
  }
}
