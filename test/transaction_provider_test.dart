import 'package:bookkeeping/features/transaction/models/transaction_filter.dart';
import 'package:bookkeeping/features/transaction/models/transaction_model.dart';
import 'package:bookkeeping/features/transaction/providers/transaction_provider.dart';
import 'package:bookkeeping/features/transaction/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransactionRepository extends TransactionRepository {
  final List<TransactionModel> items = [];

  @override
  Future<String> add(TransactionModel transaction) async {
    final id = 'tx-${items.length + 1}';
    items.add(
      TransactionModel(
        id: id,
        type: transaction.type,
        categoryId: transaction.categoryId,
        fromAccountId: transaction.fromAccountId,
        toAccountId: transaction.toAccountId,
        amountCents: transaction.amountCents,
        note: transaction.note,
        occurredAt: transaction.occurredAt,
        createdAt: transaction.createdAt,
        updatedAt: transaction.updatedAt,
      ),
    );
    return id;
  }

  @override
  Future<void> delete(String id) async {
    items.removeWhere((item) => item.id == id);
  }

  @override
  Future<List<TransactionModel>> getRecent({int limit = 5}) async =>
      items.take(limit).toList();

  @override
  Future<List<TransactionModel>> getTransactionsByFilter(
    TransactionFilter filter,
  ) async => List.of(items);

  @override
  Future<FilterSummary> getSummaryByFilter(TransactionFilter filter) async =>
      TransactionRepository.summarizeIncomeExpenseRows(
        items.map((item) => {'type': item.type, 'amount_cents': item.amountCents}),
      );

  @override
  Future<TransactionSummary> getSummary({DateTime? now}) async {
    final summary = TransactionRepository.summarizeIncomeExpenseRows(
      items.map((item) => {'type': item.type, 'amount_cents': item.amountCents}),
    );
    return TransactionSummary(
      todayExpenseCents: summary.expenseCents,
      monthExpenseCents: summary.expenseCents,
      monthIncomeCents: summary.incomeCents,
    );
  }
}

void main() {
  test('adding a transaction refreshes summary, lists and filter summary', () async {
    final repository = _FakeTransactionRepository();
    final provider = TransactionProvider(repository: repository);
    final now = DateTime(2026, 7, 11, 14, 30);

    final saved = await provider.addTransaction(
      TransactionModel(
        type: 'expense',
        categoryId: 'cat-1',
        fromAccountId: 'acc-1',
        amountCents: 1250,
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    expect(saved, isTrue);
    expect(provider.summary?.todayExpenseCents, 1250);
    expect(provider.filterSummary.expenseCents, 1250);
    expect(provider.recentTransactions, hasLength(1));
    expect(provider.allTransactions, hasLength(1));
    expect(provider.isSaving, isFalse);
  });
}
