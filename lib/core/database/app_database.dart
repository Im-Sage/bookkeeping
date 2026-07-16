import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final databasePath = join(await getDatabasesPath(), 'bookkeeping.db');
    _database = await openDatabase(
      databasePath,
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createDatabase,
      onUpgrade: _upgradeDatabase,
    );
    return _database!;
  }

  Future<void> _createDatabase(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        icon TEXT,
        sort_order INTEGER DEFAULT 0,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        category_id INTEGER NOT NULL,
        amount_cents INTEGER NOT NULL,
        note TEXT,
        occurred_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (category_id) REFERENCES categories (id)
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_transactions_occurred_at '
      'ON transactions (occurred_at)',
    );
    await _insertDefaultCategories(db);
  }

  Future<void> _upgradeDatabase(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE categories ADD COLUMN is_deleted INTEGER DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN is_deleted INTEGER DEFAULT 0',
      );
    }
  }

  Future<void> _insertDefaultCategories(Database db) async {
    final now = DateTime.now().toIso8601String();
    const defaults = <String, List<String>>{
      'expense': ['餐饮', '交通', '购物', '娱乐', '学习', '日用品', '医疗', '住房', '其他'],
      'income': ['工资', '兼职', '奖金', '报销', '其他'],
    };
    final batch = db.batch();
    for (final entry in defaults.entries) {
      for (var index = 0; index < entry.value.length; index++) {
        batch.insert('categories', {
          'name': entry.value[index],
          'type': entry.key,
          'icon': null,
          'sort_order': index,
          'created_at': now,
        });
      }
    }
    await batch.commit(noResult: true);
  }
}
