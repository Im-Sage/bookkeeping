import '../../../core/database/app_database.dart';
import '../models/transaction_model.dart';
import '../models/transaction_filter.dart';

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
  TransactionRepository({AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  static const _joinedSelect = '''
    SELECT t.*, c.name AS category_name
    FROM transactions t
    JOIN categories c ON c.id = t.category_id
  ''';

  Future<int> add(TransactionModel transaction) async {
    final db = await _appDatabase.database;
    return db.insert('transactions', transaction.toMap());
  }

  Future<List<TransactionModel>> getRecent({int limit = 5}) async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      '$_joinedSelect WHERE t.is_deleted = 0 ORDER BY t.occurred_at DESC, t.id DESC LIMIT ?',
      [limit],
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> getAll() async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      '$_joinedSelect WHERE t.is_deleted = 0 ORDER BY t.occurred_at DESC, t.id DESC',
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<int> delete(int id) async {
    final db = await _appDatabase.database;
    return db.update(
      'transactions',
      {'is_deleted': 1, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateTransaction(TransactionModel transaction) async {
    final db = await _appDatabase.database;
    final data = transaction.toMap()..remove('id');
    data['updated_at'] = DateTime.now().toIso8601String();
    return db.update(
      'transactions',
      data,
      where: 'id = ?',
      whereArgs: [transaction.id],
    );
  }

  Future<TransactionModel?> getTransactionById(int id) async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      '$_joinedSelect WHERE t.id = ? AND t.is_deleted = 0',
      [id],
    );
    return rows.isEmpty ? null : TransactionModel.fromMap(rows.first);
  }

  Future<int> softDeleteTransaction(int id) => delete(id);

  ({String where, List<Object?> args}) _filterClause(TransactionFilter filter) {
    final conditions = <String>['t.is_deleted = 0'];
    final args = <Object?>[];
    if (filter.startDate != null) {
      conditions.add('t.occurred_at >= ?');
      args.add(filter.startDate!.toIso8601String());
    }
    if (filter.endDate != null) {
      conditions.add('t.occurred_at < ?');
      args.add(filter.endDate!.toIso8601String());
    }
    if (filter.type != null) {
      conditions.add('t.type = ?');
      args.add(filter.type);
    }
    if (filter.categoryId != null) {
      conditions.add('t.category_id = ?');
      args.add(filter.categoryId);
    }
    if (filter.keyword?.trim().isNotEmpty == true) {
      conditions.add("COALESCE(t.note, '') LIKE ?");
      args.add('%${filter.keyword!.trim()}%');
    }
    return (where: conditions.join(' AND '), args: args);
  }

  Future<List<TransactionModel>> getTransactionsByFilter(
    TransactionFilter filter,
  ) async {
    final db = await _appDatabase.database;
    final clause = _filterClause(filter);
    final rows = await db.rawQuery(
      '$_joinedSelect WHERE ${clause.where} ORDER BY t.occurred_at DESC, t.id DESC',
      clause.args,
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<FilterSummary> getSummaryByFilter(TransactionFilter filter) async {
    final db = await _appDatabase.database;
    final clause = _filterClause(filter);
    final rows = await db.rawQuery(
      'SELECT t.type, COALESCE(SUM(t.amount_cents), 0) AS total FROM transactions t WHERE ${clause.where} GROUP BY t.type',
      clause.args,
    );
    var income = 0;
    var expense = 0;
    for (final row in rows) {
      final value = (row['total'] as num).toInt();
      if (row['type'] == 'income') {
        income = value;
      } else {
        expense = value;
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
    final db = await _appDatabase.database;

    Future<int> sum(String type, DateTime start, DateTime end) async {
      final rows = await db.rawQuery(
        '''SELECT COALESCE(SUM(amount_cents), 0) AS total
           FROM transactions
           WHERE is_deleted = 0 AND type = ? AND occurred_at >= ? AND occurred_at < ?''',
        [type, start.toIso8601String(), end.toIso8601String()],
      );
      return (rows.first['total'] as num?)?.toInt() ?? 0;
    }

    return TransactionSummary(
      todayExpenseCents: await sum('expense', todayStart, tomorrowStart),
      monthExpenseCents: await sum('expense', monthStart, nextMonthStart),
      monthIncomeCents: await sum('income', monthStart, nextMonthStart),
    );
  }
}
