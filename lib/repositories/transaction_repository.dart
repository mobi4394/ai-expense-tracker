import '../database/database_helper.dart';
import '../models/transaction_model.dart';

/// Sort options for transaction lists.
enum TransactionSort {
  dateNewest,
  dateOldest,
  amountHighest,
  amountLowest,
}

extension TransactionSortLabel on TransactionSort {
  String get label {
    switch (this) {
      case TransactionSort.dateNewest:
        return 'Date (Newest)';
      case TransactionSort.dateOldest:
        return 'Date (Oldest)';
      case TransactionSort.amountHighest:
        return 'Amount (Highest)';
      case TransactionSort.amountLowest:
        return 'Amount (Lowest)';
    }
  }
}

/// Data access repository for income and expense transactions.
class TransactionRepository {
  TransactionRepository({DatabaseHelper? databaseHelper})
      : _dbHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _dbHelper;

  Future<TransactionModel> insertTransaction(TransactionModel transaction) async {
    final validationError = transaction.validate();
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    final map = transaction.toMap()..remove('id');
    final id = await _dbHelper.insert(DatabaseHelper.tableTransactions, map);
    return transaction.copyWith(id: id);
  }

  Future<int> updateTransaction(TransactionModel transaction) async {
    if (transaction.id == null) {
      throw ArgumentError('Cannot update a transaction without an ID.');
    }
    final validationError = transaction.validate();
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    final map = transaction.toMap()..remove('id');
    return _dbHelper.update(
      DatabaseHelper.tableTransactions,
      map,
      where: 'id = ?',
      whereArgs: [transaction.id],
    );
  }

  Future<int> deleteTransaction(int id) async {
    return _dbHelper.delete(
      DatabaseHelper.tableTransactions,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<TransactionModel?> getTransactionById(int id) async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableTransactions,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TransactionModel.fromMap(rows.first);
  }

  Future<List<TransactionModel>> getAllTransactions({
    TransactionSort sort = TransactionSort.dateNewest,
  }) async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableTransactions,
      orderBy: _orderByClause(sort),
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<List<TransactionModel>> queryTransactions({
    String? searchQuery,
    String? type,
    String? category,
    DateTime? startDate,
    DateTime? endDate,
    TransactionSort sort = TransactionSort.dateNewest,
  }) async {
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    if (type != null && type.isNotEmpty) {
      whereClauses.add('type = ?');
      whereArgs.add(type);
    }

    if (category != null && category.isNotEmpty) {
      whereClauses.add('category = ?');
      whereArgs.add(category);
    }

    if (startDate != null) {
      whereClauses.add('date >= ?');
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClauses.add('date <= ?');
      whereArgs.add(endDate.toIso8601String());
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final pattern = '%${searchQuery.trim()}%';
      whereClauses.add(
        '(LOWER(title) LIKE LOWER(?) OR LOWER(category) LIKE LOWER(?) OR LOWER(COALESCE(note, \'\')) LIKE LOWER(?))',
      );
      whereArgs.addAll([pattern, pattern, pattern]);
    }

    final rows = await _dbHelper.query(
      DatabaseHelper.tableTransactions,
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: _orderByClause(sort),
    );

    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<void> clearAllData() async {
    await _dbHelper.clearAllUserData();
  }

  String _orderByClause(TransactionSort sort) {
    switch (sort) {
      case TransactionSort.dateNewest:
        return 'date DESC, created_at DESC';
      case TransactionSort.dateOldest:
        return 'date ASC, created_at ASC';
      case TransactionSort.amountHighest:
        return 'amount DESC, date DESC';
      case TransactionSort.amountLowest:
        return 'amount ASC, date DESC';
    }
  }
}
