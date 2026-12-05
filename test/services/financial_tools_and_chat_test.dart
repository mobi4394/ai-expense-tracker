import 'dart:io';

import 'package:ai_expense_tracker/database/database_helper.dart';
import 'package:ai_expense_tracker/models/budget_model.dart';
import 'package:ai_expense_tracker/models/chat_message_model.dart';
import 'package:ai_expense_tracker/models/transaction_model.dart';
import 'package:ai_expense_tracker/providers/budget_provider.dart';
import 'package:ai_expense_tracker/providers/chat_provider.dart';
import 'package:ai_expense_tracker/providers/theme_provider.dart';
import 'package:ai_expense_tracker/providers/transaction_provider.dart';
import 'package:ai_expense_tracker/repositories/budget_repository.dart';
import 'package:ai_expense_tracker/repositories/category_repository.dart';
import 'package:ai_expense_tracker/repositories/chat_repository.dart';
import 'package:ai_expense_tracker/repositories/transaction_repository.dart';
import 'package:ai_expense_tracker/services/ai_chat_service.dart';
import 'package:ai_expense_tracker/services/ai_intent_service.dart';
import 'package:ai_expense_tracker/services/financial_tools_service.dart';
import 'package:ai_expense_tracker/services/notification_service.dart';
import 'package:ai_expense_tracker/utils/app_constants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _SilentDispatcher implements LocalNotificationDispatcher {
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
  }) async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SQLite v1 -> v2 Non-Destructive Migration', () {
    test('preserves existing v1 financial records and adds chat_messages table',
        () async {
      final tempDir =
          await Directory.systemTemp.createTemp('ai_expense_v1_mig_');
      final dbPath = p.join(tempDir.path, AppConstants.databaseName);

      try {
        // Simulate an existing v1 database with pre-existing financial data.
        final v1Db = await openDatabase(
          dbPath,
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE transactions (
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
            await db.execute('''
              CREATE TABLE categories (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                type TEXT NOT NULL,
                icon TEXT,
                is_default INTEGER DEFAULT 0
              )
            ''');
            await db.execute('''
              CREATE TABLE budgets (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                category TEXT,
                amount REAL NOT NULL,
                month TEXT NOT NULL,
                created_at TEXT
              )
            ''');
            await db.insert('transactions', {
              'title': 'Legacy Salary',
              'amount': 95000.0,
              'type': 'income',
              'category': 'Salary',
              'date': DateTime(2026, 11, 1).toIso8601String(),
              'created_at': DateTime(2026, 11, 1).toIso8601String(),
            });
          },
        );
        await v1Db.close();

        // Open with upgraded v2 DatabaseHelper.
        final upgraded = DatabaseHelper.withPath(dbPath);
        final txRepo = TransactionRepository(databaseHelper: upgraded);
        final chatRepo = ChatRepository(databaseHelper: upgraded);

        final existingTxs = await txRepo.getAllTransactions();
        expect(existingTxs, hasLength(1));
        expect(existingTxs.first.title, 'Legacy Salary');
        expect(existingTxs.first.amount, 95000);

        // Chat table must work immediately after migration.
        final savedMsg = await chatRepo.insertMessage(
          ChatMessageModel(
            sender: ChatSender.user,
            content: 'How much money do I have left?',
            timestamp: DateTime(2026, 11, 20),
          ),
        );
        expect(savedMsg.id, isNotNull);
        expect(await chatRepo.getAllMessages(), hasLength(1));

        await upgraded.close();
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });

  group('FinancialToolsService, AiIntentService & AiChatService', () {
    late Directory tempDir;
    late String dbPath;
    late DatabaseHelper dbHelper;
    late TransactionRepository txRepo;
    late BudgetRepository budgetRepo;
    late ChatRepository chatRepo;
    late FinancialToolsService tools;
    late AiChatService chatService;
    final refDate = DateTime(2026, 11, 20);

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ai_chat_svc_test_');
      dbPath = p.join(tempDir.path, AppConstants.databaseName);
      dbHelper = DatabaseHelper.withPath(dbPath);
      txRepo = TransactionRepository(databaseHelper: dbHelper);
      budgetRepo = BudgetRepository(databaseHelper: dbHelper);
      chatRepo = ChatRepository(databaseHelper: dbHelper);
      tools = FinancialToolsService(
        transactionRepository: txRepo,
        budgetRepository: budgetRepo,
      );
      chatService = AiChatService(financialTools: tools);
    });

    tearDown(() async {
      await dbHelper.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<void> seedSampleFinances() async {
      await txRepo.insertTransaction(
        TransactionModel(
          title: 'Monthly Salary',
          amount: 100000,
          type: AppConstants.typeIncome,
          category: 'Salary',
          date: DateTime(2026, 11, 1),
          createdAt: DateTime(2026, 11, 1),
        ),
      );
      await txRepo.insertTransaction(
        TransactionModel(
          title: 'New shoes & jacket',
          amount: 12000,
          type: AppConstants.typeExpense,
          category: 'Shopping',
          date: DateTime(2026, 11, 5),
          createdAt: DateTime(2026, 11, 5),
        ),
      );
      await txRepo.insertTransaction(
        TransactionModel(
          title: 'Supermarket groceries',
          amount: 8000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 11, 12),
          createdAt: DateTime(2026, 11, 12),
        ),
      );
      // Previous month (Oct 2026) expense for comparison test.
      await txRepo.insertTransaction(
        TransactionModel(
          title: 'October groceries',
          amount: 10000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 10, 14),
          createdAt: DateTime(2026, 10, 14),
        ),
      );
      await budgetRepo.insertBudget(
        BudgetModel(
          category: 'Shopping',
          amount: 10000,
          month: '2026-11',
          createdAt: DateTime(2026, 11, 1),
        ),
      );
    }

    test('handles empty database truthfully without inventing figures',
        () async {
      final exp = await chatService.generateResponse(
        'How much did I spend this month?',
        referenceDate: refDate,
      );
      expect(exp.intent, FinancialIntent.monthlyExpenses);
      expect(exp.replyText, contains('no recorded expenses'));

      final bal = await chatService.generateResponse(
        'How much money do I have left?',
        referenceDate: refDate,
      );
      expect(bal.intent, FinancialIntent.currentBalance);
      expect(bal.replyText, contains('balance is 0'));

      final rec = await chatService.generateResponse(
        'How can I save more money?',
        referenceDate: refDate,
      );
      expect(rec.intent, FinancialIntent.savingRecommendations);
      expect(rec.replyText, contains("don't have any financial records"));
    });

    test('answers all core financial questions accurately from SQLite data',
        () async {
      await seedSampleFinances();

      // Verify controlled FinancialToolsService functions directly.
      expect(await tools.getTotalIncome(), 100000);
      expect(await tools.getTotalExpenses(), 30000);
      expect(await tools.getCurrentBalance(), 70000);
      expect(await tools.getMonthlyExpenses(referenceDate: refDate), 20000);
      expect((await tools.getRecentTransactions(limit: 2)), hasLength(2));

      // Monthly expenses.
      final monthlyExp = await chatService.generateResponse(
        'How much did I spend this month?',
        referenceDate: refDate,
      );
      expect(monthlyExp.intent, FinancialIntent.monthlyExpenses);
      expect(monthlyExp.replyText, contains('PKR 20,000'));

      // Monthly income.
      final monthlyInc = await chatService.generateResponse(
        'What is my income this month?',
        referenceDate: refDate,
      );
      expect(monthlyInc.intent, FinancialIntent.monthlyIncome);
      expect(monthlyInc.replyText, contains('PKR 100,000'));

      // Current balance.
      final balance = await chatService.generateResponse(
        'How much money do I have left?',
        referenceDate: refDate,
      );
      expect(balance.intent, FinancialIntent.currentBalance);
      expect(balance.replyText, contains('PKR 70,000'));

      // Highest category & targeted category spending.
      final highest = await chatService.generateResponse(
        'Where is most of my money going?',
        referenceDate: refDate,
      );
      expect(highest.intent, FinancialIntent.highestExpenseCategory);
      expect(highest.replyText, contains('Shopping'));
      expect(highest.replyText, contains('PKR 12,000'));

      final foodCat = await chatService.generateResponse(
        'How much did I spend on food?',
        referenceDate: refDate,
      );
      expect(foodCat.intent, FinancialIntent.categorySpending);
      expect(foodCat.replyText, contains('Food & Groceries'));
      expect(foodCat.replyText, contains('PKR 8,000'));

      // Budget status (Shopping 12,000 vs 10,000 -> exceeded).
      final budget = await chatService.generateResponse(
        'Am I exceeding my budget?',
        referenceDate: refDate,
      );
      expect(budget.intent, FinancialIntent.budgetStatus);
      expect(budget.replyText, contains('exceeded'));
      expect(budget.replyText, contains('Shopping'));

      // Monthly comparison (Nov 20,000 vs Oct 10,000 -> increased by 100%).
      final cmp = await chatService.generateResponse(
        'Compare this month with last month',
        referenceDate: refDate,
      );
      expect(cmp.intent, FinancialIntent.monthlyComparison);
      expect(cmp.replyText, contains('increased by 100%'));

      // Average daily expenses (distinguishes actual vs estimate).
      final daily = await chatService.generateResponse(
        'What is my average daily spending?',
        referenceDate: refDate,
      );
      expect(daily.intent, FinancialIntent.averageDailyExpenses);
      expect(daily.replyText, contains('PKR 1,000'));
      expect(daily.replyText.toLowerCase(), contains('estimate'));

      // Saving recommendations.
      final tips = await chatService.generateResponse(
        'How can I save more money?',
        referenceDate: refDate,
      );
      expect(tips.intent, FinancialIntent.savingRecommendations);
      expect(tips.replyText, contains('Shopping'));

      // Financial summary.
      final summary = await chatService.generateResponse(
        'Give me my financial summary.',
        referenceDate: refDate,
      );
      expect(summary.intent, FinancialIntent.financialSummary);
      expect(summary.replyText, contains('PKR 70,000'));
      expect(summary.replyText, contains('PKR 100,000'));

      // Unsupported question.
      final unsupported = await chatService.generateResponse(
        'What is the weather on Mars tomorrow?',
        referenceDate: refDate,
      );
      expect(unsupported.intent, FinancialIntent.unsupported);
      expect(unsupported.replyText, contains('How much did I spend'));
    });

    test(
        'Transaction Assistant detects expense & income, rejects invalid entries, and requires confirmation before SQLite writes',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final txProvider = TransactionProvider(
        transactionRepository: txRepo,
        categoryRepository: CategoryRepository(databaseHelper: dbHelper),
      );
      final budgetProvider = BudgetProvider(
        budgetRepository: budgetRepo,
        notificationService:
            NotificationService(dispatcher: _SilentDispatcher(), prefs: prefs),
      );
      final themeProvider = ThemeProvider(prefs: prefs);
      final chatProvider = ChatProvider(
        chatRepository: chatRepo,
        chatService: chatService,
        typingDelay: Duration.zero,
      );
      await Future.wait([
        txProvider.loadData(),
        budgetProvider.loadBudgets(),
        themeProvider.loadPreferences(),
        chatProvider.loadHistory(),
      ]);

      // 1. Invalid negative amount -> rejected, no proposal, no DB insert.
      await chatProvider.sendMessage('I spent -500 rupees on lunch');
      expect(chatProvider.messages.last.pendingTransaction, isNull);
      expect(
        chatProvider.messages.last.content,
        contains('greater than zero'),
      );
      expect(txProvider.transactions, isEmpty);

      // 2. Valid expense -> detected with category, NOT yet inserted.
      await chatProvider.sendMessage('I spent 500 rupees on lunch');
      final expenseProposalMsg = chatProvider.messages.last;
      expect(expenseProposalMsg.pendingTransaction, isNotNull);
      expect(expenseProposalMsg.pendingTransaction!.amount, 500);
      expect(expenseProposalMsg.pendingTransaction!.isExpense, isTrue);
      expect(
        expenseProposalMsg.pendingTransaction!.category,
        'Food & Groceries',
      );
      expect(txProvider.transactions, isEmpty); // Not inserted before confirm!

      // Confirm -> inserted into SQLite!
      final confirmed = await chatProvider.confirmPendingTransaction(
        expenseProposalMsg,
        transactionProvider: txProvider,
        budgetProvider: budgetProvider,
        themeProvider: themeProvider,
      );
      expect(confirmed, isTrue);
      expect(txProvider.transactions, hasLength(1));
      expect(txProvider.totalExpenses, 500);

      // 3. Valid income -> detected, then CANCELLED -> NOT inserted!
      await chatProvider.sendMessage('Received 50000 monthly salary');
      final incomeProposalMsg = chatProvider.messages.last;
      expect(incomeProposalMsg.pendingTransaction, isNotNull);
      expect(incomeProposalMsg.pendingTransaction!.amount, 50000);
      expect(incomeProposalMsg.pendingTransaction!.isIncome, isTrue);
      expect(incomeProposalMsg.pendingTransaction!.category, 'Salary');

      await chatProvider.cancelPendingTransaction(incomeProposalMsg);
      expect(txProvider.transactions, hasLength(1)); // Still only the confirmed expense!
      expect(txProvider.totalIncome, 0);

      // 4. Verify chat history persists after simulated app restart.
      final messageCountBeforeRestart = chatProvider.messages.length;
      await dbHelper.close();

      final reopenedDb = DatabaseHelper.withPath(dbPath);
      final reopenedChat = ChatProvider(
        chatRepository: ChatRepository(databaseHelper: reopenedDb),
        chatService: AiChatService(
          financialTools: FinancialToolsService(
            transactionRepository:
                TransactionRepository(databaseHelper: reopenedDb),
            budgetRepository: BudgetRepository(databaseHelper: reopenedDb),
          ),
        ),
        typingDelay: Duration.zero,
      );
      await reopenedChat.loadHistory();
      expect(reopenedChat.messages, hasLength(messageCountBeforeRestart));

      // 5. Clearing chat history must preserve financial records intact.
      await reopenedChat.clearConversation();
      expect(reopenedChat.messages, isEmpty);
      final remainingTxs = await TransactionRepository(databaseHelper: reopenedDb)
          .getAllTransactions();
      expect(remainingTxs, hasLength(1));
      expect(remainingTxs.first.amount, 500);

      await reopenedDb.close();
    });
  });
}
