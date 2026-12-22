import 'package:bookkeeping/core/utils/money_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseAmountToCents', () {
    test('converts valid yuan strings to integer cents', () {
      expect(parseAmountToCents('12.50'), 1250);
      expect(parseAmountToCents('12.5'), 1250);
      expect(parseAmountToCents('12'), 1200);
      expect(parseAmountToCents('0.01'), 1);
      expect(parseAmountToCents(' 100.05 '), 10005);
    });

    test('rejects <= 0 by default and allows zero only when requested', () {
      expect(parseAmountToCents('0'), isNull);
      expect(parseAmountToCents('0.00'), isNull);
      expect(parseAmountToCents('-10'), isNull);
      expect(parseAmountToCents('0', allowZero: true), 0);
      expect(parseAmountToCents('0.00', allowZero: true), 0);
    });

    test('rejects malformed or overly precise input', () {
      expect(parseAmountToCents(''), isNull);
      expect(parseAmountToCents('1.234'), isNull);
      expect(parseAmountToCents('abc'), isNull);
      expect(parseAmountToCents('1.2.3'), isNull);
      expect(parseAmountToCents('1234567890123'), isNull);
    });
  });

  group('formatAmount & formatCentsPlain', () {
    test('formats cents with thousand separators and signs', () {
      expect(formatAmount(1250), '¥12.50');
      expect(formatAmount(-1250), '-¥12.50');
      expect(formatAmount(1250, signed: true), '+¥12.50');
      expect(formatAmount(0, signed: true), '¥0.00');
      expect(formatAmount(123456), '¥1,234.56');
    });

    test('formats cents to plain editable string', () {
      expect(formatCentsPlain(1250), '12.50');
      expect(formatCentsPlain(5), '0.05');
      expect(formatCentsPlain(0), '0.00');
    });
  });

  group('bps conversion', () {
    test('converts between annual percent string and integer bps', () {
      expect(parsePercentToBps('2.15'), 215);
      expect(parsePercentToBps('2.15%'), 215);
      expect(parsePercentToBps('2'), 200);
      expect(parsePercentToBps('2.1'), 210);
      expect(parsePercentToBps('0'), 0);
      expect(parsePercentToBps('0', allowZero: false), isNull);
      expect(parsePercentToBps('2.155'), isNull);
      expect(parsePercentToBps('-1.5'), isNull);
      expect(formatBpsAsPercent(215), '2.15%');
      expect(formatBpsAsPercent(200), '2.00%');
    });
  });

  group('calculateAccruedInterestCents', () {
    test('computes daily simple interest and clamps to maturity window', () {
      final start = DateTime(2026, 1, 1);
      final maturity = DateTime(2027, 1, 1);

      // Before start date -> 0
      expect(
        calculateAccruedInterestCents(
          principalCents: 10000000, // ¥100,000.00
          annualRateBps: 215, // 2.15%
          startDate: start,
          maturityDate: maturity,
          asOf: DateTime(2025, 12, 31),
        ),
        0,
      );

      // Exactly 365 days -> ¥2,150.00 = 215000 cents
      expect(
        calculateAccruedInterestCents(
          principalCents: 10000000,
          annualRateBps: 215,
          startDate: start,
          maturityDate: maturity,
          asOf: maturity,
        ),
        215000,
      );

      // After maturity -> capped at maturity date
      expect(
        calculateAccruedInterestCents(
          principalCents: 10000000,
          annualRateBps: 215,
          startDate: start,
          maturityDate: maturity,
          asOf: DateTime(2028, 1, 1),
        ),
        215000,
      );

      // 100 days at 2.15% on ¥100,000.00: 10000000 * 215 * 100 / 10000 / 365 = 58904.109... -> 58904
      expect(
        calculateAccruedInterestCents(
          principalCents: 10000000,
          annualRateBps: 215,
          startDate: start,
          maturityDate: maturity,
          asOf: DateTime(2026, 4, 11),
        ),
        58904,
      );
    });
  });
}
