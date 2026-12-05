import 'package:flutter/material.dart';

import '../models/budget_model.dart';
import '../models/transaction_model.dart';
import '../screens/ai_assistant/ai_assistant_screen.dart';
import '../screens/budgets/add_budget_screen.dart';
import '../screens/transactions/add_transaction_screen.dart';
import '../screens/transactions/transaction_details_screen.dart';

/// Arguments passed when opening [AddBudgetScreen].
class AddBudgetArgs {
  const AddBudgetArgs({
    this.existingBudget,
    this.initialMonth,
    this.preferOverall = false,
  });

  final BudgetModel? existingBudget;
  final String? initialMonth;
  final bool preferOverall;
}

/// Centralized route names and route factory.
class AppRoutes {
  AppRoutes._();

  static const String home = '/';
  static const String addTransaction = '/transactions/add';
  static const String transactionDetails = '/transactions/details';
  static const String addBudget = '/budgets/add';
  static const String aiAssistant = '/ai-assistant';

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case addTransaction:
        final existing = settings.arguments as TransactionModel?;
        return MaterialPageRoute<bool>(
          builder: (_) => AddTransactionScreen(existingTransaction: existing),
          settings: settings,
        );

      case transactionDetails:
        final tx = settings.arguments as TransactionModel;
        return MaterialPageRoute<void>(
          builder: (_) => TransactionDetailsScreen(transaction: tx),
          settings: settings,
        );

      case addBudget:
        final args = settings.arguments as AddBudgetArgs?;
        return MaterialPageRoute<bool>(
          builder: (_) => AddBudgetScreen(args: args),
          settings: settings,
        );

      case aiAssistant:
        final initialPrompt = settings.arguments as String?;
        return MaterialPageRoute<void>(
          builder: (_) => AiAssistantScreen(initialPrompt: initialPrompt),
          settings: settings,
        );

      default:
        return null;
    }
  }
}
