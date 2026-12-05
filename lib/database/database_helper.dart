import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../utils/app_constants.dart';

/// Typed exception surfaced when a local SQLite operation fails.
class DatabaseFailure implements Exception {
  const DatabaseFailure(this.message);

  final String message;

  @override
  String toString() => 'DatabaseFailure: $message';
}

/// Manages the local SQLite database (`ai_expense_tracker.db`).
///
/// Responsible for initialization, schema creation, default category seeding,
/// parameterized CRUD operations, migrations, and lifecycle cleanup.
class DatabaseHelper {
  DatabaseHelper._internal([this._customDatabasePath]);

  static final DatabaseHelper instance = DatabaseHelper._internal();

  /// Creates an isolated instance targeting [databasePath] (useful for tests).
  factory DatabaseHelper.withPath(String databasePath) {
    return DatabaseHelper._internal(databasePath);
  }

  static const String tableTransactions = 'transactions';
  static const String tableCategories = 'categories';
  static const String tableBudgets = 'budgets';
  static const String tableChatMessages = 'chat_messages';

  final String? _customDatabasePath;
  Database? _database;

  /// Lazily opens or returns the existing SQLite database instance.
  /// Never recreates or erases an existing database on startup.
  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    try {
      final String dbPath;
      if (_customDatabasePath != null) {
        dbPath = _customDatabasePath;
      } else {
        final databasesPath = await getDatabasesPath();
        dbPath = p.join(databasesPath, AppConstants.databaseName);
      }

      return await openDatabase(
        dbPath,
        version: AppConstants.databaseVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    } on DatabaseException {
      throw const DatabaseFailure(
        'Unable to open the local finance database.',
      );
    }
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.transaction((txn) async {
      await txn.execute('''
        CREATE TABLE $tableTransactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          amount REAL NOT NULL,
          type TEXT NOT NULL,
          category TEXT NOT NULL,
          date TEXT NOT NULL,
          note TEXT,
          created_at TEXT
        )
      ''');

      await txn.execute('''
        CREATE TABLE $tableCategories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          type TEXT NOT NULL,
          icon TEXT,
          is_default INTEGER DEFAULT 0
        )
      ''');

      await txn.execute('''
        CREATE TABLE $tableBudgets (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          category TEXT,
          amount REAL NOT NULL,
          month TEXT NOT NULL,
          created_at TEXT
        )
      ''');

      // Indexes for fast filtering and analytics queries.
      await txn.execute(
        'CREATE INDEX idx_transactions_date ON $tableTransactions(date)',
      );
      await txn.execute(
        'CREATE INDEX idx_transactions_type ON $tableTransactions(type)',
      );
      await txn.execute(
        'CREATE INDEX idx_transactions_category ON $tableTransactions(category)',
      );
      await txn.execute(
        'CREATE INDEX idx_budgets_month ON $tableBudgets(month)',
      );

      await _createChatMessagesTable(txn);
      await _seedDefaultCategories(txn);
    });
  }

  /// Structured non-destructive migration hook preserving existing financial data.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.transaction((txn) async {
        await _createChatMessagesTable(txn);
      });
    }
  }

  Future<void> _createChatMessagesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableChatMessages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sender TEXT NOT NULL,
        content TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        intent TEXT,
        pending_transaction_json TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_chat_messages_timestamp ON $tableChatMessages(timestamp)',
    );
  }

  Future<void> _seedDefaultCategories(DatabaseExecutor db) async {
    final batch = db.batch();
    for (final seed in AppConstants.allDefaultCategories) {
      batch.insert(
        tableCategories,
        {
          'name': seed.name,
          'type': seed.type,
          'icon': seed.icon,
          'is_default': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Generic parameterized insert helper.
  Future<int> insert(String table, Map<String, Object?> values) async {
    try {
      final db = await database;
      return await db.insert(
        table,
        values,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    } on DatabaseException {
      throw DatabaseFailure('Failed to save record in $table.');
    }
  }

  /// Generic parameterized query helper.
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    try {
      final db = await database;
      return await db.query(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        whereArgs: whereArgs,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );
    } on DatabaseException {
      throw DatabaseFailure('Failed to read records from $table.');
    }
  }

  /// Generic parameterized update helper.
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    required String where,
    required List<Object?> whereArgs,
  }) async {
    try {
      final db = await database;
      return await db.update(
        table,
        values,
        where: where,
        whereArgs: whereArgs,
      );
    } on DatabaseException {
      throw DatabaseFailure('Failed to update record in $table.');
    }
  }

  /// Generic parameterized delete helper.
  Future<int> delete(
    String table, {
    required String where,
    required List<Object?> whereArgs,
  }) async {
    try {
      final db = await database;
      return await db.delete(
        table,
        where: where,
        whereArgs: whereArgs,
      );
    } on DatabaseException {
      throw DatabaseFailure('Failed to delete record from $table.');
    }
  }

  /// Clears ONLY stored AI chat messages without altering financial tables.
  Future<void> clearChatMessages() async {
    try {
      final db = await database;
      await db.delete(tableChatMessages);
    } on DatabaseException {
      throw const DatabaseFailure('Failed to clear chat history.');
    }
  }

  /// Clears all user transactions, budgets, chat history, and custom categories
  /// while preserving/re-seeding the default categories atomically.
  Future<void> clearAllUserData() async {
    try {
      final db = await database;
      await db.transaction((txn) async {
        await txn.delete(tableTransactions);
        await txn.delete(tableBudgets);
        await txn.delete(tableChatMessages);
        await txn.delete(
          tableCategories,
          where: 'is_default = ?',
          whereArgs: [0],
        );

        final countResult = await txn.rawQuery(
          'SELECT COUNT(*) as cnt FROM $tableCategories',
        );
        final count = Sqflite.firstIntValue(countResult) ?? 0;
        if (count == 0) {
          await _seedDefaultCategories(txn);
        }
      });
    } on DatabaseException {
      throw const DatabaseFailure('Failed to clear local application data.');
    }
  }

  /// Closes the database connection cleanly.
  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }
    _database = null;
  }
}
