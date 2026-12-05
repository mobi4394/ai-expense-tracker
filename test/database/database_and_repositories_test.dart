import 'dart:io';

import 'package:ai_expense_tracker/database/database_helper.dart';
import 'package:ai_expense_tracker/models/budget_model.dart';
import 'package:ai_expense_tracker/models/transaction_model.dart';
import 'package:ai_expense_tracker/repositories/budget_repository.dart';
import 'package:ai_expense_tracker/repositories/category_repository.dart';
import 'package:ai_expense_tracker/repositories/transaction_repository.dart';
import 'package:ai_expense_tracker/utils/app_constants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SQLite DatabaseHelper & Repositories', () {
    late Directory tempDir;
    late String dbPath;
    late DatabaseHelper dbHelper;
    late TransactionRepository txRepo;
    late CategoryRepository catRepo;
    late BudgetRepository budgetRepo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ai_expense_db_test_');
      dbPath = p.join(tempDir.path, AppConstants.databaseName);
      dbHelper = DatabaseHelper.withPath(dbPath);
      txRepo = TransactionRepository(databaseHelper: dbHelper);
      catRepo = CategoryRepository(databaseHelper: dbHelper);
      budgetRepo = BudgetRepository(databaseHelper: dbHelper);
    });

    tearDown(() async {
      await dbHelper.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('seeds all 15 default categories on initial database creation',
        () async {
      final expenseCats =
          await catRepo.getCategoriesByType(AppConstants.typeExpense);
      final incomeCats =
          await catRepo.getCategoriesByType(AppConstants.typeIncome);

      expect(expenseCats, hasLength(10));
      expect(incomeCats, hasLength(5));
      expect(
        expenseCats.map((c) => c.name),
        containsAll([
          'Food & Groceries',
          'Transport',
          'Shopping',
          'Bills & Utilities',
          'Education',
          'Entertainment',
          'Health',
          'Rent',
          'Personal Care',
          'Other',
        ]),
      );
      expect(
        incomeCats.map((c) => c.name),
        containsAll([
          'Salary',
          'Freelancing',
          'Business',
          'Gift',
          'Other Income',
        ]),
      );
    });

    test('performs full transaction CRUD and enforces input validation',
        () async {
      // Invalid inputs must fail.
      await expectLater(
        () => txRepo.insertTransaction(
          TransactionModel(
            title: '',
            amount: 500,
            type: AppConstants.typeExpense,
            category: 'Other',
            date: DateTime(2026, 11, 10),
            createdAt: DateTime(2026, 11, 10),
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        () => txRepo.insertTransaction(
          TransactionModel(
            title: 'Zero spend',
            amount: 0,
            type: AppConstants.typeExpense,
            category: 'Other',
            date: DateTime(2026, 11, 10),
            createdAt: DateTime(2026, 11, 10),
          ),
        ),
        throwsArgumentError,
      );

      // Create.
      final created = await txRepo.insertTransaction(
        TransactionModel(
          title: 'Supermarket groceries',
          amount: 4500,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 11, 10),
          note: 'Weekly fruits and milk',
          createdAt: DateTime(2026, 11, 10, 12, 0),
        ),
      );
      expect(created.id, isNotNull);

      // Read.
      final fetched = await txRepo.getTransactionById(created.id!);
      expect(fetched, isNotNull);
      expect(fetched!.title, 'Supermarket groceries');
      expect(fetched.amount, 4500);

      // Update.
      final updatedCount = await txRepo.updateTransaction(
        fetched.copyWith(title: 'Updated groceries', amount: 5200),
      );
      expect(updatedCount, 1);
      final afterUpdate = await txRepo.getTransactionById(created.id!);
      expect(afterUpdate!.title, 'Updated groceries');
      expect(afterUpdate.amount, 5200);

      // Delete.
      final deletedCount = await txRepo.deleteTransaction(created.id!);
      expect(deletedCount, 1);
      expect(await txRepo.getTransactionById(created.id!), isNull);
    });

    test('persists transactions and budgets across database close and reopen',
        () async {
      await txRepo.insertTransaction(
        TransactionModel(
          title: 'Monthly Salary',
          amount: 85000,
          type: AppConstants.typeIncome,
          category: 'Salary',
          date: DateTime(2026, 11, 1),
          createdAt: DateTime(2026, 11, 1),
        ),
      );
      await budgetRepo.insertBudget(
        BudgetModel(
          category: null,
          amount: 50000,
          month: '2026-11',
          createdAt: DateTime(2026, 11, 1),
        ),
      );

      // Simulate app termination and fresh restart.
      await dbHelper.close();

      final reopenedHelper = DatabaseHelper.withPath(dbPath);
      final reopenedTxRepo = TransactionRepository(databaseHelper: reopenedHelper);
      final reopenedCatRepo = CategoryRepository(databaseHelper: reopenedHelper);
      final reopenedBudgetRepo = BudgetRepository(databaseHelper: reopenedHelper);

      final txs = await reopenedTxRepo.getAllTransactions();
      final cats = await reopenedCatRepo.getAllCategories();
      final budgets = await reopenedBudgetRepo.getBudgetsForMonth('2026-11');

      expect(txs, hasLength(1));
      expect(txs.first.amount, 85000);
      expect(cats, hasLength(15)); // Not duplicated on reopen.
      expect(budgets, hasLength(1));
      expect(budgets.first.isOverall, isTrue);

      await reopenedHelper.close();
    });

    test('prevents duplicate budgets for same category and month', () async {
      await budgetRepo.insertBudget(
        BudgetModel(
          category: 'Shopping',
          amount: 10000,
          month: '2026-11',
          createdAt: DateTime(2026, 11, 1),
        ),
      );

      await expectLater(
        () => budgetRepo.insertBudget(
          BudgetModel(
            category: 'shopping', // Case-insensitive duplicate.
            amount: 12000,
            month: '2026-11',
            createdAt: DateTime(2026, 11, 2),
          ),
        ),
        throwsStateError,
      );
    });

    test('clearAllUserData removes user entries and keeps default categories',
        () async {
      await txRepo.insertTransaction(
        TransactionModel(
          title: 'Bus fare',
          amount: 200,
          type: AppConstants.typeExpense,
          category: 'Transport',
          date: DateTime(2026, 11, 12),
          createdAt: DateTime(2026, 11, 12),
        ),
      );
      await budgetRepo.insertBudget(
        BudgetModel(
          category: 'Transport',
          amount: 5000,
          month: '2026-11',
          createdAt: DateTime(2026, 11, 12),
        ),
      );

      await dbHelper.clearAllUserData();

      expect(await txRepo.getAllTransactions(), isEmpty);
      expect(await budgetRepo.getAllBudgets(), isEmpty);
      expect(await catRepo.getAllCategories(), hasLength(15));
    });
  });
}
