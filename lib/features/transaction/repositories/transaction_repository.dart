import '../models/transaction_filter.dart';
import '../models/transaction_model.dart';

class TransactionSummary {
  const TransactionSummary({
    required this.todayExpenseCents,
    required this.monthExpenseCents,
    required this.monthIncomeCents,
  });

  final int todayExpenseCents;
  final int monthExpenseCents;
  final int monthIncomeCents;
  int get monthBalanceCents => monthIncomeCents - monthExpenseCents;
}

/// Legacy stub kept compilable during Phase 1 after removing `sqflite`.
///
/// Phase 2 replaces every method with Supabase RPCs and Realtime streams.
class TransactionRepository {
  TransactionRepository();

  static const _notMigratedMessage =
      '本地 SQLite 已移除，收支流水将在 Phase 2 接入 Supabase 云端数据库。';

  Future<int> add(TransactionModel transaction) =>
      Future.error(StateError(_notMigratedMessage));

  Future<List<TransactionModel>> getRecent({int limit = 5}) =>
      Future.error(StateError(_notMigratedMessage));

  Future<List<TransactionModel>> getAll() =>
      Future.error(StateError(_notMigratedMessage));

  Future<int> delete(int id) =>
      Future.error(StateError(_notMigratedMessage));

  Future<int> updateTransaction(TransactionModel transaction) =>
      Future.error(StateError(_notMigratedMessage));

  Future<TransactionModel?> getTransactionById(int id) =>
      Future.error(StateError(_notMigratedMessage));

  Future<int> softDeleteTransaction(int id) => delete(id);

  Future<List<TransactionModel>> getTransactionsByFilter(
    TransactionFilter filter,
  ) =>
      Future.error(StateError(_notMigratedMessage));

  Future<FilterSummary> getSummaryByFilter(TransactionFilter filter) =>
      Future.error(StateError(_notMigratedMessage));

  Future<TransactionSummary> getSummary({DateTime? now}) =>
      Future.error(StateError(_notMigratedMessage));
}
