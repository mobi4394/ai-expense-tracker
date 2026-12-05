import 'package:flutter/foundation.dart';

import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../repositories/category_repository.dart';
import '../repositories/transaction_repository.dart';
import '../utils/app_constants.dart';
import '../utils/date_helpers.dart';

/// Holds monthly aggregated income and expense totals for charts.
class MonthlyCashFlow {
  const MonthlyCashFlow({
    required this.monthStart,
    required this.income,
    required this.expense,
  });

  final DateTime monthStart;
  final double income;
  final double expense;

  String get monthKey => DateHelpers.toMonthKey(monthStart);
  String get shortLabel => DateHelpers.formatShortMonth(monthStart);
}

/// Central reactive state manager for transactions, categories, and financial aggregates.
class TransactionProvider extends ChangeNotifier {
  TransactionProvider({
    TransactionRepository? transactionRepository,
    CategoryRepository? categoryRepository,
  })  : _transactionRepo = transactionRepository ?? TransactionRepository(),
        _categoryRepo = categoryRepository ?? CategoryRepository();

  final TransactionRepository _transactionRepo;
  final CategoryRepository _categoryRepo;

  List<TransactionModel> _transactions = const [];
  List<CategoryModel> _categories = const [];
  bool _isLoading = false;
  String? _errorMessage;

  // Interactive filter & sort state for the Transactions screen.
  String _searchQuery = '';
  String? _typeFilter; // null = All, 'income', or 'expense'
  String? _categoryFilter; // null = All
  TransactionSort _sortOrder = TransactionSort.dateNewest;

  // Getters.
  List<TransactionModel> get transactions => List.unmodifiable(_transactions);
  List<CategoryModel> get categories => List.unmodifiable(_categories);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String get searchQuery => _searchQuery;
  String? get typeFilter => _typeFilter;
  String? get categoryFilter => _categoryFilter;
  TransactionSort get sortOrder => _sortOrder;

  bool get hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _typeFilter != null ||
      _categoryFilter != null;

  List<CategoryModel> get expenseCategories =>
      _categories.where((c) => c.isExpense).toList();

  List<CategoryModel> get incomeCategories =>
      _categories.where((c) => c.isIncome).toList();

  List<CategoryModel> categoriesForType(String type) {
    return type == AppConstants.typeIncome
        ? incomeCategories
        : expenseCategories;
  }

  /// Overall financial calculations.
  double get totalIncome => _transactions
      .where((t) => t.isIncome)
      .fold<double>(0.0, (sum, t) => sum + t.amount);

  double get totalExpenses => _transactions
      .where((t) => t.isExpense)
      .fold<double>(0.0, (sum, t) => sum + t.amount);

  /// Balance = Total Income - Total Expenses.
  double get totalBalance => totalIncome - totalExpenses;

  /// Current month calculations.
  double get currentMonthExpenses =>
      expensesForMonth(DateHelpers.toMonthKey(DateTime.now()));

  double get currentMonthIncome =>
      incomeForMonth(DateHelpers.toMonthKey(DateTime.now()));

  double get currentMonthSavings => currentMonthIncome - currentMonthExpenses;

  List<TransactionModel> get recentTransactions =>
      _transactions.take(6).toList();

  /// Filtered and sorted transactions for the Transactions screen.
  List<TransactionModel> get filteredTransactions {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _transactions.where((t) {
      if (_typeFilter != null && t.type != _typeFilter) {
        return false;
      }
      if (_categoryFilter != null && t.category != _categoryFilter) {
        return false;
      }
      if (query.isNotEmpty) {
        final inTitle = t.title.toLowerCase().contains(query);
        final inCategory = t.category.toLowerCase().contains(query);
        final inNote = (t.note ?? '').toLowerCase().contains(query);
        if (!inTitle && !inCategory && !inNote) {
          return false;
        }
      }
      return true;
    }).toList();

    switch (_sortOrder) {
      case TransactionSort.dateNewest:
        filtered.sort((a, b) {
          final cmp = b.date.compareTo(a.date);
          return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
        });
        break;
      case TransactionSort.dateOldest:
        filtered.sort((a, b) {
          final cmp = a.date.compareTo(b.date);
          return cmp != 0 ? cmp : a.createdAt.compareTo(b.createdAt);
        });
        break;
      case TransactionSort.amountHighest:
        filtered.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case TransactionSort.amountLowest:
        filtered.sort((a, b) => a.amount.compareTo(b.amount));
        break;
    }

    return filtered;
  }

