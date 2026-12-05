import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../providers/budget_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/ai_insights_service.dart';
import '../../utils/app_constants.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_helpers.dart';
import '../../widgets/ai_insight_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/expense_chart.dart';
import '../../widgets/summary_card.dart';

/// Dedicated Analytics and Financial Reports screen backed strictly by SQLite data.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  static const AiInsightsService _insightsService = AiInsightsService();

  AnalyticsDateFilter _selectedFilter = AnalyticsDateFilter.thisMonth;
  DateTime? _customStart;
  DateTime? _customEnd;

  Future<void> _selectCustomRange() async {
    final now = DateTime.now();
    final initialRange = DateTimeRange(
      start: _customStart ?? DateTime(now.year, now.month, 1),
      end: _customEnd ?? now,
    );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015, 1, 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: initialRange,
    );
    if (picked != null) {
      setState(() {
        _customStart = picked.start;
        _customEnd = picked.end;
        _selectedFilter = AnalyticsDateFilter.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txProvider = context.watch<TransactionProvider>();
    final budgetProvider = context.watch<BudgetProvider>();
    final currency = context.watch<ThemeProvider>().currencyCode;

    final now = DateTime.now();
    final window = DateHelpers.windowForFilter(
      _selectedFilter,
      now: now,
      customStart: _customStart,
      customEnd: _customEnd,
    );

    final periodTransactions = txProvider.transactionsInWindow(window);
    final periodIncome = periodTransactions
        .where((t) => t.isIncome)
        .fold<double>(0.0, (s, t) => s + t.amount);
    final periodExpense = periodTransactions
        .where((t) => t.isExpense)
        .fold<double>(0.0, (s, t) => s + t.amount);
    final periodNet = periodIncome - periodExpense;

    final categoryTotals = txProvider.categoryExpenseTotals(window: window);
    final weekdayTotals = txProvider.weekdayExpenseTotals(window);
    final monthlyFlows = txProvider.monthlyCashFlows(
      monthCount: 6,
      referenceDate: now,
    );
    final hasMonthlyData =
        monthlyFlows.any((m) => m.expense > 0 || m.income > 0);

    final currentMonthBudgets = budgetProvider.currentMonthProgress(
      txProvider.transactions,
      referenceDate: now,
    );
    final insights = _insightsService.generateInsights(
      transactions: txProvider.transactions,
      currentMonthBudgets: currentMonthBudgets,
      currencyCode: currency,
      referenceDate: now,
    );

    final rangeCaption =
        '${DateHelpers.formatDate(window.start)} – ${DateHelpers.formatDate(window.end)}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics & Reports'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          // Date Filter Selector.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: AnalyticsDateFilter.values.map((filter) {
                final selected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.label),
                    selected: selected,
                    onSelected: (_) {
                      if (filter == AnalyticsDateFilter.custom) {
                        _selectCustomRange();
                      } else {
                        setState(() => _selectedFilter = filter);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.date_range_rounded,
                size: 15,
                color: theme.brightness == Brightness.dark
                    ? AppTheme.darkTextSecondary
                    : AppTheme.lightTextSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                rangeCaption,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.brightness == Brightness.dark
                      ? AppTheme.darkTextSecondary
                      : AppTheme.lightTextSecondary,
                ),
              ),
              if (_selectedFilter == AnalyticsDateFilter.custom) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _selectCustomRange,
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Change'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          if (txProvider.transactions.isEmpty) ...[
            EmptyState(
              icon: Icons.bar_chart_rounded,
              title: 'No Analytics Data Yet',
              subtitle:
                  'Add income and expense transactions to generate category pie charts, monthly spending trends, weekly patterns, and saving recommendations.',
              actionLabel: 'Add Transaction',
              onAction: () =>
                  Navigator.of(context).pushNamed(AppRoutes.addTransaction),
            ),
          ] else ...[
            // Period KPI cards.
            Row(
              children: [
                Expanded(
                  child: SummaryCard(
                    label: 'Period Income',
                    value: CurrencyFormatter.format(
                      periodIncome,
                      currencyCode: currency,
                    ),
                    icon: Icons.arrow_downward_rounded,
                    accentColor: AppTheme.incomeGreen,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SummaryCard(
                    label: 'Period Expenses',
                    value: CurrencyFormatter.format(
                      periodExpense,
                      currencyCode: currency,
                    ),
                    icon: Icons.arrow_upward_rounded,
                    accentColor: AppTheme.expenseRed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SummaryCard(
              label: 'Net Cash Flow (${_selectedFilter.label})',
              value: CurrencyFormatter.format(
                periodNet,
                currencyCode: currency,
                showSign: true,
              ),
              icon: Icons.account_balance_rounded,
              accentColor:
                  periodNet >= 0 ? AppTheme.secondaryEmerald : AppTheme.expenseRed,
              subtitle: periodIncome > 0
                  ? 'Savings rate: ${((periodNet / periodIncome) * 100).toStringAsFixed(1)}%'
                  : '${periodTransactions.length} transaction(s) in range',
            ),
            const SizedBox(height: 20),

            if (periodTransactions.isEmpty) ...[
              EmptyState(
                compact: true,
                icon: Icons.event_busy_rounded,
                title: 'No Transactions in Selected Period',
                subtitle:
                    'There are no records between $rangeCaption. Try another date filter or add a transaction.',
              ),
              const SizedBox(height: 20),
            ] else ...[
              // Income vs Expense Comparison.
              _ReportSectionTitle(
                title: 'Income vs Expense Comparison',
                subtitle: _selectedFilter.label,
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: IncomeVsExpenseComparisonBar(
                    income: periodIncome,
                    expense: periodExpense,
                    currencyCode: currency,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Category Distribution Pie Chart.
              _ReportSectionTitle(
                title: 'Category Distribution',
                subtitle: 'Expense breakdown for ${_selectedFilter.label}',
              ),
              const SizedBox(height: 10),
              if (categoryTotals.isEmpty)
                const EmptyState(
                  compact: true,
                  icon: Icons.pie_chart_outline_rounded,
                  title: 'No Expenses in This Period',
                  subtitle:
                      'Only income entries exist for this period, so there are no expense categories to chart.',
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: CategoryDistributionPieChart(
                      categoryTotals: categoryTotals,
                      currencyCode: currency,
                    ),
                  ),
                ),
              const SizedBox(height: 20),

              // Weekly Spending Analysis.
              if (periodExpense > 0) ...[
                _ReportSectionTitle(
                  title: 'Weekly Spending Analysis',
                  subtitle: 'Spending distribution by day of week',
                ),
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: WeeklySpendingBarChart(
                      weekdayTotals: weekdayTotals,
                      currencyCode: currency,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Category-Wise Expense Totals List.
              if (categoryTotals.isNotEmpty) ...[
                _ReportSectionTitle(
                  title: 'Category-Wise Expense Totals',
                  subtitle: 'Ranked highest to lowest',
                ),
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: categoryTotals.entries.map((entry) {
                        final share = periodExpense > 0
                            ? (entry.value / periodExpense)
                            : 0.0;
                        final color = AppConstants.colorForCategory(entry.key);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      AppConstants.iconForCategory(
                                        entry.key,
                                        iconKey: txProvider
                                            .iconKeyForCategory(entry.key),
                                      ),
                                      size: 18,
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      entry.key,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    CurrencyFormatter.format(
                                      entry.value,
                                      currencyCode: currency,
                                    ),
                                    style:
                                        theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 40,
                                    child: Text(
                                      '${(share * 100).toStringAsFixed(0)}%',
                                      textAlign: TextAlign.end,
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: color,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: share.clamp(0.0, 1.0),
                                  minHeight: 6,
                                  backgroundColor: color.withValues(alpha: 0.12),
                                  valueColor: AlwaysStoppedAnimation(color),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ],

            // 6-Month Spending & Cash Flow Trends (uses all local history).
            if (hasMonthlyData) ...[
              _ReportSectionTitle(
                title: 'Monthly Spending Trends (6 Months)',
                subtitle: 'Income vs expenses over time',
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: MonthlySpendingBarChart(
                    monthlyFlows: monthlyFlows,
                    currencyCode: currency,
                    showIncomeComparison: true,
                    height: 215,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Full AI Financial Insights list.
            _ReportSectionTitle(
              title: 'Smart Financial Insights',
              subtitle: 'Generated offline from your stored transactions',
            ),
            const SizedBox(height: 10),
            ...insights.map(
              (insight) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AiInsightCard(insight: insight),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportSectionTitle extends StatelessWidget {
  const _ReportSectionTitle({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.brightness == Brightness.dark
                ? AppTheme.darkTextSecondary
                : AppTheme.lightTextSecondary,
          ),
        ),
      ],
    );
  }
}
