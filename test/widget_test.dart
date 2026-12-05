import 'dart:io';

import 'package:ai_expense_tracker/app/app.dart';
import 'package:ai_expense_tracker/database/database_helper.dart';
import 'package:ai_expense_tracker/models/transaction_model.dart';
import 'package:ai_expense_tracker/providers/budget_provider.dart';
import 'package:ai_expense_tracker/providers/chat_provider.dart';
import 'package:ai_expense_tracker/providers/theme_provider.dart';
import 'package:ai_expense_tracker/providers/transaction_provider.dart';
import 'package:ai_expense_tracker/repositories/budget_repository.dart';
import 'package:ai_expense_tracker/repositories/category_repository.dart';
import 'package:ai_expense_tracker/repositories/chat_repository.dart';
import 'package:ai_expense_tracker/repositories/transaction_repository.dart';
import 'package:ai_expense_tracker/screens/ai_assistant/ai_assistant_screen.dart';
import 'package:ai_expense_tracker/screens/transactions/add_transaction_screen.dart';
import 'package:ai_expense_tracker/services/ai_chat_service.dart';
import 'package:ai_expense_tracker/services/financial_tools_service.dart';
import 'package:ai_expense_tracker/services/notification_service.dart';
import 'package:ai_expense_tracker/utils/app_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoopNotificationDispatcher implements LocalNotificationDispatcher {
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

  group('AI Expense Tracker End-to-End Widget Flows', () {
    late Directory tempDir;
    late DatabaseHelper dbHelper;
    late TransactionProvider txProvider;
    late BudgetProvider budgetProvider;
    late ThemeProvider themeProvider;
    late ChatProvider chatProvider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tempDir = await Directory.systemTemp.createTemp('ai_expense_widget_');
      dbHelper = DatabaseHelper.withPath(
        p.join(tempDir.path, AppConstants.databaseName),
      );
      final txRepo = TransactionRepository(databaseHelper: dbHelper);
      final budgetRepo = BudgetRepository(databaseHelper: dbHelper);
      txProvider = TransactionProvider(
        transactionRepository: txRepo,
        categoryRepository: CategoryRepository(databaseHelper: dbHelper),
      );
      budgetProvider = BudgetProvider(
        budgetRepository: budgetRepo,
        notificationService: NotificationService(
          dispatcher: _NoopNotificationDispatcher(),
          prefs: prefs,
        ),
      );
      themeProvider = ThemeProvider(prefs: prefs);
      chatProvider = ChatProvider(
        chatRepository: ChatRepository(databaseHelper: dbHelper),
        chatService: AiChatService(
          financialTools: FinancialToolsService(
            transactionRepository: txRepo,
            budgetRepository: budgetRepo,
          ),
        ),
        typingDelay: Duration.zero,
      );

      await Future.wait([
        txProvider.loadData(),
        budgetProvider.loadBudgets(),
        themeProvider.loadPreferences(),
        chatProvider.loadHistory(),
      ]);
    });

    tearDown(() async {
      await dbHelper.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Widget buildTestApp({
      bool showSplash = false,
      Duration splashDuration = const Duration(milliseconds: 200),
    }) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
          ChangeNotifierProvider<TransactionProvider>.value(value: txProvider),
          ChangeNotifierProvider<BudgetProvider>.value(value: budgetProvider),
          ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
        ],
        child: AiExpenseTrackerApp(
          showSplash: showSplash,
          splashDuration: splashDuration,
        ),
      );
    }

    void setPhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    /// Lets real-isolate SQLite FFI operations finish before settling animations.
    Future<void> settleWithDb(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (i >= 4 &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    testWidgets('displays branded SplashScreen with logo and transitions cleanly',
        (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        buildTestApp(
          showSplash: true,
          splashDuration: const Duration(milliseconds: 250),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('AI Expense Tracker'), findsOneWidget);
      expect(find.text('Track. Analyze. Save.'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);

      // Advance past splash duration + fade transition.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('Total Available Balance'), findsOneWidget);
    });

    testWidgets('shows empty state, navigates all 5 tabs, and toggles dark mode',
        (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Dashboard empty state & AI Assistant card.
      expect(find.text('Welcome to AI Expense Tracker'), findsOneWidget);
      expect(find.text('Total Available Balance'), findsOneWidget);
      expect(find.text('AI Financial Assistant'), findsOneWidget);

      // Navigate through all 5 bottom navigation tabs.
      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();
      expect(find.text('No Transactions Yet'), findsOneWidget);

      await tester.tap(find.text('Budgets'));
      await tester.pumpAndSettle();
      expect(find.text('Monthly Budgets'), findsOneWidget);

      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Analytics & Reports'), findsOneWidget);
      expect(find.text('No Analytics Data Yet'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Currency'), findsOneWidget);
      expect(find.text('Dark Mode'), findsOneWidget);
      expect(find.text('Track. Analyze. Save.'), findsOneWidget);

      // Toggle Dark Mode and verify ThemeProvider updates.
      await tester.tap(find.text('Dark Mode'));
      await settleWithDb(tester);
      expect(themeProvider.isDarkMode, isTrue);
    });

    testWidgets(
        'AI Financial Assistant welcome prompts, SQLite Q&A, and Transaction Assistant Confirm/Cancel flow',
        (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Open AI Financial Assistant via Dashboard card.
      await tester.tap(find.text('AI Financial Assistant'));
      await tester.pumpAndSettle();

      // Verify welcome experience and all 6 suggested questions.
      expect(
        find.text("Hello! I'm your AI Financial Assistant."),
        findsOneWidget,
      );
      expect(find.text('How much did I spend this month?'), findsOneWidget);
      expect(find.text('Where is most of my money going?'), findsOneWidget);
      expect(find.text('How much money do I have left?'), findsOneWidget);
      expect(find.text('Am I exceeding my budget?'), findsOneWidget);

      final chatListScrollable = find
          .descendant(
            of: find.byType(AiAssistantScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Give me my financial summary.'),
        150,
        scrollable: chatListScrollable,
      );
      expect(find.text('How can I save more money?'), findsOneWidget);
      expect(find.text('Give me my financial summary.'), findsOneWidget);

      // Scroll back and tap suggested question on empty DB.
      await tester.scrollUntilVisible(
        find.text('How much did I spend this month?'),
        -150,
        scrollable: chatListScrollable,
      );
      await tester.tap(find.text('How much did I spend this month?'));
      await settleWithDb(tester);
      expect(find.textContaining('no recorded expenses'), findsOneWidget);

      // Log an expense via natural language and tap Confirm Transaction.
      await tester.enterText(
        find.byType(TextField),
        'I spent 500 rupees on lunch',
      );
      await tester.tap(find.byIcon(Icons.send_rounded));
      await settleWithDb(tester);

      expect(find.text('Confirm Transaction'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(txProvider.transactions, isEmpty);

      await tester.tap(find.text('Confirm Transaction'));
      await settleWithDb(tester);

      expect(txProvider.transactions, hasLength(1));
      expect(txProvider.totalExpenses, 500);
      expect(find.text('Confirmed & added to database'), findsOneWidget);

      // Ask monthly spending again — should now reflect the real PKR 500 record!
      await tester.enterText(
        find.byType(TextField),
        'How much did I spend this month?',
      );
      await tester.tap(find.byIcon(Icons.send_rounded));
      await settleWithDb(tester);
      expect(find.textContaining('PKR 500'), findsWidgets);

      // Log an income description and CANCEL it -> must not insert into DB.
      await tester.enterText(
        find.byType(TextField),
        'Received 10000 freelance payment',
      );
      await tester.tap(find.byIcon(Icons.send_rounded));
      await settleWithDb(tester);

      await tester.tap(find.text('Cancel'));
      await settleWithDb(tester);
      expect(txProvider.transactions, hasLength(1));
      expect(txProvider.totalIncome, 0);
      expect(find.text('Cancelled — not added'), findsOneWidget);
    });

    testWidgets(
        'adds transaction with live AI categorization, edits it, updates dashboard, and deletes with confirmation',
        (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Open Add Transaction screen from FAB.
      await tester.tap(find.byTooltip('Add Transaction'));
      await tester.pumpAndSettle();

      // Enter title and confirm offline AI suggests Food & Groceries.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title *'),
        'Bought groceries from supermarket',
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Smart suggestion: Food & Groceries'),
        findsOneWidget,
      );

      // Enter valid amount and save.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (PKR) *'),
        '3500',
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Save Transaction'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(AddTransactionScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Transaction'));
      await settleWithDb(tester);

      // Dashboard should now show updated expense, negative balance, and AI Insights.
      expect(find.text('Welcome to AI Expense Tracker'), findsNothing);
      expect(find.text('AI Financial Insights'), findsOneWidget);
      expect(txProvider.totalExpenses, 3500);
      expect(txProvider.totalBalance, -3500);

      // Navigate to Transactions tab and open details.
      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();
      expect(find.text('Bought groceries from supermarket'), findsOneWidget);

      await tester.tap(find.text('Bought groceries from supermarket'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction Details'), findsOneWidget);

      // Edit transaction amount to 4200.
      await tester.tap(find.byTooltip('Edit transaction'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (PKR) *'),
        '4200',
      );
      // Dismiss any lingering floating SnackBar from the prior save.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Update Transaction'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(AddTransactionScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update Transaction'));
      await settleWithDb(tester);

      expect(txProvider.totalExpenses, 4200);
      expect(find.text('-PKR 4,200'), findsOneWidget);

      // Delete with confirmation dialog.
      await tester.tap(find.byTooltip('Delete transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Transaction?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await settleWithDb(tester);

      expect(txProvider.transactions, isEmpty);
      expect(find.text('No Transactions Yet'), findsOneWidget);
    });

    testWidgets(
        'creates monthly budget, renders analytics charts & filters, and clears data with confirmation',
        (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Add one income and one expense via provider to exercise live charts.
      await tester.runAsync(() async {
        final now = DateTime.now();
        await txProvider.addTransaction(
          TransactionModel(
            title: 'Monthly salary',
            amount: 50000,
            type: AppConstants.typeIncome,
            category: 'Salary',
            date: now,
            createdAt: now,
          ),
        );
        await txProvider.addTransaction(
          TransactionModel(
            title: 'Purchased new shoes',
            amount: 8000,
            type: AppConstants.typeExpense,
            category: 'Shopping',
            date: now,
            createdAt: now,
          ),
        );
      });
      await tester.pumpAndSettle();

      // Open Budgets tab and create a category budget.
      await tester.tap(find.text('Budgets'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('New Budget'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Monthly Limit (PKR) *'),
        '15000',
      );
      await tester.ensureVisible(find.text('Save Budget'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Budget'));
      await settleWithDb(tester);

      expect(budgetProvider.allBudgets, hasLength(1));
      expect(find.text('Food & Groceries'), findsOneWidget);
      expect(find.text('On Track'), findsOneWidget);

      // Open Analytics tab and verify charts + date filters render cleanly.
      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Category Distribution'), findsOneWidget);
      expect(find.text('Income vs Expense Comparison'), findsOneWidget);

      await tester.ensureVisible(find.text('This Week'));
      await tester.tap(find.text('This Week'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Previous Month'));
      await tester.tap(find.text('Previous Month'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('This Year'));
      await tester.tap(find.text('This Year'));
      await tester.pumpAndSettle();

      // Open Settings and test Clear All Application Data confirmation flow.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Clear All Application Data'));
      await tester.tap(find.text('Clear All Application Data'));
      await tester.pumpAndSettle();
      expect(find.text('Clear All Application Data?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Clear Everything'));
      await settleWithDb(tester);

      expect(txProvider.transactions, isEmpty);
      expect(budgetProvider.allBudgets, isEmpty);
    });
  });
}
