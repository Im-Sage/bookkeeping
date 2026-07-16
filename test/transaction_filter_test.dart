import 'package:bookkeeping/features/transaction/models/transaction_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('filter summary calculates income minus expense', () {
    const summary = FilterSummary(incomeCents: 10000, expenseCents: 2550);
    expect(summary.balanceCents, 7450);
  });

  test('filter can clear type, category and keyword', () {
    const filter = TransactionFilter(
      type: 'expense',
      categoryId: 2,
      keyword: '午饭',
    );
    final cleared = filter.copyWith(
      clearType: true,
      clearCategory: true,
      clearKeyword: true,
    );
    expect(cleared.type, isNull);
    expect(cleared.categoryId, isNull);
    expect(cleared.keyword, isNull);
  });
}
