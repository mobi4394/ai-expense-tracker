import 'package:ai_expense_tracker/models/budget_model.dart';
import 'package:ai_expense_tracker/models/transaction_model.dart';
import 'package:ai_expense_tracker/services/ai_insights_service.dart';
import 'package:ai_expense_tracker/utils/app_constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AiInsightsService', () {
    const service = AiInsightsService();
    final refDate = DateTime(2026, 11, 20);

    test('handles empty transaction list without fabricating data', () {
      final insights = service.generateInsights(
        transactions: const [],
        currentMonthBudgets: const [],
        referenceDate: refDate,
      );

      expect(insights, hasLength(1));
      expect(insights.first.title, contains('Start Tracking'));
      expect(insights.first.isEstimate, isFalse);
    });

    test('identifies highest spending category and share accurately', () {
      final txs = [
        TransactionModel(
          id: 1,
          title: 'New jacket and shoes',
          amount: 8000,
          type: AppConstants.typeExpense,
          category: 'Shopping',
          date: DateTime(2026, 11, 5),
          createdAt: DateTime(2026, 11, 5),
        ),
        TransactionModel(
          id: 2,
          title: 'Monthly groceries',
          amount: 7000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 11, 10),
          createdAt: DateTime(2026, 11, 10),
        ),
        TransactionModel(
          id: 3,
          title: 'Electricity bill',
          amount: 5000,
          type: AppConstants.typeExpense,
          category: 'Bills & Utilities',
          date: DateTime(2026, 11, 12),
          createdAt: DateTime(2026, 11, 12),
        ),
      ];

      final insights = service.generateInsights(
        transactions: txs,
        currentMonthBudgets: const [],
        currencyCode: 'PKR',
        referenceDate: refDate,
      );

      final topCategoryInsight = insights.firstWhere(
        (i) => i.title.contains('Top Spending'),
      );
      expect(topCategoryInsight.title, 'Top Spending: Shopping');
      expect(topCategoryInsight.message, contains('PKR 8,000'));
      expect(topCategoryInsight.message, contains('40%'));
      expect(topCategoryInsight.isEstimate, isFalse);
    });

    test('compares month-over-month only when previous month data exists', () {
      final withoutHistory = [
        TransactionModel(
          id: 1,
          title: 'Lunch',
          amount: 2000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 11, 2),
          createdAt: DateTime(2026, 11, 2),
        ),
      ];

      final insightsNoPrev = service.generateInsights(
        transactions: withoutHistory,
        currentMonthBudgets: const [],
        referenceDate: refDate,
      );
      expect(
        insightsNoPrev.any((i) => i.title.contains('vs Last Month')),
        isFalse,
      );

      final withHistory = [
        ...withoutHistory,
        TransactionModel(
          id: 2,
          title: 'Previous month dinner',
          amount: 1000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 10, 15),
          createdAt: DateTime(2026, 10, 15),
        ),
      ];

      final insightsWithPrev = service.generateInsights(
        transactions: withHistory,
        currentMonthBudgets: const [],
        referenceDate: refDate,
      );
      expect(
        insightsWithPrev.any((i) => i.title.contains('Spending Up 100%')),
        isTrue,
      );
    });

    test('flags exceeded budgets and marks pace projections as estimates', () {
      final txs = [
        TransactionModel(
          id: 1,
          title: 'Salary',
          amount: 100000,
          type: AppConstants.typeIncome,
          category: 'Salary',
          date: DateTime(2026, 11, 1),
          createdAt: DateTime(2026, 11, 1),
        ),
        TransactionModel(
          id: 2,
          title: 'Grocery run 1',
          amount: 12000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 11, 4),
          createdAt: DateTime(2026, 11, 4),
        ),
        TransactionModel(
          id: 3,
          title: 'Grocery run 2',
          amount: 10000,
          type: AppConstants.typeExpense,
          category: 'Food & Groceries',
          date: DateTime(2026, 11, 15),
          createdAt: DateTime(2026, 11, 15),
        ),
      ];

      final budget = BudgetModel(
        id: 1,
        category: 'Food & Groceries',
        amount: 20000,
        month: '2026-11',
        createdAt: DateTime(2026, 11, 1),
      );
      final progress = BudgetProgress(budget: budget, spent: 22000);

      final insights = service.generateInsights(
        transactions: txs,
        currentMonthBudgets: [progress],
        currencyCode: 'PKR',
        referenceDate: refDate,
      );

      expect(
        insights.any(
          (i) =>
              i.severity == InsightSeverity.alert &&
              i.title.contains('Exceeded'),
        ),
        isTrue,
      );
      expect(
        insights.any(
          (i) => i.title.contains('Average Daily Spend') && i.isEstimate,
        ),
        isTrue,
      );
      expect(
        insights.any((i) => i.title.contains('Monthly Savings')),
        isTrue,
      );
    });
  });
}
