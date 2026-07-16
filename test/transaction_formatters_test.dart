import 'package:bookkeeping/features/transaction/transaction_formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseAmountToCents', () {
    test('converts yuan input to integer cents', () {
      expect(parseAmountToCents('12.50'), 1250);
      expect(parseAmountToCents('12.5'), 1250);
      expect(parseAmountToCents('12'), 1200);
      expect(parseAmountToCents('0.01'), 1);
    });

    test('rejects malformed input', () {
      expect(parseAmountToCents(''), isNull);
      expect(parseAmountToCents('1.234'), isNull);
      expect(parseAmountToCents('abc'), isNull);
      expect(parseAmountToCents('1.2.3'), isNull);
    });
  });

  test('formatAmount keeps two decimal places and signs', () {
    expect(formatAmount(1250), '¥12.50');
    expect(formatAmount(-1250), '-¥12.50');
    expect(formatAmount(1250, signed: true), '+¥12.50');
    expect(formatAmount(123456), '¥1,234.56');
  });
}
