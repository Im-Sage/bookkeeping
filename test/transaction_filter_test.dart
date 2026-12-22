import 'package:bookkeeping/features/transaction/models/transaction_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('filter summary calculates income minus expense', () {
    const summary = FilterSummary(incomeCents: 10000, expenseCents: 2550);
    expect(summary.balanceCents, 7450);
  });

  test('filter can clear date range, type, category, account and keyword', () {
    final filter = TransactionFilter(
      startDate: DateTime(2026, 7, 1),
      endDate: DateTime(2026, 8, 1),
      type: 'expense',
      categoryId: 'cat-uuid-2',
      accountId: 'acc-uuid-1',
      keyword: '午饭',
    );
    final cleared = filter.copyWith(
      clearStartDate: true,
      clearEndDate: true,
      clearType: true,
      clearCategory: true,
      clearAccount: true,
      clearKeyword: true,
    );
    expect(cleared.startDate, isNull);
    expect(cleared.endDate, isNull);
    expect(cleared.type, isNull);
    expect(cleared.categoryId, isNull);
    expect(cleared.accountId, isNull);
    expect(cleared.keyword, isNull);
  });
}
