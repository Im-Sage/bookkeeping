import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../transaction/models/transaction_model.dart';
import '../models/statistics_models.dart';

class StatisticsRepository {
  StatisticsRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  Future<StatisticsSnapshot> getStatistics({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final twelveMonthStart = DateTime(current.year, current.month - 11);
    final nextMonthStart = DateTime(current.year, current.month + 1);

    final rows = await _db
        .from('transactions')
        .select('type, amount_cents, occurred_at, category:categories!category_id(name)')
        .eq('is_deleted', false)
        .inFilter('type', [TransactionTypes.expense, TransactionTypes.income])
        .gte('occurred_at', twelveMonthStart.toUtc().toIso8601String())
        .lt('occurred_at', nextMonthStart.toUtc().toIso8601String());

    return aggregateTransactions(
      rows.map((row) {
        final category = row['category'];
        final categoryName = category is Map
            ? (category['name'] as String? ?? '未分类')
            : '未分类';
        return (
          type: row['type'] as String,
          amountCents: (row['amount_cents'] as num).toInt(),
          occurredAt: DateTime.parse(row['occurred_at'] as String).toLocal(),
          categoryName: categoryName,
        );
      }),
      now: current,
    );
  }

  /// Pure local-timezone aggregation of income/expense transactions.
  ///
  /// Strictly ignores `transfer` and `valuation_adjust` entries.
  static StatisticsSnapshot aggregateTransactions(
    Iterable<
      ({
        String type,
        int amountCents,
        DateTime occurredAt,
        String categoryName,
      })
    >
    rows, {
    required DateTime now,
  }) {
    final monthStart = DateTime(now.year, now.month);
    final nextMonthStart = DateTime(now.year, now.month + 1);
    final today = DateTime(now.year, now.month, now.day);
    final sevenDayStart = today.subtract(const Duration(days: 6));
    final tomorrow = today.add(const Duration(days: 1));

    var monthExpense = 0;
    var monthIncome = 0;
    final categoryTotals = <String, int>{};
    final dailyTotals = <String, int>{};
    final monthlyIncome = <String, int>{};
    final monthlyExpense = <String, int>{};

    String dayKey(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    String monthKey(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}';

    for (final row in rows) {
      if (row.type != TransactionTypes.income &&
          row.type != TransactionTypes.expense) {
        continue;
      }
      final dt = row.occurredAt.toLocal();
      final mKey = monthKey(dt);
      if (row.type == TransactionTypes.income) {
        monthlyIncome[mKey] = (monthlyIncome[mKey] ?? 0) + row.amountCents;
      } else {
        monthlyExpense[mKey] = (monthlyExpense[mKey] ?? 0) + row.amountCents;
      }

      final inCurrentMonth =
          !dt.isBefore(monthStart) && dt.isBefore(nextMonthStart);
      if (inCurrentMonth) {
        if (row.type == TransactionTypes.income) {
          monthIncome += row.amountCents;
        } else {
          monthExpense += row.amountCents;
          categoryTotals[row.categoryName] =
              (categoryTotals[row.categoryName] ?? 0) + row.amountCents;
        }
      }

      if (row.type == TransactionTypes.expense &&
          !dt.isBefore(sevenDayStart) &&
          dt.isBefore(tomorrow)) {
        final dKey = dayKey(dt);
        dailyTotals[dKey] = (dailyTotals[dKey] ?? 0) + row.amountCents;
      }
    }

    final categoryExpenses = categoryTotals.entries
        .map(
          (entry) => CategoryExpenseStat(
            categoryName: entry.key,
            totalCents: entry.value,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.totalCents.compareTo(a.totalCents);
        return cmp != 0 ? cmp : a.categoryName.compareTo(b.categoryName);
      });

    final dailyExpenses = List.generate(7, (index) {
      final date = sevenDayStart.add(Duration(days: index));
      return DailyExpenseStat(
        date: date,
        totalCents: dailyTotals[dayKey(date)] ?? 0,
      );
    });

    final monthlyFinances = List.generate(12, (index) {
      final month = DateTime(now.year, now.month - index);
      final key = monthKey(month);
      return MonthlyFinanceStat(
        month: month,
        incomeCents: monthlyIncome[key] ?? 0,
        expenseCents: monthlyExpense[key] ?? 0,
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
