import '../models/budget_model.dart';
import '../models/transaction_model.dart';
import '../repositories/budget_repository.dart';
import '../repositories/transaction_repository.dart';
import '../utils/date_helpers.dart';

/// Structured month-over-month expense comparison based on real SQLite records.
class MonthlyComparisonResult {
  const MonthlyComparisonResult({
    required this.currentMonthKey,
    required this.previousMonthKey,
    required this.currentMonthExpense,
    required this.previousMonthExpense,
  });

  final String currentMonthKey;
  final String previousMonthKey;
  final double currentMonthExpense;
  final double previousMonthExpense;

  bool get hasPreviousMonthData => previousMonthExpense > 0;
  double get difference => currentMonthExpense - previousMonthExpense;

  /// Null when previous month has no recorded expenses (avoids divide-by-zero / fabricated deltas).
  double? get percentageChange => previousMonthExpense > 0
      ? (difference / previousMonthExpense) * 100.0
      : null;
}

/// Structured daily average spending result distinguishing actual averages from estimates.
class AverageDailyExpenseResult {
  const AverageDailyExpenseResult({
    required this.monthKey,
    required this.totalExpense,
    required this.elapsedDays,
    required this.distinctSpendingDays,
    required this.daysInMonth,
  });

  final String monthKey;
  final double totalExpense;
  final int elapsedDays;
  final int distinctSpendingDays;
  final int daysInMonth;

  double get actualDailyAverage =>
      elapsedDays > 0 ? totalExpense / elapsedDays : 0.0;

  bool get hasEnoughDataForEstimate =>
      totalExpense > 0 && elapsedDays >= 3 && distinctSpendingDays >= 2;

  /// Explicitly an estimate based on current-month pace; null if data is sparse.
  double? get estimatedMonthEndTotal =>
      hasEnoughDataForEstimate ? actualDailyAverage * daysInMonth : null;
}

/// Structured top expense category result.
class HighestCategoryResult {
  const HighestCategoryResult({
    required this.category,
    required this.amount,
    required this.totalExpenses,
  });

  final String category;
  final double amount;
  final double totalExpenses;

  double get sharePercent =>
      totalExpenses > 0 ? (amount / totalExpenses) * 100.0 : 0.0;
}

/// Controlled, read-only SQLite financial query layer for the AI Financial Assistant.
///
/// Guarantees that the chatbot NEVER executes arbitrary SQL and ALWAYS computes
/// figures strictly from existing [TransactionRepository] and [BudgetRepository] data.
class FinancialToolsService {
  FinancialToolsService({
    TransactionRepository? transactionRepository,
    BudgetRepository? budgetRepository,
  })  : _transactionRepo = transactionRepository ?? TransactionRepository(),
        _budgetRepo = budgetRepository ?? BudgetRepository();

  final TransactionRepository _transactionRepo;
  final BudgetRepository _budgetRepo;

  /// Returns all stored transactions (newest first).
  Future<List<TransactionModel>> getAllTransactions() {
    return _transactionRepo.getAllTransactions(
      sort: TransactionSort.dateNewest,
    );
  }

