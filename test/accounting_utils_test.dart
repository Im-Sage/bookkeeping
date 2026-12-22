import 'package:bookkeeping/core/utils/accounting_utils.dart';
import 'package:bookkeeping/features/transaction/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('applyTransactionToBalances & summarizeAccounts', () {
    test('transfer between checking and wealth keeps total assets unchanged', () {
      final initial = <String, ({String type, int balanceCents})>{
        'checking': (type: 'cash_checking', balanceCents: 100000),
        'deposit': (type: 'fixed_deposit', balanceCents: 50000),
      };

      final after = applyTransactionToBalances(
        accounts: initial,
        type: 'transfer',
        fromAccountId: 'checking',
        toAccountId: 'deposit',
        amountCents: 30000,
      );

      expect(after['checking']!.balanceCents, 70000);
      expect(after['deposit']!.balanceCents, 80000);

      final beforeSummary = summarizeAccounts([
        (
          type: initial['checking']!.type,
          balanceCents: initial['checking']!.balanceCents,
          isLiquid: true,
          isDeleted: false,
        ),
        (
          type: initial['deposit']!.type,
          balanceCents: initial['deposit']!.balanceCents,
          isLiquid: false,
          isDeleted: false,
        ),
      ]);
      final afterSummary = summarizeAccounts([
        (
          type: after['checking']!.type,
          balanceCents: after['checking']!.balanceCents,
          isLiquid: true,
          isDeleted: false,
        ),
        (
          type: after['deposit']!.type,
          balanceCents: after['deposit']!.balanceCents,
          isLiquid: false,
          isDeleted: false,
        ),
      ]);

      expect(afterSummary.totalAssetsCents, beforeSummary.totalAssetsCents);
      expect(afterSummary.netWorthCents, beforeSummary.netWorthCents);
      expect(afterSummary.liquidAssetsCents, 70000);
      expect(afterSummary.wealthAssetsCents, 80000);
    });

    test('paying credit card reduces cash and liability while keeping net worth unchanged', () {
      final initial = <String, ({String type, int balanceCents})>{
        'checking': (type: 'cash_checking', balanceCents: 100000),
        'card': (type: 'liability', balanceCents: 25000),
      };

      final after = applyTransactionToBalances(
        accounts: initial,
        type: 'transfer',
        fromAccountId: 'checking',
        toAccountId: 'card',
        amountCents: 15000,
      );

      expect(after['checking']!.balanceCents, 85000);
      expect(after['card']!.balanceCents, 10000);

      final beforeSummary = summarizeAccounts([
        (type: 'cash_checking', balanceCents: 100000, isLiquid: true, isDeleted: false),
        (type: 'liability', balanceCents: 25000, isLiquid: false, isDeleted: false),
      ]);
      final afterSummary = summarizeAccounts([
        (type: 'cash_checking', balanceCents: 85000, isLiquid: true, isDeleted: false),
        (type: 'liability', balanceCents: 10000, isLiquid: false, isDeleted: false),
      ]);

      expect(beforeSummary.netWorthCents, 75000);
      expect(afterSummary.netWorthCents, 75000);
    });

    test('credit card expense increases liability and refund decreases liability', () {
      final initial = <String, ({String type, int balanceCents})>{
        'card': (type: 'liability', balanceCents: 10000),
      };

      final afterSpend = applyTransactionToBalances(
        accounts: initial,
        type: 'expense',
        fromAccountId: 'card',
        amountCents: 5000,
      );
      expect(afterSpend['card']!.balanceCents, 15000);

      final afterRefund = applyTransactionToBalances(
        accounts: afterSpend,
        type: 'income',
        toAccountId: 'card',
        amountCents: 2000,
      );
      expect(afterRefund['card']!.balanceCents, 13000);
    });

    test('reversing a transaction restores exact original balances', () {
      final initial = <String, ({String type, int balanceCents})>{
        'checking': (type: 'cash_checking', balanceCents: 80000),
        'card': (type: 'liability', balanceCents: 20000),
      };
      final applied = applyTransactionToBalances(
        accounts: initial,
        type: 'transfer',
        fromAccountId: 'checking',
        toAccountId: 'card',
        amountCents: 12000,
      );
      final reverted = applyTransactionToBalances(
        accounts: applied,
        type: 'transfer',
        fromAccountId: 'checking',
        toAccountId: 'card',
        amountCents: 12000,
        reverse: true,
      );

      expect(reverted['checking']!.balanceCents, 80000);
      expect(reverted['card']!.balanceCents, 20000);
    });
  });

  group('computeValuationAdjustment', () {
    test('handles gain, loss, and zero delta correctly', () {
      expect(
        computeValuationAdjustment(oldValueCents: 10000, newValueCents: 10500),
        (direction: 'gain', amountCents: 500),
      );
      expect(
        computeValuationAdjustment(oldValueCents: 10000, newValueCents: 9700),
        (direction: 'loss', amountCents: 300),
      );
      expect(
        computeValuationAdjustment(oldValueCents: 10000, newValueCents: 10000),
        isNull,
      );
    });
  });

  group('TransactionRepository.summarizeIncomeExpenseRows', () {
    test('ignores transfer and valuation_adjust rows', () {
      final summary = TransactionRepository.summarizeIncomeExpenseRows([
        {'type': 'income', 'amount_cents': 50000},
        {'type': 'expense', 'amount_cents': 12000},
        {'type': 'transfer', 'amount_cents': 30000},
        {'type': 'valuation_adjust', 'amount_cents': 8000},
      ]);

      expect(summary.incomeCents, 50000);
      expect(summary.expenseCents, 12000);
      expect(summary.balanceCents, 38000);
    });
  });
}
