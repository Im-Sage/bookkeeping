import 'package:bookkeeping/features/statistics/repositories/statistics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('aggregates ranking, 7-day zero-filled expenses and 12-month cashflow', () {
    final now = DateTime(2026, 12, 22, 12, 0);
    final snapshot = StatisticsRepository.aggregateTransactions([
      (
        type: 'expense',
        amountCents: 3000,
        occurredAt: DateTime(2026, 12, 22, 9, 0),
        categoryName: '餐饮',
      ),
      (
        type: 'expense',
        amountCents: 5000,
        occurredAt: DateTime(2026, 12, 20, 18, 0),
        categoryName: '交通',
      ),
      (
        type: 'income',
        amountCents: 20000,
        occurredAt: DateTime(2026, 12, 1, 10, 0),
        categoryName: '工资',
      ),
      // Should be excluded completely:
      (
        type: 'transfer',
        amountCents: 99999,
        occurredAt: DateTime(2026, 12, 22, 10, 0),
        categoryName: '未分类',
      ),
      (
        type: 'valuation_adjust',
        amountCents: 88888,
        occurredAt: DateTime(2026, 12, 22, 11, 0),
        categoryName: '未分类',
      ),
      // Previous month:
      (
        type: 'income',
        amountCents: 15000,
        occurredAt: DateTime(2026, 11, 5, 10, 0),
        categoryName: '工资',
      ),
    ], now: now);

    expect(snapshot.monthExpenseCents, 8000);
    expect(snapshot.monthIncomeCents, 20000);
    expect(snapshot.monthBalanceCents, 12000);
    expect(snapshot.categoryExpenses.map((e) => e.categoryName), ['交通', '餐饮']);
    expect(snapshot.dailyExpenses, hasLength(7));
    expect(snapshot.dailyExpenses.last.totalCents, 3000);
    expect(snapshot.dailyExpenses.first.totalCents, 0);
    expect(snapshot.monthlyFinances, hasLength(12));
    expect(snapshot.monthlyFinances[0].incomeCents, 20000);
    expect(snapshot.monthlyFinances[1].incomeCents, 15000);
  });
}
