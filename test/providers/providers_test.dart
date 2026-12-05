import 'dart:io';

import 'package:ai_expense_tracker/database/database_helper.dart';
import 'package:ai_expense_tracker/models/budget_model.dart';
import 'package:ai_expense_tracker/models/transaction_model.dart';
import 'package:ai_expense_tracker/providers/budget_provider.dart';
import 'package:ai_expense_tracker/providers/theme_provider.dart';
import 'package:ai_expense_tracker/providers/transaction_provider.dart';
import 'package:ai_expense_tracker/repositories/budget_repository.dart';
import 'package:ai_expense_tracker/repositories/category_repository.dart';
import 'package:ai_expense_tracker/repositories/transaction_repository.dart';
import 'package:ai_expense_tracker/services/notification_service.dart';
import 'package:ai_expense_tracker/utils/app_constants.dart';
import 'package:ai_expense_tracker/utils/date_helpers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _RecordingDispatcher implements LocalNotificationDispatcher {
  final List<String> titles = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    titles.add(title);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Providers (State Management & Calculations)', () {
    late Directory tempDir;
    late DatabaseHelper dbHelper;
    late TransactionProvider txProvider;
    late BudgetProvider budgetProvider;
    late ThemeProvider themeProvider;
    late _RecordingDispatcher dispatcher;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tempDir = await Directory.systemTemp.createTemp('ai_expense_prov_test_');
      dbHelper = DatabaseHelper.withPath(
        p.join(tempDir.path, AppConstants.databaseName),
      );
      dispatcher = _RecordingDispatcher();

      txProvider = TransactionProvider(
        transactionRepository: TransactionRepository(databaseHelper: dbHelper),
        categoryRepository: CategoryRepository(databaseHelper: dbHelper),
      );
      budgetProvider = BudgetProvider(
        budgetRepository: BudgetRepository(databaseHelper: dbHelper),
        notificationService:
            NotificationService(dispatcher: dispatcher, prefs: prefs),
      );
      themeProvider = ThemeProvider(prefs: prefs);

      await Future.wait([
        txProvider.loadData(),
        budgetProvider.loadBudgets(),
        themeProvider.loadPreferences(),
      ]);
    });

    tearDown(() async {
      await dbHelper.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('computes reactive balance (Income - Expenses), search, filter & sort',
        () async {
      final now = DateTime.now();
      await txProvider.addTransaction(
        TransactionModel(
          title: 'Monthly Salary',
          amount: 100000,
          type: AppConstants.typeIncome,
          category: 'Salary',
          date: now,
          createdAt: now,
        ),
      );
      await txProvider.addTransaction(
        TransactionModel(
          title: 'Supermarket groceries',
          amount: 12000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: now.subtract(const Duration(days: 1)),
          createdAt: now,
        ),
      );
      await txProvider.addTransaction(
        TransactionModel(
          title: 'Uber to campus',
          amount: 1500,
          type: AppConstants.typeExpense,
          category: 'Transport',
          date: now,
          createdAt: now,
        ),
      );

      expect(txProvider.totalIncome, 100000);
      expect(txProvider.totalExpenses, 13500);
      expect(txProvider.totalBalance, 86500);

      // Search filter.
      txProvider.setSearchQuery('uber');
      expect(txProvider.filteredTransactions, hasLength(1));
      expect(txProvider.filteredTransactions.first.category, 'Transport');

      // Type filter & sort by amount highest.
      txProvider.clearFilters();
      txProvider.setTypeFilter(AppConstants.typeExpense);
      txProvider.setSortOrder(TransactionSort.amountHighest);
      expect(txProvider.filteredTransactions, hasLength(2));
      expect(txProvider.filteredTransactions.first.amount, 12000);
    });

    test('calculates budget remaining/exceeded and emits threshold alerts',
        () async {
      final now = DateTime.now();
      final monthKey = DateHelpers.toMonthKey(now);

      await txProvider.addTransaction(
        TransactionModel(
          title: 'Grocery shopping',
          amount: 8000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: now,
          createdAt: now,
        ),
      );

      await budgetProvider.addBudget(
        BudgetModel(
          category: 'Food & Groceries',
          amount: 10000,
          month: monthKey,
          createdAt: now,
        ),
        transactions: txProvider.transactions,
        notificationsEnabled: true,
      );

      final progressList = budgetProvider.progressForMonth(
        monthKey,
        txProvider.transactions,
      );
      expect(progressList, hasLength(1));
      expect(progressList.first.spent, 8000);
      expect(progressList.first.remaining, 2000);
      expect(progressList.first.percentage, closeTo(80.0, 0.01));
      expect(progressList.first.status, BudgetStatus.warning75);
      expect(dispatcher.titles, hasLength(1));
      expect(dispatcher.titles.first, contains('75%'));

      // Push spending past 100%.
      await txProvider.addTransaction(
        TransactionModel(
          title: 'Extra dinner groceries',
          amount: 3500,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: now,
          createdAt: now,
        ),
      );
      await budgetProvider.evaluateAlertsForMonth(
        monthKey: monthKey,
        transactions: txProvider.transactions,
        notificationsEnabled: true,
      );

      final updated = budgetProvider.progressForMonth(
        monthKey,
        txProvider.transactions,
      );
      expect(updated.first.remaining, -1500);
      expect(updated.first.isExceeded, isTrue);
      expect(updated.first.exceededAmount, 1500);
      expect(dispatcher.titles, hasLength(2));
      expect(dispatcher.titles.last, contains('Exceeded'));
    });

    test('ThemeProvider persists dark mode, currency, and notification prefs',
        () async {
      expect(themeProvider.themeMode, ThemeMode.light);
      expect(themeProvider.currencyCode, 'PKR');
      expect(themeProvider.notificationsEnabled, isTrue);

      await themeProvider.setDarkMode(true);
      await themeProvider.setCurrency('USD');
      await themeProvider.setNotificationsEnabled(false);

      // Re-instantiate ThemeProvider to verify persistence across restarts.
      final prefs = await SharedPreferences.getInstance();
      final reloaded = ThemeProvider(prefs: prefs);
      await reloaded.loadPreferences();

      expect(reloaded.isDarkMode, isTrue);
      expect(reloaded.currencyCode, 'USD');
      expect(reloaded.notificationsEnabled, isFalse);
    });
  });
}
