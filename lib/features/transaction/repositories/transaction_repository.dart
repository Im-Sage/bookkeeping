import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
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

class TransactionRepository {
  TransactionRepository({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? SupabaseConfig.client;

  static const _joinedColumns =
      'id, type, category_id, from_account_id, to_account_id, '
      'amount_cents, direction, note, occurred_at, created_at, updated_at, is_deleted, '
      'category:categories!category_id(name), '
      'from_account:accounts!from_account_id(name, bank_name), '
      'to_account:accounts!to_account_id(name, bank_name)';

  Future<String> add(TransactionModel transaction) async {
    final result = transaction.type == TransactionTypes.transfer
        ? await _db.rpc(
            'create_transfer',
            params: {
              'p_from_account_id': transaction.fromAccountId,
              'p_to_account_id': transaction.toAccountId,
              'p_amount_cents': transaction.amountCents,
              'p_occurred_at': transaction.occurredAt.toUtc().toIso8601String(),
              'p_note': transaction.note,
            },
          )
        : await _db.rpc(
            'create_transaction',
            params: {
              'p_type': transaction.type,
              'p_amount_cents': transaction.amountCents,
              'p_occurred_at': transaction.occurredAt.toUtc().toIso8601String(),
              'p_category_id': transaction.categoryId,
              'p_from_account_id': transaction.fromAccountId,
              'p_to_account_id': transaction.toAccountId,
              'p_note': transaction.note,
            },
          );
    return (result as Map<String, dynamic>)['id'] as String;
  }

  Future<void> updateTransaction(TransactionModel transaction) async {
    await _db.rpc(
      'update_transaction',
      params: {
        'p_transaction_id': transaction.id,
        'p_type': transaction.type,
        'p_amount_cents': transaction.amountCents,
        'p_occurred_at': transaction.occurredAt.toUtc().toIso8601String(),
        'p_category_id': transaction.categoryId,
        'p_from_account_id': transaction.fromAccountId,
        'p_to_account_id': transaction.toAccountId,
        'p_note': transaction.note,
      },
    );
  }

  Future<void> delete(String id) async {
    await _db.rpc(
      'soft_delete_transaction',
      params: {'p_transaction_id': id},
    );
  }

  Future<void> softDeleteTransaction(String id) => delete(id);

  Future<TransactionModel?> getTransactionById(String id) async {
    final row = await _db
        .from('transactions')
        .select(_joinedColumns)
        .eq('id', id)
        .eq('is_deleted', false)
        .maybeSingle();
    if (row == null) return null;
    return TransactionModel.fromMap(Map<String, Object?>.from(row));
  }

  Future<List<TransactionModel>> getRecent({int limit = 5}) async {
    final rows = await _db
        .from('transactions')
        .select(_joinedColumns)
        .eq('is_deleted', false)
        .order('occurred_at', ascending: false)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows
        .map((row) => TransactionModel.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<List<TransactionModel>> getAll() =>
      getTransactionsByFilter(const TransactionFilter());

  PostgrestFilterBuilder<List<Map<String, dynamic>>> _buildFilteredQuery(
    String columns,
    TransactionFilter filter,
  ) {
    var query = _db
        .from('transactions')
        .select(columns)
        .eq('is_deleted', false);
    if (filter.startDate != null) {
      query = query.gte(
        'occurred_at',
        filter.startDate!.toUtc().toIso8601String(),
      );
    }
    if (filter.endDate != null) {
      query = query.lt(
        'occurred_at',
        filter.endDate!.toUtc().toIso8601String(),
      );
    }
    if (filter.type != null) {
      query = query.eq('type', filter.type!);
    }
    if (filter.categoryId != null) {
      query = query.eq('category_id', filter.categoryId!);
    }
    if (filter.accountId != null) {
      final accountId = filter.accountId!;
      query = query.or(
        'from_account_id.eq.$accountId,to_account_id.eq.$accountId',
      );
    }
    final keyword = filter.keyword?.trim();
    if (keyword != null && keyword.isNotEmpty) {
      query = query.ilike('note', '%$keyword%');
    }
    return query;
  }

  Future<List<TransactionModel>> getTransactionsByFilter(
    TransactionFilter filter,
  ) async {
    final rows = await _buildFilteredQuery(_joinedColumns, filter)
        .order('occurred_at', ascending: false)
        .order('created_at', ascending: false);
    return rows
        .map((row) => TransactionModel.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<FilterSummary> getSummaryByFilter(TransactionFilter filter) async {
    final rows = await _buildFilteredQuery('type, amount_cents', filter);
    return summarizeIncomeExpenseRows(rows);
  }

  /// Sums strictly `income` and `expense` rows, ignoring `transfer` and
  /// `valuation_adjust` so internal moves never pollute cashflow statistics.
  static FilterSummary summarizeIncomeExpenseRows(
    Iterable<Map<String, Object?>> rows,
  ) {
    var income = 0;
    var expense = 0;
    for (final row in rows) {
      final type = row['type'] as String?;
      final amount = (row['amount_cents'] as num?)?.toInt() ?? 0;
      if (type == TransactionTypes.income) {
        income += amount;
      } else if (type == TransactionTypes.expense) {
        expense += amount;
      }
    }
    return FilterSummary(incomeCents: income, expenseCents: expense);
  }

  Future<TransactionSummary> getSummary({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final todayStart = DateTime(current.year, current.month, current.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    final monthStart = DateTime(current.year, current.month);
    final nextMonthStart = DateTime(current.year, current.month + 1);

    final rows = await _db
        .from('transactions')
        .select('type, amount_cents, occurred_at')
        .eq('is_deleted', false)
        .inFilter('type', [TransactionTypes.expense, TransactionTypes.income])
        .gte('occurred_at', monthStart.toUtc().toIso8601String())
        .lt('occurred_at', nextMonthStart.toUtc().toIso8601String());

    var todayExpense = 0;
    var monthExpense = 0;
    var monthIncome = 0;

    for (final row in rows) {
      final type = row['type'] as String;
      final amount = (row['amount_cents'] as num).toInt();
      final occurred = DateTime.parse(row['occurred_at'] as String).toLocal();
      if (type == TransactionTypes.income) {
        monthIncome += amount;
      } else if (type == TransactionTypes.expense) {
        monthExpense += amount;
        if (!occurred.isBefore(todayStart) &&
            occurred.isBefore(tomorrowStart)) {
          todayExpense += amount;
        }
      }
    }

    return TransactionSummary(
      todayExpenseCents: todayExpense,
      monthExpenseCents: monthExpense,
      monthIncomeCents: monthIncome,
    );
  }
}
