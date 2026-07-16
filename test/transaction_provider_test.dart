import 'package:bookkeeping/features/transaction/models/transaction_model.dart';
import 'package:bookkeeping/features/transaction/providers/transaction_provider.dart';
import 'package:bookkeeping/features/transaction/repositories/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransactionRepository extends TransactionRepository {
  final List<TransactionModel> items = [];

  @override
  Future<int> add(TransactionModel transaction) async {
    items.add(transaction);
    return items.length;
  }

  @override
  Future<int> delete(int id) async {
    items.removeWhere((item) => item.id == id);
    return 1;
  }

  @override
  Future<List<TransactionModel>> getAll() async => List.of(items);

  @override
  Future<List<TransactionModel>> getRecent({int limit = 5}) async =>
      items.take(limit).toList();

  @override
  Future<TransactionSummary> getSummary({DateTime? now}) async {
    final expense = items
        .where((item) => item.isExpense)
        .fold(0, (total, item) => total + item.amountCents);
    final income = items
        .where((item) => !item.isExpense)
        .fold(0, (total, item) => total + item.amountCents);
    return TransactionSummary(
      todayExpenseCents: expense,
      monthExpenseCents: expense,
      monthIncomeCents: income,
    );
  }
}

void main() {
  test('adding a transaction refreshes summary and lists', () async {
    final repository = _FakeTransactionRepository();
    final provider = TransactionProvider(repository: repository);
    final now = DateTime(2026, 7, 11, 14, 30);

    final saved = await provider.addTransaction(
      TransactionModel(
        type: 'expense',
        categoryId: 1,
        amountCents: 1250,
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    expect(saved, isTrue);
    expect(provider.summary?.todayExpenseCents, 1250);
    expect(provider.recentTransactions, hasLength(1));
    expect(provider.allTransactions, hasLength(1));
    expect(provider.isSaving, isFalse);
  });
}
