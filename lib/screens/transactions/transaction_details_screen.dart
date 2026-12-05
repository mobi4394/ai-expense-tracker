import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../models/transaction_model.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../utils/app_constants.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_helpers.dart';

/// Displays complete metadata for a single transaction with edit and confirmed delete actions.
class TransactionDetailsScreen extends StatelessWidget {
  const TransactionDetailsScreen({
    super.key,
    required this.transaction,
  });

  final TransactionModel transaction;

  Future<void> _confirmDelete(
    BuildContext context,
    TransactionModel current,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: Text(
          'Are you sure you want to permanently delete "${current.title}"? This action cannot be undone.',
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

    if (confirmed == true && current.id != null && context.mounted) {
      await context.read<TransactionProvider>().deleteTransaction(current.id!);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transaction deleted.')),
        );
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txProvider = context.watch<TransactionProvider>();
    final currency = context.watch<ThemeProvider>().currencyCode;

    // Fetch latest version from provider in case it was just edited.
    final current = txProvider.transactions.firstWhere(
      (t) => t.id == transaction.id,
      orElse: () => transaction,
    );

    final accentColor = current.isIncome
        ? AppTheme.incomeGreen
        : AppConstants.colorForCategory(current.category);
    final amountColor =
        current.isIncome ? AppTheme.incomeGreen : AppTheme.expenseRed;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction Details'),
        actions: [
          IconButton(
            tooltip: 'Edit transaction',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).pushNamed(
              AppRoutes.addTransaction,
              arguments: current,
            ),
          ),
          IconButton(
            tooltip: 'Delete transaction',
            icon: const Icon(Icons.delete_outline_rounded),
            color: AppTheme.expenseRed,
            onPressed: () => _confirmDelete(context, current),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      AppConstants.iconForCategory(
                        current.category,
                        iconKey: txProvider.iconKeyForCategory(current.category),
                      ),
                      size: 32,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    current.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    CurrencyFormatter.formatTransaction(
                      current.amount,
                      isIncome: current.isIncome,
                      currencyCode: currency,
                    ),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: amountColor,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: amountColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      current.isIncome ? 'Income' : 'Expense',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: amountColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.category_outlined,
                    label: 'Category',
                    value: current.category,
                  ),
                  const Divider(height: 24),
                  _DetailRow(
                    icon: Icons.calendar_today_outlined,
                    label: 'Transaction Date',
                    value: DateHelpers.formatDate(current.date),
                  ),
                  const Divider(height: 24),
                  _DetailRow(
                    icon: Icons.schedule_rounded,
                    label: 'Recorded At',
                    value: DateHelpers.formatDateTime(current.createdAt),
                  ),
                  const Divider(height: 24),
                  _DetailRow(
                    icon: Icons.notes_rounded,
                    label: 'Description / Note',
                    value: (current.note != null && current.note!.isNotEmpty)
                        ? current.note!
                        : 'No description provided',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _confirmDelete(context, current),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.expenseRed,
                    side: BorderSide(
                      color: AppTheme.expenseRed.withValues(alpha: 0.4),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pushNamed(
                    AppRoutes.addTransaction,
                    arguments: current,
                  ),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: theme.brightness == Brightness.dark
              ? AppTheme.darkTextSecondary
              : AppTheme.lightTextSecondary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.brightness == Brightness.dark
                      ? AppTheme.darkTextSecondary
                      : AppTheme.lightTextSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
