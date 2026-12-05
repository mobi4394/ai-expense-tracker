import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../models/transaction_model.dart';
import '../../providers/budget_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/ai_insights_service.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_helpers.dart';
import '../../widgets/ai_assistant_dashboard_card.dart';
import '../../widgets/ai_insight_card.dart';
import '../../widgets/balance_card.dart';
import '../../widgets/budget_progress_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/expense_chart.dart';
import '../../widgets/summary_card.dart';
import '../../widgets/transaction_tile.dart';

/// Main financial dashboard displaying live balance, spending summaries,
/// budget utilization, charts, AI insights, and recent transactions.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.onNavigateToTab,
  });

  final ValueChanged<int> onNavigateToTab;

  static const AiInsightsService _insightsService = AiInsightsService();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txProvider = context.watch<TransactionProvider>();
    final budgetProvider = context.watch<BudgetProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final currency = themeProvider.currencyCode;

    final now = DateTime.now();
    final currentMonthKey = DateHelpers.toMonthKey(now);
    final monthLabel = DateHelpers.formatMonthLabel(currentMonthKey);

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

    final currentMonthWindow = DateHelpers.windowForFilter(
      AnalyticsDateFilter.thisMonth,
      now: now,
    );
    final monthCategories = txProvider.categoryExpenseTotals(
      window: currentMonthWindow,
    );
    final monthlyFlows = txProvider.monthlyCashFlows(
      monthCount: 6,
      referenceDate: now,
    );
    final hasAnyMonthlySpend = monthlyFlows.any((m) => m.expense > 0);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AI Expense Tracker'),
            Text(
              'Smart Personal Finance',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                color: theme.brightness == Brightness.dark
                    ? AppTheme.darkTextSecondary
                    : AppTheme.lightTextSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Open AI Assistant',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.aiAssistant),
          ),
          IconButton(
            tooltip: themeProvider.isDarkMode
                ? 'Switch to Light Mode'
                : 'Switch to Dark Mode',
            icon: Icon(
              themeProvider.isDarkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            onPressed: themeProvider.toggleTheme,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: txProvider.isLoading && txProvider.transactions.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await Future.wait([
                  txProvider.loadData(),
                  budgetProvider.loadBudgets(),
                ]);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  BalanceCard(
                    totalBalance: txProvider.totalBalance,
                    totalIncome: txProvider.totalIncome,
                    totalExpenses: txProvider.totalExpenses,
                    currencyCode: currency,
                    monthLabel: monthLabel,
                  ),
                  const SizedBox(height: 16),

                  // Current month quick summary cards.
                  Row(
                    children: [
                      Expanded(
                        child: SummaryCard(
                          label: 'This Month Spent',
                          value: CurrencyFormatter.format(
                            txProvider.currentMonthExpenses,
                            currencyCode: currency,
                          ),
                          icon: Icons.shopping_cart_checkout_rounded,
                          accentColor: AppTheme.expenseRed,
                          subtitle: DateHelpers.formatShortMonth(now),
                          onTap: () => onNavigateToTab(3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SummaryCard(
                          label: 'Monthly Net',
                          value: CurrencyFormatter.format(
                            txProvider.currentMonthSavings,
                            currencyCode: currency,
                            showSign: true,
                          ),
                          icon: Icons.savings_rounded,
                          accentColor: txProvider.currentMonthSavings >= 0
                              ? AppTheme.secondaryEmerald
                              : AppTheme.warningOrange,
                          subtitle: txProvider.currentMonthIncome > 0
                              ? 'Income: ${CurrencyFormatter.formatCompact(txProvider.currentMonthIncome, currencyCode: currency, includeSymbol: true)}'
                              : 'No income logged',
                          onTap: () => onNavigateToTab(3),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Prominent AI Financial Assistant entry card.
                  AiAssistantDashboardCard(
                    onOpenAssistant: () => Navigator.of(context)
                        .pushNamed(AppRoutes.aiAssistant),
                    onQuickQuestion: (question) => Navigator.of(context)
                        .pushNamed(AppRoutes.aiAssistant, arguments: question),
                  ),
                  const SizedBox(height: 20),

                  if (txProvider.transactions.isEmpty) ...[
                    EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'Welcome to AI Expense Tracker',
                      subtitle:
                          'Record your first income or expense to track your live balance, unlock offline AI spending insights, and visualize your financial habits.',
                      actionLabel: 'Add First Transaction',
                      onAction: () => Navigator.of(context)
                          .pushNamed(AppRoutes.addTransaction),
                    ),
                    const SizedBox(height: 22),
                  ] else ...[
                    // AI Insights section.
                    _SectionHeader(
                      title: 'AI Financial Insights',
                      subtitle: 'Offline analysis from your local records',
                      actionLabel: 'Analytics',
                      onAction: () => onNavigateToTab(3),
                    ),
                    const SizedBox(height: 10),
                    ...insights.take(2).map(
                          (insight) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AiInsightCard(insight: insight),
                          ),
                        ),
                    const SizedBox(height: 14),

                    // Budget progress overview.
                    _SectionHeader(
                      title: 'Budget Progress',
                      subtitle: monthLabel,
                      actionLabel:
                          currentMonthBudgets.isEmpty ? 'Create' : 'Manage',
                      onAction: () => onNavigateToTab(2),
                    ),
                    const SizedBox(height: 10),
                    if (currentMonthBudgets.isEmpty)
                      EmptyState(
                        compact: true,
                        icon: Icons.pie_chart_outline_rounded,
                        title: 'No Budgets Set for $monthLabel',
                        subtitle:
                            'Create category or monthly spending limits to receive 75%, 90%, and 100% warning alerts.',
                        actionLabel: 'Set Monthly Budget',
                        onAction: () => Navigator.of(context)
                            .pushNamed(AppRoutes.addBudget),
                      )
                    else
                      ...currentMonthBudgets.take(3).map(
                            (progress) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: BudgetProgressCard(
                                progress: progress,
                                currencyCode: currency,
                                compact: true,
                              ),
                            ),
                          ),
                    const SizedBox(height: 16),

                    // Monthly spending chart.
                    if (hasAnyMonthlySpend) ...[
                      _SectionHeader(
                        title: 'Monthly Spending Trend',
                        subtitle: 'Last 6 months expenses',
                        actionLabel: 'Full Report',
                        onAction: () => onNavigateToTab(3),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: MonthlySpendingBarChart(
                            monthlyFlows: monthlyFlows,
                            currencyCode: currency,
                            height: 185,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    // Current month spending breakdown.
                    if (monthCategories.isNotEmpty) ...[
                      _SectionHeader(
                        title: 'Spending Breakdown',
                        subtitle: '$monthLabel by category',
                        actionLabel: 'Details',
                        onAction: () => onNavigateToTab(3),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: CategoryDistributionPieChart(
                            categoryTotals: monthCategories,
                            currencyCode: currency,
                            compact: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    // Recent transactions.
                    _SectionHeader(
                      title: 'Recent Transactions',
                      actionLabel: 'See All',
                      onAction: () => onNavigateToTab(1),
                    ),
                    const SizedBox(height: 10),
                    ...txProvider.recentTransactions.map(
                      (TransactionModel tx) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TransactionTile(
                          transaction: tx,
                          currencyCode: currency,
                          iconKey: txProvider.iconKeyForCategory(tx.category),
                          onTap: () => Navigator.of(context).pushNamed(
                            AppRoutes.transactionDetails,
                            arguments: tx,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.brightness == Brightness.dark
                        ? AppTheme.darkTextSecondary
                        : AppTheme.lightTextSecondary,
                  ),
                ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              actionLabel!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }
}
