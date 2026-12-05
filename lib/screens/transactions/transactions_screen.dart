import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../models/transaction_model.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../repositories/transaction_repository.dart';
import '../../utils/app_constants.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_helpers.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/transaction_tile.dart';

/// Displays all recorded transactions with live search, type/category filters, and sorting.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txProvider = context.watch<TransactionProvider>();
    final currency = context.watch<ThemeProvider>().currencyCode;
    final items = txProvider.filteredTransactions;

    // Sync controller if filters were cleared externally.
    if (_searchController.text != txProvider.searchQuery) {
      _searchController.value = TextEditingValue(
        text: txProvider.searchQuery,
        selection: TextSelection.collapsed(
          offset: txProvider.searchQuery.length,
        ),
      );
    }

    final filteredIncome = items
        .where((t) => t.isIncome)
        .fold<double>(0.0, (s, t) => s + t.amount);
    final filteredExpense = items
        .where((t) => t.isExpense)
        .fold<double>(0.0, (s, t) => s + t.amount);

    final availableCategories = txProvider.typeFilter == null
        ? txProvider.categories
        : txProvider.categoriesForType(txProvider.typeFilter!);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          PopupMenuButton<TransactionSort>(
            tooltip: 'Sort transactions',
            icon: const Icon(Icons.sort_rounded),
            initialValue: txProvider.sortOrder,
            onSelected: txProvider.setSortOrder,
            itemBuilder: (context) => TransactionSort.values
                .map(
                  (sort) => PopupMenuItem(
                    value: sort,
                    child: Row(
                      children: [
                        Icon(
                          txProvider.sortOrder == sort
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 18,
                          color: txProvider.sortOrder == sort
                              ? theme.colorScheme.primary
                              : null,
                        ),
                        const SizedBox(width: 8),
                        Text(sort.label),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: txProvider.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'Search title, category, or note...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: txProvider.searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              txProvider.setSearchQuery('');
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: txProvider.typeFilter == null,
                        onSelected: (_) => txProvider.setTypeFilter(null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Expenses'),
                        selected:
                            txProvider.typeFilter == AppConstants.typeExpense,
                        onSelected: (_) => txProvider.setTypeFilter(
                          txProvider.typeFilter == AppConstants.typeExpense
                              ? null
                              : AppConstants.typeExpense,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Income'),
                        selected:
                            txProvider.typeFilter == AppConstants.typeIncome,
                        onSelected: (_) => txProvider.setTypeFilter(
                          txProvider.typeFilter == AppConstants.typeIncome
                              ? null
                              : AppConstants.typeIncome,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: Icon(
                          Icons.filter_list_rounded,
                          size: 16,
                          color: txProvider.categoryFilter != null
                              ? theme.colorScheme.primary
                              : null,
                        ),
                        label: Text(
                          txProvider.categoryFilter ?? 'Category',
                        ),
                        onPressed: () => _showCategoryFilterSheet(
                          context,
                          txProvider,
                          availableCategories.map((c) => c.name).toList(),
                        ),
                      ),
                      if (txProvider.hasActiveFilters) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: txProvider.clearFilters,
                          child: const Text('Reset'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Summary strip.
          if (txProvider.transactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: theme.cardTheme.color,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Text(
                      '${items.length} ${items.length == 1 ? 'entry' : 'entries'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '+${CurrencyFormatter.format(filteredIncome, currencyCode: currency)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.incomeGreen,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '-${CurrencyFormatter.format(filteredExpense, currencyCode: currency)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.expenseRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          Expanded(
            child: txProvider.transactions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'No Transactions Yet',
                        subtitle:
                            'Tap the Add Transaction button to log your daily income and expenses.',
                        actionLabel: 'Add Transaction',
                        onAction: () => Navigator.of(context)
                            .pushNamed(AppRoutes.addTransaction),
                      ),
                    ),
                  )
                : items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No Matching Transactions',
                            subtitle:
                                'Try adjusting your search keywords or active filters.',
                            actionLabel: 'Clear Filters',
                            onAction: txProvider.clearFilters,
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: txProvider.loadData,
                        child: _buildTransactionList(
                          context,
                          items,
                          txProvider,
                          currency,
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionList(
    BuildContext context,
    List<TransactionModel> items,
    TransactionProvider txProvider,
    String currency,
  ) {
    final isDateSorted = txProvider.sortOrder == TransactionSort.dateNewest ||
        txProvider.sortOrder == TransactionSort.dateOldest;

    if (!isDateSorted) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final tx = items[index];
          return TransactionTile(
            transaction: tx,
            currencyCode: currency,
            iconKey: txProvider.iconKeyForCategory(tx.category),
            onTap: () => Navigator.of(context).pushNamed(
              AppRoutes.transactionDetails,
              arguments: tx,
            ),
          );
        },
      );
    }

    // Group by calendar date when sorted chronologically.
    final grouped = <String, List<TransactionModel>>{};
    for (final tx in items) {
      final header = DateHelpers.formatRelativeDay(tx.date);
      grouped.putIfAbsent(header, () => []).add(tx);
    }
    final sections = grouped.entries.toList();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
      itemCount: sections.length,
      itemBuilder: (context, sectionIndex) {
        final section = sections[sectionIndex];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: sectionIndex == 0 ? 4 : 14,
                bottom: 8,
                left: 4,
              ),
              child: Text(
                section.key,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.lightTextSecondary,
                    ),
              ),
            ),
            ...section.value.map(
              (tx) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TransactionTile(
                  transaction: tx,
                  currencyCode: currency,
                  iconKey: txProvider.iconKeyForCategory(tx.category),
                  showDate: false,
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.transactionDetails,
                    arguments: tx,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showCategoryFilterSheet(
    BuildContext context,
    TransactionProvider txProvider,
    List<String> categoryNames,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Text(
                'Filter by Category',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.all_inclusive_rounded),
                title: const Text('All Categories'),
                trailing: txProvider.categoryFilter == null
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  txProvider.setCategoryFilter(null);
                  Navigator.pop(ctx);
                },
              ),
              ...categoryNames.map((name) {
                final selected = txProvider.categoryFilter == name;
                return ListTile(
                  leading: Icon(
                    AppConstants.iconForCategory(
                      name,
                      iconKey: txProvider.iconKeyForCategory(name),
                    ),
                    color: AppConstants.colorForCategory(name),
                  ),
                  title: Text(name),
                  trailing: selected ? const Icon(Icons.check_rounded) : null,
                  onTap: () {
                    txProvider.setCategoryFilter(name);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
