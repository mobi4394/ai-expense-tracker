import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../models/budget_model.dart';
import '../../providers/budget_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_helpers.dart';
import '../../widgets/budget_progress_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/summary_card.dart';

/// Monthly budget management screen showing overall and category spending limits.
class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    BudgetModel budget,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Budget?'),
        content: Text(
          'Remove the ${budget.displayName} for ${DateHelpers.formatMonthLabel(budget.month)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.expenseRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await context.read<BudgetProvider>().deleteBudget(budget);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Budget deleted.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final budgetProvider = context.watch<BudgetProvider>();
    final txProvider = context.watch<TransactionProvider>();
    final currency = context.watch<ThemeProvider>().currencyCode;

    final selectedMonth = budgetProvider.selectedMonth;
    final monthLabel = DateHelpers.formatMonthLabel(selectedMonth);
    final progressList = budgetProvider.progressForMonth(
      selectedMonth,
      txProvider.transactions,
    );

    final overallBudgets =
        progressList.where((p) => p.budget.isOverall).toList();
    final categoryBudgets =
        progressList.where((p) => !p.budget.isOverall).toList();

    final monthSpentTotal = txProvider.expensesForMonth(selectedMonth);
    final exceededCount = progressList.where((p) => p.isExceeded).length;
    final totalCategoryAllocated = categoryBudgets.fold<double>(
      0.0,
      (sum, p) => sum + p.budget.amount,
    );
    final headlineBudgetTotal = overallBudgets.isNotEmpty
        ? overallBudgets.first.budget.amount
        : totalCategoryAllocated;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monthly Budgets'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).pushNamed(
              AppRoutes.addBudget,
              arguments: AddBudgetArgs(initialMonth: selectedMonth),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New Budget'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            budgetProvider.loadBudgets(),
            txProvider.loadData(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            // Month navigation header.
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: budgetProvider.previousMonth,
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            monthLabel,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${progressList.length} active ${progressList.length == 1 ? 'budget' : 'budgets'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.brightness == Brightness.dark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: budgetProvider.nextMonth,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Summary KPI row.
            Row(
              children: [
                Expanded(
                  child: SummaryCard(
                    label: overallBudgets.isNotEmpty
                        ? 'Monthly Limit'
                        : 'Category Limits',
                    value: CurrencyFormatter.format(
                      headlineBudgetTotal,
                      currencyCode: currency,
                    ),
                    icon: Icons.flag_rounded,
                    accentColor: theme.colorScheme.primary,
                    subtitle: exceededCount > 0
                        ? '$exceededCount exceeded'
                        : 'Alerts at 75/90/100%',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SummaryCard(
                    label: 'Actual Spent',
                    value: CurrencyFormatter.format(
                      monthSpentTotal,
                      currencyCode: currency,
                    ),
                    icon: Icons.trending_up_rounded,
                    accentColor: exceededCount > 0
                        ? AppTheme.expenseRed
                        : AppTheme.secondaryEmerald,
                    subtitle: headlineBudgetTotal > 0
                        ? '${((monthSpentTotal / headlineBudgetTotal) * 100).toStringAsFixed(0)}% of limit'
                        : monthLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            if (progressList.isEmpty)
              EmptyState(
                icon: Icons.savings_outlined,
                title: 'No Budgets for $monthLabel',
                subtitle:
                    'Set an overall monthly spending cap or category-specific limits to track remaining funds and get automatic warnings at 75%, 90%, and 100%.',
                actionLabel: 'Create Budget',
                onAction: () => Navigator.of(context).pushNamed(
                  AppRoutes.addBudget,
                  arguments: AddBudgetArgs(initialMonth: selectedMonth),
                ),
              )
            else ...[
              if (overallBudgets.isNotEmpty) ...[
                Text(
                  'Overall Monthly Limit',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                ...overallBudgets.map(
                  (progress) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: BudgetProgressCard(
                      progress: progress,
                      currencyCode: currency,
                      onEdit: () => Navigator.of(context).pushNamed(
                        AppRoutes.addBudget,
                        arguments: AddBudgetArgs(
                          existingBudget: progress.budget,
                          initialMonth: selectedMonth,
                        ),
                      ),
                      onDelete: () => _confirmDelete(context, progress.budget),
                    ),
                  ),
                ),
              ],
              if (categoryBudgets.isNotEmpty) ...[
                Text(
                  'Category Budgets',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                ...categoryBudgets.map(
                  (progress) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: BudgetProgressCard(
                      progress: progress,
                      currencyCode: currency,
                      onEdit: () => Navigator.of(context).pushNamed(
                        AppRoutes.addBudget,
                        arguments: AddBudgetArgs(
                          existingBudget: progress.budget,
                          initialMonth: selectedMonth,
                        ),
                      ),
                      onDelete: () => _confirmDelete(context, progress.budget),
                    ),
                  ),
                ),
              ],
              if (overallBudgets.isEmpty) ...[
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed(
                    AppRoutes.addBudget,
                    arguments: AddBudgetArgs(
                      initialMonth: selectedMonth,
                      preferOverall: true,
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: const Text('Add Overall Monthly Limit'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
