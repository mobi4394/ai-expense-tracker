import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../providers/budget_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/notification_service.dart';
import '../../utils/app_constants.dart';

/// Application preferences, currency/theme settings, notifications, data reset, and about info.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _showCurrencyPicker(
    BuildContext context,
    ThemeProvider themeProvider,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Text(
                'Select Display Currency',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              ...AppConstants.supportedCurrencies.map((currency) {
                final selected = themeProvider.currencyCode == currency.code;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.12),
                    child: Text(
                      currency.symbol,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                    ),
                  ),
                  title: Text('${currency.code} — ${currency.name}'),
                  trailing: selected
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: AppTheme.secondaryEmerald,
                        )
                      : null,
                  onTap: () async {
                    await themeProvider.setCurrency(currency.code);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmClearAllData(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: AppTheme.expenseRed,
          size: 32,
        ),
        title: const Text('Clear All Application Data?'),
        content: const Text(
          'This will permanently delete all recorded transactions, monthly budgets, custom categories, and alert history from this device. Default categories will be restored.\n\nThis action cannot be undone.',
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
            child: const Text('Clear Everything'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final txProvider = context.read<TransactionProvider>();
      final budgetProvider = context.read<BudgetProvider>();
      final chatProvider = context.read<ChatProvider>();

      await txProvider.clearAllData();
      await budgetProvider.clearAllAlertHistoryAndReload();
      await chatProvider.loadHistory();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'All local transactions, budgets, and chat history have been cleared.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeProvider = context.watch<ThemeProvider>();
    final txCount = context.watch<TransactionProvider>().transactions.length;
    final budgetCount = context.watch<BudgetProvider>().allBudgets.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _SettingsSectionLabel(title: 'Preferences'),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.currency_exchange_rounded),
                  title: const Text('Currency'),
                  subtitle: Text(
                    '${themeProvider.currencyInfo.code} (${themeProvider.currencyInfo.name})',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showCurrencyPicker(context, themeProvider),
                ),
                const Divider(indent: 56),
                SwitchListTile(
                  secondary: Icon(
                    themeProvider.isDarkMode
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                  ),
                  title: const Text('Dark Mode'),
                  subtitle: Text(
                    themeProvider.isDarkMode
                        ? 'Dark navy theme active'
                        : 'Light clean theme active',
                  ),
                  value: themeProvider.isDarkMode,
                  onChanged: themeProvider.setDarkMode,
                ),
                const Divider(indent: 56),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Budget Alert Notifications'),
                  subtitle: const Text(
                    'Notify at 75%, 90%, and 100% of monthly limits',
                  ),
                  value: themeProvider.notificationsEnabled,
                  onChanged: (enabled) async {
                    await themeProvider.setNotificationsEnabled(enabled);
                    if (enabled) {
                      final service = NotificationService();
                      await service.initialize();
                      await service.requestPermission();
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          _SettingsSectionLabel(title: 'Local Storage & Privacy'),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.lock_outline_rounded,
                    color: AppTheme.secondaryEmerald,
                  ),
                  title: const Text('Offline-First Device Storage'),
                  subtitle: Text(
                    'SQLite (${AppConstants.databaseName}) • $txCount transaction(s), $budgetCount budget(s). No cloud server or internet required.',
                  ),
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(
                    Icons.delete_forever_outlined,
                    color: AppTheme.expenseRed,
                  ),
                  title: const Text(
                    'Clear All Application Data',
                    style: TextStyle(
                      color: AppTheme.expenseRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Permanently erase transactions and budgets',
                  ),
                  onTap: () => _confirmClearAllData(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          _SettingsSectionLabel(title: 'About Application'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          AppConstants.appLogoAsset,
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppConstants.appName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              AppConstants.appTagline,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppTheme.secondaryEmerald,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              AppConstants.appSubtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.brightness == Brightness.dark
                                    ? AppTheme.darkTextSecondary
                                    : AppTheme.lightTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 12),
                  const _AboutRow(label: 'Version', value: AppConstants.appVersion),
                  const SizedBox(height: 8),
                  const _AboutRow(label: 'Storage Engine', value: 'SQLite (Local)'),
                  const SizedBox(height: 8),
                  const _AboutRow(
                    label: 'AI Assistant',
                    value: 'Offline Rule-Based & SQLite Tools',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'AI Expense Tracker uses an offline rule-based categorization, financial insights, and SQLite-backed assistant engine designed for speed and complete privacy. No financial data is sent to external servers.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.45,
                      color: theme.brightness == Brightness.dark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppTheme.darkTextSecondary
                  : AppTheme.lightTextSecondary,
            ),
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.brightness == Brightness.dark
                  ? AppTheme.darkTextSecondary
                  : AppTheme.lightTextSecondary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
