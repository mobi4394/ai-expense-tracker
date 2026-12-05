import '../database/database_helper.dart';
import '../models/budget_model.dart';

/// Data access repository for monthly overall and category-specific budgets.
class BudgetRepository {
  BudgetRepository({DatabaseHelper? databaseHelper})
      : _dbHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _dbHelper;

  Future<BudgetModel> insertBudget(BudgetModel budget) async {
    final validationError = budget.validate();
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    // Check for an existing budget for the same category and month.
    final duplicate = await findBudgetForScope(
      month: budget.month,
      category: budget.category,
    );
    if (duplicate != null) {
      throw StateError(
        budget.isOverall
            ? 'An overall monthly budget already exists for ${budget.month}. Edit it instead.'
            : 'A budget for "${budget.category}" already exists for ${budget.month}. Edit it instead.',
      );
    }

    final map = budget.toMap()..remove('id');
    final id = await _dbHelper.insert(DatabaseHelper.tableBudgets, map);
    return budget.copyWith(id: id);
  }

  Future<int> updateBudget(BudgetModel budget) async {
    if (budget.id == null) {
      throw ArgumentError('Cannot update a budget without an ID.');
    }
    final validationError = budget.validate();
    if (validationError != null) {
      throw ArgumentError(validationError);
    }

    final duplicate = await findBudgetForScope(
      month: budget.month,
      category: budget.category,
    );
    if (duplicate != null && duplicate.id != budget.id) {
      throw StateError(
        budget.isOverall
            ? 'Another overall monthly budget already exists for ${budget.month}.'
            : 'Another budget for "${budget.category}" already exists for ${budget.month}.',
      );
    }

    final map = budget.toMap()..remove('id');
    return _dbHelper.update(
      DatabaseHelper.tableBudgets,
      map,
      where: 'id = ?',
      whereArgs: [budget.id],
    );
  }

  Future<int> deleteBudget(int id) async {
    return _dbHelper.delete(
      DatabaseHelper.tableBudgets,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<BudgetModel?> findBudgetForScope({
    required String month,
    String? category,
  }) async {
    final isOverall = category == null || category.trim().isEmpty;
    final rows = await _dbHelper.query(
      DatabaseHelper.tableBudgets,
      where: isOverall
          ? 'month = ? AND (category IS NULL OR TRIM(category) = \'\')'
          : 'month = ? AND LOWER(category) = LOWER(?)',
      whereArgs: isOverall ? [month] : [month, category.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return BudgetModel.fromMap(rows.first);
  }

  Future<List<BudgetModel>> getBudgetsForMonth(String month) async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableBudgets,
      where: 'month = ?',
      whereArgs: [month],
      orderBy: 'CASE WHEN category IS NULL THEN 0 ELSE 1 END, category ASC',
    );
    return rows.map(BudgetModel.fromMap).toList();
  }

  Future<List<BudgetModel>> getAllBudgets() async {
    final rows = await _dbHelper.query(
      DatabaseHelper.tableBudgets,
      orderBy: 'month DESC, CASE WHEN category IS NULL THEN 0 ELSE 1 END, category ASC',
    );
    return rows.map(BudgetModel.fromMap).toList();
  }
}