  /// Sum of all recorded income transactions.
  Future<double> getTotalIncome() async {
    final all = await _transactionRepo.getAllTransactions();
    return all
        .where((t) => t.isIncome)
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  /// Sum of all recorded expense transactions.
  Future<double> getTotalExpenses() async {
    final all = await _transactionRepo.getAllTransactions();
    return all
        .where((t) => t.isExpense)
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  /// Current available balance = Total Income - Total Expenses.
  Future<double> getCurrentBalance() async {
    final all = await _transactionRepo.getAllTransactions();
    double income = 0.0;
    double expense = 0.0;
    for (final tx in all) {
      if (tx.isIncome) {
        income += tx.amount;
      } else {
        expense += tx.amount;
      }
    }
    return income - expense;
  }

  /// Total expenses for [monthKey] (defaults to current calendar month).
  Future<double> getMonthlyExpenses({
    String? monthKey,
    DateTime? referenceDate,
  }) async {
    final targetMonth =
        monthKey ?? DateHelpers.toMonthKey(referenceDate ?? DateTime.now());
    final all = await _transactionRepo.getAllTransactions();
    return all
        .where(
          (t) => t.isExpense && DateHelpers.toMonthKey(t.date) == targetMonth,
        )
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  /// Total income for [monthKey] (defaults to current calendar month).
  Future<double> getMonthlyIncome({
    String? monthKey,
    DateTime? referenceDate,
  }) async {
    final targetMonth =
        monthKey ?? DateHelpers.toMonthKey(referenceDate ?? DateTime.now());
    final all = await _transactionRepo.getAllTransactions();
    return all
        .where(
          (t) => t.isIncome && DateHelpers.toMonthKey(t.date) == targetMonth,
        )
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  /// Category-wise expense totals sorted descending by amount.
  ///
  /// Filters by [monthKey] if provided (or current month if [allTime] is false).
  Future<Map<String, double>> getExpensesByCategory({
    String? monthKey,
    bool allTime = false,
    DateTime? referenceDate,
  }) async {
    final all = await _transactionRepo.getAllTransactions();
    final targetMonth = allTime
        ? null
        : (monthKey ?? DateHelpers.toMonthKey(referenceDate ?? DateTime.now()));

    final totals = <String, double>{};
    for (final tx in all) {
      if (!tx.isExpense) continue;
      if (targetMonth != null && DateHelpers.toMonthKey(tx.date) != targetMonth) {
        continue;
      }
      totals[tx.category] = (totals[tx.category] ?? 0.0) + tx.amount;
    }

    final sorted = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map<String, double>.fromEntries(sorted);
  }

  /// Most recent transactions ordered newest-first.
  Future<List<TransactionModel>> getRecentTransactions({int limit = 5}) async {
    final all = await _transactionRepo.getAllTransactions(
      sort: TransactionSort.dateNewest,
    );
    return all.take(limit).toList();
  }

  /// Evaluates all monthly budgets for [monthKey] against real SQLite expenses.
  Future<List<BudgetProgress>> getBudgetStatus({
    String? monthKey,
    DateTime? referenceDate,
  }) async {
    final targetMonth =
        monthKey ?? DateHelpers.toMonthKey(referenceDate ?? DateTime.now());
    final budgets = await _budgetRepo.getBudgetsForMonth(targetMonth);
    if (budgets.isEmpty) return const [];

    final allTx = await _transactionRepo.getAllTransactions();
    final monthExpenses = allTx.where(
      (t) => t.isExpense && DateHelpers.toMonthKey(t.date) == targetMonth,
    );

    double totalSpent = 0.0;
    final categorySpent = <String, double>{};
    for (final tx in monthExpenses) {
      totalSpent += tx.amount;
      final key = tx.category.toLowerCase();
      categorySpent[key] = (categorySpent[key] ?? 0.0) + tx.amount;
    }

    return budgets.map((budget) {
      final spent = budget.isOverall
          ? totalSpent
          : (categorySpent[budget.category!.toLowerCase()] ?? 0.0);
      return BudgetProgress(budget: budget, spent: spent);
    }).toList();
  }

  /// Compares spending in [monthKey] (default: current month) against the immediately preceding month.
  Future<MonthlyComparisonResult> getMonthlyComparison({
    String? monthKey,
    DateTime? referenceDate,
  }) async {
    final currentKey =
        monthKey ?? DateHelpers.toMonthKey(referenceDate ?? DateTime.now());
    final previousKey = DateHelpers.shiftMonthKey(currentKey, -1);

    final all = await _transactionRepo.getAllTransactions();
    double currentTotal = 0.0;
    double previousTotal = 0.0;
    for (final tx in all) {
      if (!tx.isExpense) continue;
      final txMonth = DateHelpers.toMonthKey(tx.date);
      if (txMonth == currentKey) {
        currentTotal += tx.amount;
      } else if (txMonth == previousKey) {
        previousTotal += tx.amount;
      }
    }

    return MonthlyComparisonResult(
      currentMonthKey: currentKey,
      previousMonthKey: previousKey,
      currentMonthExpense: currentTotal,
      previousMonthExpense: previousTotal,
    );
  }

  /// Computes actual average daily spending for [monthKey] and optional pace estimate.
  Future<AverageDailyExpenseResult> getAverageDailyExpenses({
    String? monthKey,
    DateTime? referenceDate,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final targetKey = monthKey ?? DateHelpers.toMonthKey(now);
    final targetStart = DateHelpers.fromMonthKey(targetKey);
    final totalDays =
        DateHelpers.daysInMonth(targetStart.year, targetStart.month);
    final isCurrentMonth = targetKey == DateHelpers.toMonthKey(now);
    final elapsedDays = isCurrentMonth ? now.day.clamp(1, totalDays) : totalDays;

    final all = await _transactionRepo.getAllTransactions();
    final monthExpenses = all
        .where((t) => t.isExpense && DateHelpers.toMonthKey(t.date) == targetKey)
        .toList();

    final totalExpense =
        monthExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);
    final distinctDays = monthExpenses
        .map((t) => '${t.date.year}-${t.date.month}-${t.date.day}')
        .toSet()
        .length;

    return AverageDailyExpenseResult(
      monthKey: targetKey,
      totalExpense: totalExpense,
      elapsedDays: elapsedDays,
      distinctSpendingDays: distinctDays,
      daysInMonth: totalDays,
    );
  }

  /// Identifies the highest spending expense category for [monthKey] (or all-time if [allTime] is true).
  Future<HighestCategoryResult?> getHighestExpenseCategory({
    String? monthKey,
    bool allTime = false,
    DateTime? referenceDate,
  }) async {
    final byCategory = await getExpensesByCategory(
      monthKey: monthKey,
      allTime: allTime,
      referenceDate: referenceDate,
    );
    if (byCategory.isEmpty) return null;

    final total = byCategory.values.fold<double>(0.0, (sum, v) => sum + v);
    final top = byCategory.entries.first;
    return HighestCategoryResult(
      category: top.key,
      amount: top.value,
      totalExpenses: total,
    );
  }
}
