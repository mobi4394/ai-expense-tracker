import 'package:flutter/foundation.dart';

import '../models/budget_model.dart';
import '../models/transaction_model.dart';
import '../repositories/budget_repository.dart';
import '../services/notification_service.dart';
import '../utils/app_constants.dart';
import '../utils/date_helpers.dart';

/// Reactive state manager for monthly budgets, spending progress, and threshold alerts.
class BudgetProvider extends ChangeNotifier {
  BudgetProvider({
    BudgetRepository? budgetRepository,
    NotificationService? notificationService,
  })  : _budgetRepo = budgetRepository ?? BudgetRepository(),
        _notificationService = notificationService ?? NotificationService();

  final BudgetRepository _budgetRepo;
  final NotificationService _notificationService;

  List<BudgetModel> _budgets = const [];
  String _selectedMonth = DateHelpers.toMonthKey(DateTime.now());
  bool _isLoading = false;
  String? _errorMessage;

  List<BudgetModel> get allBudgets => List.unmodifiable(_budgets);
  String get selectedMonth => _selectedMonth;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<BudgetModel> budgetsForMonth(String monthKey) {
    return _budgets.where((b) => b.month == monthKey).toList();
  }

  List<BudgetModel> get selectedMonthBudgets => budgetsForMonth(_selectedMonth);

  Future<void> loadBudgets() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _budgets = await _budgetRepo.getAllBudgets();
    } catch (_) {
      _errorMessage = 'Could not load budgets. Please try again.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setSelectedMonth(String monthKey) {
    if (_selectedMonth == monthKey) return;
    _selectedMonth = monthKey;
    notifyListeners();
  }

  void previousMonth() {
    setSelectedMonth(DateHelpers.shiftMonthKey(_selectedMonth, -1));
  }

  void nextMonth() {
    setSelectedMonth(DateHelpers.shiftMonthKey(_selectedMonth, 1));
  }

  /// Calculates [BudgetProgress] for every budget in [monthKey] using real transactions.
  List<BudgetProgress> progressForMonth(
    String monthKey,
    List<TransactionModel> transactions,
  ) {
    final monthBudgets = budgetsForMonth(monthKey);
    if (monthBudgets.isEmpty) return const [];

    final monthExpenses = transactions.where(
      (t) => t.isExpense && DateHelpers.toMonthKey(t.date) == monthKey,
    );

    double totalMonthSpent = 0.0;
    final categorySpent = <String, double>{};
    for (final tx in monthExpenses) {
      totalMonthSpent += tx.amount;
      final key = tx.category.toLowerCase();
      categorySpent[key] = (categorySpent[key] ?? 0.0) + tx.amount;
    }

    return monthBudgets.map((budget) {
      final spent = budget.isOverall
          ? totalMonthSpent
          : (categorySpent[budget.category!.toLowerCase()] ?? 0.0);
      return BudgetProgress(budget: budget, spent: spent);
    }).toList();
  }

  /// Progress list for the currently active calendar month.
  List<BudgetProgress> currentMonthProgress(
    List<TransactionModel> transactions, {
    DateTime? referenceDate,
  }) {
    final monthKey = DateHelpers.toMonthKey(referenceDate ?? DateTime.now());
    return progressForMonth(monthKey, transactions);
  }

  Future<BudgetModel> addBudget(
    BudgetModel budget, {
    required List<TransactionModel> transactions,
    required bool notificationsEnabled,
    String currencyCode = AppConstants.defaultCurrencyCode,
  }) async {
    final created = await _budgetRepo.insertBudget(budget);
    await _reloadBudgets();
    await evaluateAlertsForMonth(
      monthKey: created.month,
      transactions: transactions,
      notificationsEnabled: notificationsEnabled,
      currencyCode: currencyCode,
    );
    return created;
  }

  Future<void> updateBudget(
    BudgetModel budget, {
    required List<TransactionModel> transactions,
    required bool notificationsEnabled,
    String currencyCode = AppConstants.defaultCurrencyCode,
  }) async {
    await _budgetRepo.updateBudget(budget);
    // Reset deduplication keys for this budget since the limit may have changed.
    await _notificationService.resetAlertsForBudget(budget);
    await _reloadBudgets();
    await evaluateAlertsForMonth(
      monthKey: budget.month,
      transactions: transactions,
      notificationsEnabled: notificationsEnabled,
      currencyCode: currencyCode,
    );
  }

  Future<void> deleteBudget(BudgetModel budget) async {
    if (budget.id == null) return;
    await _budgetRepo.deleteBudget(budget.id!);
    await _notificationService.resetAlertsForBudget(budget);
    await _reloadBudgets();
  }

  /// Checks 75%, 90%, and 100% spending thresholds for [monthKey] and triggers
  /// local notifications while preventing duplicates.
  Future<List<String>> evaluateAlertsForMonth({
    required String monthKey,
    required List<TransactionModel> transactions,
    required bool notificationsEnabled,
    String currencyCode = AppConstants.defaultCurrencyCode,
  }) async {
    final progress = progressForMonth(monthKey, transactions);
    return _notificationService.checkAndNotifyBudgetThresholds(
      budgets: progress,
      notificationsEnabled: notificationsEnabled,
      currencyCode: currencyCode,
    );
  }

  Future<void> clearAllAlertHistoryAndReload() async {
    await _notificationService.clearAlertHistory();
    await loadBudgets();
  }

  Future<void> _reloadBudgets() async {
    _budgets = await _budgetRepo.getAllBudgets();
    _errorMessage = null;
    notifyListeners();
  }
}
