import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../models/budget_model.dart';
import '../../providers/budget_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../utils/app_constants.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_helpers.dart';

/// Form screen for creating or editing a monthly overall or category budget.
class AddBudgetScreen extends StatefulWidget {
  const AddBudgetScreen({
    super.key,
    this.args,
  });

  final AddBudgetArgs? args;

  bool get isEditing => args?.existingBudget != null;

  @override
  State<AddBudgetScreen> createState() => _AddBudgetScreenState();
}

class _AddBudgetScreenState extends State<AddBudgetScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();

  late bool _isOverall;
  late String _selectedMonth;
  String? _selectedCategory;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.args?.existingBudget;
    if (existing != null) {
      _isOverall = existing.isOverall;
      _selectedMonth = existing.month;
      _selectedCategory = existing.category;
      _amountController.text = existing.amount == existing.amount.truncateToDouble()
          ? existing.amount.toStringAsFixed(0)
          : existing.amount.toStringAsFixed(2);
    } else {
      _isOverall = widget.args?.preferOverall ?? false;
      _selectedMonth =
          widget.args?.initialMonth ?? DateHelpers.toMonthKey(DateTime.now());
      _selectedCategory = AppConstants.defaultExpenseCategories.first.name;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _saveBudget() async {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Budget amount must be greater than 0.')),
      );
      return;
    }

    if (!_isOverall && (_selectedCategory == null || _selectedCategory!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an expense category.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final budgetProvider = context.read<BudgetProvider>();
      final txProvider = context.read<TransactionProvider>();
      final themeProvider = context.read<ThemeProvider>();

      final model = BudgetModel(
        id: widget.args?.existingBudget?.id,
        category: _isOverall ? null : _selectedCategory,
        amount: amount,
        month: _selectedMonth,
        createdAt: widget.args?.existingBudget?.createdAt ?? DateTime.now(),
      );

      if (widget.isEditing) {
        await budgetProvider.updateBudget(
          model,
          transactions: txProvider.transactions,
          notificationsEnabled: themeProvider.notificationsEnabled,
          currencyCode: themeProvider.currencyCode,
        );
      } else {
        await budgetProvider.addBudget(
          model,
          transactions: txProvider.transactions,
          notificationsEnabled: themeProvider.notificationsEnabled,
          currencyCode: themeProvider.currencyCode,
        );
      }

      budgetProvider.setSelectedMonth(_selectedMonth);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Budget updated.'
                  : 'Monthly budget created.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } on StateError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save budget: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txProvider = context.watch<TransactionProvider>();
    final currency = context.watch<ThemeProvider>().currencyCode;
    final expenseCategories = txProvider.expenseCategories;

    if (!_isOverall &&
        expenseCategories.isNotEmpty &&
        !expenseCategories.any((c) => c.name == _selectedCategory)) {
      _selectedCategory = expenseCategories.first.name;
    }

    final currentSpentInScope = txProvider.expensesForMonth(
      _selectedMonth,
      category: _isOverall ? null : _selectedCategory,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Budget' : 'Create Monthly Budget'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // Scope toggle: Category vs Overall.
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  label: Text('Category Limit'),
                  icon: Icon(Icons.category_outlined),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text('Overall Monthly'),
                  icon: Icon(Icons.account_balance_wallet_outlined),
                ),
              ],
              selected: {_isOverall},
              onSelectionChanged: (selection) {
                setState(() => _isOverall = selection.first);
              },
            ),
            const SizedBox(height: 18),

            // Month selector.
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() {
                        _selectedMonth =
                            DateHelpers.shiftMonthKey(_selectedMonth, -1);
                      }),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'Budget Month',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.brightness == Brightness.dark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateHelpers.formatMonthLabel(_selectedMonth),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() {
                        _selectedMonth =
                            DateHelpers.shiftMonthKey(_selectedMonth, 1);
                      }),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Expense category selector (when category-specific).
            if (!_isOverall) ...[
              Text(
                'Expense Category',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: expenseCategories.map((cat) {
                  final selected = _selectedCategory == cat.name;
                  final color = AppConstants.colorForCategory(cat.name);
                  return ChoiceChip(
                    avatar: Icon(
                      AppConstants.iconForCategory(cat.name, iconKey: cat.icon),
                      size: 16,
                      color: selected ? Colors.white : color,
                    ),
                    label: Text(cat.name),
                    selected: selected,
                    selectedColor: color,
                    onSelected: (_) =>
                        setState(() => _selectedCategory = cat.name),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
            ],

            // Spending preview banner.
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppTheme.infoBlue,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Actual spending so far in ${DateHelpers.formatMonthLabel(_selectedMonth)}: ${CurrencyFormatter.format(currentSpentInScope, currencyCode: currency)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Limit amount input.
            TextFormField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: InputDecoration(
                labelText: 'Monthly Limit ($currency) *',
                hintText: 'e.g. 20000',
                prefixIcon: const Icon(Icons.savings_outlined),
                prefixText: '$currency ',
                helperText:
                    'Warning notifications trigger at 75%, 90%, and 100% usage.',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a budget limit.';
                }
                final parsed = double.tryParse(value.trim());
                if (parsed == null || parsed <= 0) {
                  return 'Budget amount must be greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 26),

            FilledButton.icon(
              onPressed: _isSaving ? null : _saveBudget,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(widget.isEditing ? 'Update Budget' : 'Save Budget'),
            ),
          ],
        ),
      ),
    );
  }
}
