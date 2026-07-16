import 'package:bookkeeping/features/statistics/models/statistics_models.dart';
import 'package:bookkeeping/features/statistics/providers/statistics_provider.dart';
import 'package:bookkeeping/features/statistics/repositories/statistics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStatisticsRepository extends StatisticsRepository {
  @override
  Future<StatisticsSnapshot> getStatistics({DateTime? now}) async {
    return const StatisticsSnapshot(
      monthExpenseCents: 1250,
      monthIncomeCents: 10000,
      categoryExpenses: [
        CategoryExpenseStat(categoryName: '餐饮', totalCents: 1250),
      ],
      dailyExpenses: [],
      monthlyFinances: [],
    );
  }
}

void main() {
  test('loads statistics and calculates the monthly balance', () async {
    final provider = StatisticsProvider(
      repository: _FakeStatisticsRepository(),
    );

    await provider.load();

    expect(provider.error, isNull);
    expect(provider.isLoading, isFalse);
    expect(provider.snapshot?.monthExpenseCents, 1250);
    expect(provider.snapshot?.monthBalanceCents, 8750);
    expect(provider.snapshot?.categoryExpenses.first.categoryName, '餐饮');
  });
}