  /// Loads all transactions and categories from SQLite.
  Future<void> loadData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _transactionRepo.getAllTransactions(sort: TransactionSort.dateNewest),
        _categoryRepo.getAllCategories(),
      ]);
      _transactions = results[0] as List<TransactionModel>;
      _categories = results[1] as List<CategoryModel>;
    } catch (e) {
      _errorMessage = 'Could not load transactions. Please try again.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<TransactionModel> addTransaction(TransactionModel transaction) async {
    final created = await _transactionRepo.insertTransaction(transaction);
    await _reloadTransactions();
    return created;
  }

  Future<void> updateTransaction(TransactionModel transaction) async {
    await _transactionRepo.updateTransaction(transaction);
    await _reloadTransactions();
  }

  Future<void> deleteTransaction(int id) async {
    await _transactionRepo.deleteTransaction(id);
    await _reloadTransactions();
  }

  Future<CategoryModel> addCustomCategory({
    required String name,
    required String type,
    String icon = 'category',
  }) async {
    final created = await _categoryRepo.insertCategory(
      CategoryModel(name: name, type: type, icon: icon, isDefault: false),
    );
    _categories = await _categoryRepo.getAllCategories();
    notifyListeners();
    return created;
  }

  Future<void> clearAllData() async {
    await _transactionRepo.clearAllData();
    _searchQuery = '';
    _typeFilter = null;
    _categoryFilter = null;
    await loadData();
  }

  Future<void> _reloadTransactions() async {
    _transactions = await _transactionRepo.getAllTransactions(
      sort: TransactionSort.dateNewest,
    );
    _errorMessage = null;
    notifyListeners();
  }

  // Filter & sort controls.
  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void setTypeFilter(String? type) {
    if (_typeFilter == type) return;
    _typeFilter = type;
    // Reset category filter if it does not match the selected transaction type.
    if (_categoryFilter != null && type != null) {
      final validNames = categoriesForType(type).map((c) => c.name).toSet();
      if (!validNames.contains(_categoryFilter)) {
        _categoryFilter = null;
      }
    }
    notifyListeners();
  }

  void setCategoryFilter(String? category) {
    if (_categoryFilter == category) return;
    _categoryFilter = category;
    notifyListeners();
  }

  void setSortOrder(TransactionSort sort) {
    if (_sortOrder == sort) return;
    _sortOrder = sort;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _typeFilter = null;
    _categoryFilter = null;
    notifyListeners();
  }

  // Aggregation helpers for Dashboard, Budgets, and Analytics.

  double expensesForMonth(String monthKey, {String? category}) {
    return _transactions
        .where((t) =>
            t.isExpense &&
            DateHelpers.toMonthKey(t.date) == monthKey &&
            (category == null ||
                t.category.toLowerCase() == category.toLowerCase()))
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  double incomeForMonth(String monthKey) {
    return _transactions
        .where((t) => t.isIncome && DateHelpers.toMonthKey(t.date) == monthKey)
        .fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  List<TransactionModel> transactionsInWindow(DateWindow window) {
    return _transactions.where((t) => window.contains(t.date)).toList();
  }

  /// Category-wise expense totals sorted descending by amount.
  Map<String, double> categoryExpenseTotals({DateWindow? window}) {
    final source = window == null ? _transactions : transactionsInWindow(window);
    final totals = <String, double>{};
    for (final tx in source) {
      if (!tx.isExpense) continue;
      totals[tx.category] = (totals[tx.category] ?? 0.0) + tx.amount;
    }
    final sortedEntries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map<String, double>.fromEntries(sortedEntries);
  }

  /// Last [monthCount] months of income and expense totals in chronological order.
  List<MonthlyCashFlow> monthlyCashFlows({
    int monthCount = 6,
    DateTime? referenceDate,
  }) {
    final months = DateHelpers.recentMonths(
      monthCount,
      reference: referenceDate,
    );
    return months.map((monthStart) {
      final key = DateHelpers.toMonthKey(monthStart);
      return MonthlyCashFlow(
        monthStart: monthStart,
        income: incomeForMonth(key),
        expense: expensesForMonth(key),
      );
    }).toList();
  }

  /// Expense totals indexed by weekday (1 = Monday ... 7 = Sunday) within [window].
  Map<int, double> weekdayExpenseTotals(DateWindow window) {
    final map = <int, double>{
      for (var day = 1; day <= 7; day++) day: 0.0,
    };
    for (final tx in transactionsInWindow(window)) {
      if (!tx.isExpense) continue;
      map[tx.date.weekday] = (map[tx.date.weekday] ?? 0.0) + tx.amount;
    }
    return map;
  }

  /// Resolves stored icon key for a category name.
  String? iconKeyForCategory(String categoryName) {
    for (final c in _categories) {
      if (c.name.toLowerCase() == categoryName.toLowerCase()) {
        return c.icon;
      }
    }
    return null;
  }
}
