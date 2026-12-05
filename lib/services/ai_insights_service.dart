import '../models/budget_model.dart';
import '../models/transaction_model.dart';
import '../utils/app_constants.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helpers.dart';

enum InsightSeverity {
  positive,
  info,
  warning,
  alert,
}

/// Structured offline financial insight generated strictly from local records.
class FinancialInsight {
  const FinancialInsight({
    required this.title,
    required this.message,
    required this.recommendation,
    required this.severity,
    this.isEstimate = false,
  });

  final String title;
  final String message;
  final String recommendation;
  final InsightSeverity severity;

  /// Explicitly marks whether this insight includes a pace projection/estimate
  /// rather than strictly historical actual totals.
  final bool isEstimate;
}

/// Offline rule-based financial analysis service.
///
/// Operates exclusively on stored SQLite transactions and budget progress.
/// Never invents historical figures or fabricates forecasts when data is sparse.
class AiInsightsService {
  const AiInsightsService();

  List<FinancialInsight> generateInsights({
    required List<TransactionModel> transactions,
    required List<BudgetProgress> currentMonthBudgets,
    String currencyCode = AppConstants.defaultCurrencyCode,
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final currentMonthKey = DateHelpers.toMonthKey(now);
    final prevMonthKey = DateHelpers.shiftMonthKey(currentMonthKey, -1);

    final currentMonthTx = transactions
        .where((t) => DateHelpers.toMonthKey(t.date) == currentMonthKey)
        .toList();
    final prevMonthTx = transactions
        .where((t) => DateHelpers.toMonthKey(t.date) == prevMonthKey)
        .toList();

    final currentExpenses =
        currentMonthTx.where((t) => t.isExpense).toList();
    final currentIncomes =
        currentMonthTx.where((t) => t.isIncome).toList();
    final prevExpenses = prevMonthTx.where((t) => t.isExpense).toList();

    final insights = <FinancialInsight>[];

    if (transactions.isEmpty) {
      return [
        const FinancialInsight(
          title: 'Start Tracking to Unlock Insights',
          message:
              'No transactions have been recorded yet. All financial analysis is computed locally from your real records.',
          recommendation:
              'Add your daily expenses and monthly income to see spending trends, top categories, and saving suggestions.',
          severity: InsightSeverity.info,
        ),
      ];
    }

    if (currentMonthTx.isEmpty) {
      return [
        FinancialInsight(
          title: 'No Activity in ${DateHelpers.formatMonthLabel(currentMonthKey)}',
          message:
              'You have ${transactions.length} historical transaction(s), but none logged for the current month yet.',
          recommendation:
              'Record this month\'s income and expenses to generate current-month spending insights.',
          severity: InsightSeverity.info,
        ),
      ];
    }

    final totalMonthExpense =
        currentExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalMonthIncome =
        currentIncomes.fold<double>(0.0, (sum, t) => sum + t.amount);
    final prevMonthExpense =
        prevExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);

    // 1. Budget overspending & high utilization insights (highest priority).
    for (final progress in currentMonthBudgets) {
      if (progress.isExceeded) {
        final over = CurrencyFormatter.format(
          progress.exceededAmount,
          currencyCode: currencyCode,
        );
        final spent = CurrencyFormatter.format(
          progress.spent,
          currencyCode: currencyCode,
        );
        final limit = CurrencyFormatter.format(
          progress.budget.amount,
          currencyCode: currencyCode,
        );
        insights.add(
          FinancialInsight(
            title: '${progress.budget.displayName} Exceeded',
            message:
                'You spent $spent against a limit of $limit (${progress.percentage.toStringAsFixed(0)}%, over by $over).',
            recommendation:
                'Pause non-essential ${progress.budget.isOverall ? 'spending' : progress.budget.displayName.toLowerCase()} purchases for the rest of the month or rebalance other categories.',
            severity: InsightSeverity.alert,
          ),
        );
      } else if (progress.percentage >= 75) {
        final remaining = CurrencyFormatter.format(
          progress.remaining,
          currencyCode: currencyCode,
        );
        insights.add(
          FinancialInsight(
            title: '${progress.budget.displayName} at ${progress.percentage.toStringAsFixed(0)}%',
            message:
                'Only $remaining remains in your ${progress.budget.displayName} budget for ${DateHelpers.formatMonthLabel(currentMonthKey)}.',
            recommendation:
                'Keep daily spending within budget to avoid exceeding this monthly limit.',
            severity: InsightSeverity.warning,
          ),
        );
      }
    }

    // 2. Highest spending category & category concentration.
    if (totalMonthExpense > 0) {
      final byCategory = <String, double>{};
      for (final tx in currentExpenses) {
        byCategory[tx.category] = (byCategory[tx.category] ?? 0.0) + tx.amount;
      }
      final sortedCategories = byCategory.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      final top = sortedCategories.first;
      final topShare = (top.value / totalMonthExpense) * 100;
      final topAmount =
          CurrencyFormatter.format(top.value, currencyCode: currencyCode);

      insights.add(
        FinancialInsight(
          title: 'Top Spending: ${top.key}',
          message:
              'You spent $topAmount on ${top.key} this month. This represents ${topShare.toStringAsFixed(0)}% of your total expenses.',
          recommendation: topShare >= 35
              ? 'Consider setting or tightening a monthly budget for ${top.key} to reduce its share next month.'
              : 'Your top category is well distributed; keep monitoring ${top.key} to stay on track.',
          severity:
              topShare >= 40 ? InsightSeverity.warning : InsightSeverity.info,
        ),
      );

      if (sortedCategories.length >= 3) {
        final topTwoTotal = sortedCategories[0].value + sortedCategories[1].value;
        final topTwoShare = (topTwoTotal / totalMonthExpense) * 100;
        if (topTwoShare >= 65) {
          insights.add(
            FinancialInsight(
              title: 'Concentrated Spending',
              message:
                  '${sortedCategories[0].key} and ${sortedCategories[1].key} together account for ${topTwoShare.toStringAsFixed(0)}% of this month\'s expenses.',
              recommendation:
                  'Focusing small cutbacks on these two categories will deliver the fastest increase in monthly savings.',
              severity: InsightSeverity.info,
            ),
          );
        }
      }
    }

    // 3. Month-over-month spending comparison (strictly requires real previous-month data).
    if (prevMonthExpense > 0 && totalMonthExpense > 0) {
      final diff = totalMonthExpense - prevMonthExpense;
      final changePct = (diff / prevMonthExpense) * 100;
      final formattedDiff =
          CurrencyFormatter.format(diff.abs(), currencyCode: currencyCode);

      if (changePct >= 10) {
        insights.add(
          FinancialInsight(
            title: 'Spending Up ${changePct.toStringAsFixed(0)}% vs Last Month',
            message:
                'You have spent $formattedDiff more than ${DateHelpers.formatMonthLabel(prevMonthKey)} so far.',
            recommendation:
                'Review recent discretionary expenses and compare categories in the Analytics tab.',
            severity: InsightSeverity.warning,
          ),
        );
      } else if (changePct <= -10) {
        insights.add(
          FinancialInsight(
            title: 'Spending Down ${changePct.abs().toStringAsFixed(0)}% vs Last Month',
            message:
                'You have spent $formattedDiff less compared to ${DateHelpers.formatMonthLabel(prevMonthKey)}.',
            recommendation:
                'Great discipline! Consider transferring the difference into savings.',
            severity: InsightSeverity.positive,
          ),
        );
      } else {
        insights.add(
          FinancialInsight(
            title: 'Steady Monthly Spending',
            message:
                'Your spending is within ${changePct.abs().toStringAsFixed(0)}% of ${DateHelpers.formatMonthLabel(prevMonthKey)}.',
            recommendation:
                'Consistent spending makes monthly budgeting predictable and easier to optimize.',
            severity: InsightSeverity.info,
          ),
        );
      }
    }

    // 4. Monthly savings analysis (only when income exists for this month).
    if (totalMonthIncome > 0) {
      final netSavings = totalMonthIncome - totalMonthExpense;
      final savingsRate = (netSavings / totalMonthIncome) * 100;
      final formattedSavings = CurrencyFormatter.format(
        netSavings.abs(),
        currencyCode: currencyCode,
      );

      if (netSavings > 0) {
        insights.add(
          FinancialInsight(
            title: 'Monthly Savings: $formattedSavings',
            message:
                'You have saved ${savingsRate.toStringAsFixed(0)}% of your recorded income this month.',
            recommendation: savingsRate >= 20
                ? 'You are meeting or exceeding the 20% savings benchmark — keep it up!'
                : 'Aim to gradually raise your monthly savings rate toward 20% by trimming discretionary expenses.',
            severity: savingsRate >= 20
                ? InsightSeverity.positive
                : InsightSeverity.info,
          ),
        );
      } else if (netSavings < 0) {
        insights.add(
          FinancialInsight(
            title: 'Expenses Exceed Income',
            message:
                'Your expenses exceed recorded income by $formattedSavings this month.',
            recommendation:
                'Review non-essential spending immediately or check if all income entries for this month have been recorded.',
            severity: InsightSeverity.alert,
          ),
        );
      }
    }

    // 5. Average daily spending + clearly labeled month-end pace estimate.
    if (totalMonthExpense > 0) {
      final elapsedDays = now.day.clamp(1, 31);
      final dailyAverage = totalMonthExpense / elapsedDays;
      final formattedDaily = CurrencyFormatter.format(
        dailyAverage,
        currencyCode: currencyCode,
      );

      final distinctExpenseDays = currentExpenses
          .map((t) => '${t.date.year}-${t.date.month}-${t.date.day}')
          .toSet()
          .length;

      if (elapsedDays >= 3 && distinctExpenseDays >= 2) {
        final daysInMonth = DateHelpers.daysInMonth(now.year, now.month);
        final projectedTotal = dailyAverage * daysInMonth;
        final formattedProjected = CurrencyFormatter.format(
          projectedTotal,
          currencyCode: currencyCode,
        );

        insights.add(
          FinancialInsight(
            title: 'Average Daily Spend: $formattedDaily',
            message:
                'Actual daily average across $elapsedDays day(s) is $formattedDaily. Estimated month-end pace: $formattedProjected (estimate based on current pace).',
            recommendation:
                'Lowering your daily spend by just 10% could save roughly ${CurrencyFormatter.format(projectedTotal * 0.10, currencyCode: currencyCode)} over a full month (estimate).',
            severity: InsightSeverity.info,
            isEstimate: true,
          ),
        );
      } else {
        insights.add(
          FinancialInsight(
            title: 'Average Daily Spend: $formattedDaily',
            message:
                'Your actual average daily expense over $elapsedDays day(s) this month is $formattedDaily. More days of data are needed before estimating a monthly pace.',
            recommendation:
                'Keep logging expenses daily for more accurate pace insights.',
            severity: InsightSeverity.info,
          ),
        );
      }
    }

    return insights;
  }
}
