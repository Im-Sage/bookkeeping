import 'package:bookkeeping/features/transaction/models/transaction_model.dart';
import 'package:bookkeeping/features/transaction/pages/transaction_list_page.dart';
import 'package:bookkeeping/shared/themes/app_theme.dart';
import 'package:bookkeeping/shared/utils/category_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CategoryIcons.resolve', () {
    test('prefers explicit iconKey over name keyword', () {
      expect(
        CategoryIcons.resolve(iconKey: 'cafe', name: '餐饮', type: 'expense'),
        Icons.local_cafe_rounded,
      );
    });

    test('matches Chinese category keywords and falls back by type', () {
      expect(
        CategoryIcons.resolve(name: '外卖午饭', type: 'expense'),
        Icons.restaurant_rounded,
      );
      expect(
        CategoryIcons.resolve(name: '月度工资', type: 'income'),
        Icons.payments_rounded,
      );
      expect(
        CategoryIcons.resolve(name: '未知类目', type: 'income'),
        Icons.south_west_rounded,
      );
      expect(
        CategoryIcons.resolve(name: '未知类目', type: 'expense'),
        Icons.north_east_rounded,
      );
    });
  });

  group('FinanceColors ThemeExtension', () {
    test('is registered on light and dark themes and supports copyWith/lerp', () {
      final light = AppTheme.lightTheme.extension<FinanceColors>();
      final dark = AppTheme.darkTheme.extension<FinanceColors>();

      expect(light, isNotNull);
      expect(dark, isNotNull);

      final overridden = light!.copyWith(income: const Color(0xFF00AA00));
      expect(overridden.income, const Color(0xFF00AA00));
      expect(overridden.expense, light.expense);

      final mid = light.lerp(dark, 0.5);
      expect(mid.income, isNot(light.income));
      expect(mid.chartPalette, hasLength(light.chartPalette.length));
    });
  });

  group('groupTransactionsByDay', () {
    test('groups descending by local day and excludes transfer/valuation from totals', () {
      final day1Late = DateTime(2026, 12, 23, 18, 0);
      final day1Early = DateTime(2026, 12, 23, 9, 0);
      final day2 = DateTime(2026, 12, 22, 12, 0);

      TransactionModel makeTx({
        required String id,
        required String type,
        required int amountCents,
        required DateTime occurredAt,
      }) => TransactionModel(
        id: id,
        type: type,
        amountCents: amountCents,
        occurredAt: occurredAt,
        createdAt: occurredAt,
        updatedAt: occurredAt,
      );

      final groups = groupTransactionsByDay([
        makeTx(id: '1', type: 'expense', amountCents: 3500, occurredAt: day1Late),
        makeTx(id: '2', type: 'transfer', amountCents: 50000, occurredAt: day1Late),
        makeTx(id: '3', type: 'income', amountCents: 10000, occurredAt: day1Early),
        makeTx(
          id: '4',
          type: 'valuation_adjust',
          amountCents: 8800,
          occurredAt: day2,
        ),
        makeTx(id: '5', type: 'expense', amountCents: 1200, occurredAt: day2),
      ]);

      expect(groups, hasLength(2));
      expect(groups[0].date, DateTime(2026, 12, 23));
      expect(groups[0].items, hasLength(3));
      expect(groups[0].incomeCents, 10000);
      expect(groups[0].expenseCents, 3500);

      expect(groups[1].date, DateTime(2026, 12, 22));
      expect(groups[1].items, hasLength(2));
      expect(groups[1].incomeCents, 0);
      expect(groups[1].expenseCents, 1200);
    });
  });
}
