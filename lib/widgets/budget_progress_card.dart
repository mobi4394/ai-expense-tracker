import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/budget_model.dart';
import '../utils/app_constants.dart';
import '../utils/currency_formatter.dart';

/// Displays budget utilization progress, remaining/exceeded status, and optional actions.
class BudgetProgressCard extends StatelessWidget {
  const BudgetProgressCard({
    super.key,
    required this.progress,
    required this.currencyCode,
    this.onEdit,
    this.onDelete,
    this.compact = false,
  });

  final BudgetProgress progress;
  final String currencyCode;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool compact;

  Color _statusColor() {
    switch (progress.status) {
      case BudgetStatus.exceeded:
        return AppTheme.expenseRed;
      case BudgetStatus.warning90:
        return AppTheme.deepOrange;
      case BudgetStatus.warning75:
        return AppTheme.warningOrange;
      case BudgetStatus.healthy:
        return AppTheme.secondaryEmerald;
    }
  }

  String _statusLabel() {
    switch (progress.status) {
      case BudgetStatus.exceeded:
        return 'Exceeded';
      case BudgetStatus.warning90:
        return 'Critical (90%+)';
      case BudgetStatus.warning75:
        return 'Warning (75%+)';
      case BudgetStatus.healthy:
        return 'On Track';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = _statusColor();
    final budget = progress.budget;
    final categoryColor = budget.isOverall
        ? theme.colorScheme.primary
        : AppConstants.colorForCategory(budget.category!);

    final spentText = CurrencyFormatter.format(
      progress.spent,
      currencyCode: currencyCode,
    );
    final limitText = CurrencyFormatter.format(
      budget.amount,
      currencyCode: currencyCode,
    );

    final remainingLabel = progress.isExceeded
        ? 'Over by ${CurrencyFormatter.format(progress.exceededAmount, currencyCode: currencyCode)}'
        : '${CurrencyFormatter.format(progress.remaining, currencyCode: currencyCode)} left';

    return Container(
      padding: EdgeInsets.all(compact ? 14 : 16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: progress.isExceeded
              ? AppTheme.expenseRed.withValues(alpha: 0.45)
              : theme.colorScheme.outlineVariant,
          width: progress.isExceeded ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: categoryColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  budget.isOverall
                      ? Icons.account_balance_wallet_rounded
                      : AppConstants.iconForCategory(budget.category!),
                  color: categoryColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      budget.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$spentText of $limitText',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.brightness == Brightness.dark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${progress.percentage.toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  onSelected: (value) {
                    if (value == 'edit') onEdit?.call();
                    if (value == 'delete') onDelete?.call();
                  },
                  itemBuilder: (context) => [
                    if (onEdit != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Edit Budget'),
                          ],
                        ),
                      ),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppTheme.expenseRed,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Delete',
                              style: TextStyle(color: AppTheme.expenseRed),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress.clampedRatio),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return LinearProgressIndicator(
                  value: value,
                  minHeight: 9,
                  backgroundColor: statusColor.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                progress.isExceeded
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline_rounded,
                size: 15,
                color: statusColor,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _statusLabel(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  remainingLabel,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: progress.isExceeded ? AppTheme.expenseRed : null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
