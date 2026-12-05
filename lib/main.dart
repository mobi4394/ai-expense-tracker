import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/app.dart';
import 'database/database_helper.dart';
import 'providers/budget_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/transaction_provider.dart';
import 'repositories/budget_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/chat_repository.dart';
import 'repositories/transaction_repository.dart';
import 'services/ai_chat_service.dart';
import 'services/financial_tools_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize local services and persisted preferences.
  final themeProvider = ThemeProvider();
  await themeProvider.loadPreferences();

  final notificationService = NotificationService();
  await notificationService.initialize();

  // Ensure SQLite database is initialized (and migrated non-destructively to v2).
  final dbHelper = DatabaseHelper.instance;
  await dbHelper.database;

  final transactionRepo = TransactionRepository(databaseHelper: dbHelper);
  final categoryRepo = CategoryRepository(databaseHelper: dbHelper);
  final budgetRepo = BudgetRepository(databaseHelper: dbHelper);
  final chatRepo = ChatRepository(databaseHelper: dbHelper);

  final transactionProvider = TransactionProvider(
    transactionRepository: transactionRepo,
    categoryRepository: categoryRepo,
  );
  final budgetProvider = BudgetProvider(
    budgetRepository: budgetRepo,
    notificationService: notificationService,
  );
  final financialTools = FinancialToolsService(
    transactionRepository: transactionRepo,
    budgetRepository: budgetRepo,
  );
  final chatProvider = ChatProvider(
    chatRepository: chatRepo,
    chatService: AiChatService(financialTools: financialTools),
  );

  // Load persisted financial data and chat history before presenting the app.
  await Future.wait([
    transactionProvider.loadData(),
    budgetProvider.loadBudgets(),
    chatProvider.loadHistory(),
  ]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<TransactionProvider>.value(
          value: transactionProvider,
        ),
        ChangeNotifierProvider<BudgetProvider>.value(value: budgetProvider),
        ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
      ],
      child: const AiExpenseTrackerApp(),
    ),
  );
}
