import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../models/transaction_model.dart';
import '../../providers/budget_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/ai_categorizer.dart';
import '../../utils/app_constants.dart';
import '../../utils/date_helpers.dart';

/// Form screen for adding a new transaction or editing an existing one.
/// Integrates live offline rule-based category suggestions with manual override.
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({
    super.key,
    this.existingTransaction,
  });

  final TransactionModel? existingTransaction;

  bool get isEditing => existingTransaction != null;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final AiCategorizer _categorizer = AiCategorizer();

  late String _type;
  late String _selectedCategory;
  late DateTime _selectedDate;
  bool _categoryManuallyChosen = false;
  bool _isSaving = false;
  CategorySuggestion? _suggestion;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTransaction;
    if (existing != null) {
      _type = existing.type;
      _selectedCategory = existing.category;
      _selectedDate = existing.date;
      _titleController.text = existing.title;
      _amountController.text = existing.amount == existing.amount.truncateToDouble()
          ? existing.amount.toStringAsFixed(0)
          : existing.amount.toStringAsFixed(2);
      _noteController.text = existing.note ?? '';
      _categoryManuallyChosen = true;
    } else {
      _type = AppConstants.typeExpense;
      _selectedCategory = 'Other';
      _selectedDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onDescriptionChanged() {
    final combined = '${_titleController.text} ${_noteController.text}'.trim();
    if (combined.isEmpty) {
      setState(() => _suggestion = null);
      return;
    }

    final suggestion = _categorizer.suggestCategory(
      combined,
      transactionType: _type,
    );

    setState(() {
      _suggestion = suggestion;
      if (!_categoryManuallyChosen && !suggestion.isFallback) {
        _selectedCategory = suggestion.category;
      }
    });
  }

  void _onTypeChanged(String newType) {
    if (_type == newType) return;
    setState(() {
      _type = newType;
      _categoryManuallyChosen = false;
      _selectedCategory = newType == AppConstants.typeIncome
          ? 'Salary'
          : 'Other';
    });
    _onDescriptionChanged();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2015, 1, 1),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  Future<void> _showAddCustomCategoryDialog() async {
    final controller = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Custom Category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Category name',
            hintText: 'e.g. Subscriptions',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) Navigator.pop(ctx, text);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (created != null && created.isNotEmpty && mounted) {
      final txProvider = context.read<TransactionProvider>();
      final cat = await txProvider.addCustomCategory(
        name: created,
        type: _type,
      );
      setState(() {
        _selectedCategory = cat.name;
        _categoryManuallyChosen = true;
      });
    }
  }

  Future<void> _saveTransaction() async {
    if (!_formKey.currentState!.validate()) return;

    final parsedAmount = double.tryParse(_amountController.text.trim());
    if (parsedAmount == null || parsedAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter an amount greater than 0.')),
      );
      return;
    }

    if (_selectedCategory.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      // Record manual override locally if user chose a different category than suggested.
      if (_suggestion != null &&
          !_suggestion!.isFallback &&
          _suggestion!.category != _selectedCategory) {
        _categorizer.recordManualCorrection(
          description: _titleController.text,
          suggestedCategory: _suggestion!.category,
          chosenCategory: _selectedCategory,
          transactionType: _type,
        );
      }

      final txProvider = context.read<TransactionProvider>();
      final budgetProvider = context.read<BudgetProvider>();
      final themeProvider = context.read<ThemeProvider>();

      final model = TransactionModel(
        id: widget.existingTransaction?.id,
        title: _titleController.text.trim(),
        amount: parsedAmount,
        type: _type,
        category: _selectedCategory,
        date: _selectedDate,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        createdAt: widget.existingTransaction?.createdAt ?? DateTime.now(),
      );

      if (widget.isEditing) {
        await txProvider.updateTransaction(model);
      } else {
        await txProvider.addTransaction(model);
      }

      // Check monthly budget thresholds (75%, 90%, 100%) for this transaction's month.
      if (model.isExpense) {
        await budgetProvider.evaluateAlertsForMonth(
          monthKey: DateHelpers.toMonthKey(model.date),
          transactions: txProvider.transactions,
          notificationsEnabled: themeProvider.notificationsEnabled,
          currencyCode: themeProvider.currencyCode,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Transaction updated.'
                  : 'Transaction saved successfully.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save transaction: $e')),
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
    final categories = txProvider.categoriesForType(_type);

    // Ensure selected category is valid for current type.
    final categoryNames = categories.map((c) => c.name).toList();
    if (categoryNames.isNotEmpty && !categoryNames.contains(_selectedCategory)) {
      _selectedCategory = categoryNames.last;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Transaction' : 'Add Transaction'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
          children: [
            // Transaction Type Toggle.
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(
                  value: AppConstants.typeExpense,
                  label: Text('Expense'),
                  icon: Icon(Icons.arrow_upward_rounded),
                ),
                ButtonSegment<String>(
                  value: AppConstants.typeIncome,
                  label: Text('Income'),
                  icon: Icon(Icons.arrow_downward_rounded),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) => _onTypeChanged(selection.first),
            ),
            const SizedBox(height: 20),

            // Title input with smart offline categorization.
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _onDescriptionChanged(),
              decoration: const InputDecoration(
                labelText: 'Title *',
                hintText: 'e.g. Bought groceries from supermarket',
                prefixIcon: Icon(Icons.title_rounded),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a transaction title.';
                }
                return null;
              },
            ),

            // Live Smart Category Suggestion Banner.
            if (_suggestion != null && !_suggestion!.isFallback) ...[
              const SizedBox(height: 10),
              _SmartSuggestionBanner(
                suggestion: _suggestion!,
                isApplied: _selectedCategory == _suggestion!.category,
                onApply: () {
                  setState(() {
                    _selectedCategory = _suggestion!.category;
                    _categoryManuallyChosen = false;
                  });
                },
              ),
            ],
            const SizedBox(height: 16),

            // Amount input.
            TextFormField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: InputDecoration(
                labelText: 'Amount ($currency) *',
                hintText: '0.00',
                prefixIcon: const Icon(Icons.payments_outlined),
                prefixText: '$currency ',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter an amount.';
                }
                final parsed = double.tryParse(value.trim());
                if (parsed == null || parsed <= 0) {
                  return 'Amount must be greater than zero.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Date selector.
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(14),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Date *',
                  prefixIcon: Icon(Icons.calendar_today_rounded),
                  suffixIcon: Icon(Icons.edit_calendar_rounded),
                ),
                child: Text(
                  DateHelpers.formatDate(_selectedDate),
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Category picker.
            Row(
              children: [
                Text(
                  'Category',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _showAddCustomCategoryDialog,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Custom'),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: categories.map((cat) {
                final isSelected = _selectedCategory == cat.name;
                final color = AppConstants.colorForCategory(cat.name);
                return ChoiceChip(
                  avatar: Icon(
                    AppConstants.iconForCategory(cat.name, iconKey: cat.icon),
                    size: 16,
                    color: isSelected ? Colors.white : color,
                  ),
                  label: Text(cat.name),
                  selected: isSelected,
                  selectedColor: color,
                  onSelected: (_) {
                    setState(() {
                      _selectedCategory = cat.name;
                      _categoryManuallyChosen = true;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Optional note / description.
            TextFormField(
              controller: _noteController,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _onDescriptionChanged(),
              decoration: const InputDecoration(
                labelText: 'Description / Note (Optional)',
                hintText: 'Add extra details about this transaction...',
                alignLabelWithHint: true,
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 42),
                  child: Icon(Icons.notes_rounded),
                ),
              ),
            ),
            const SizedBox(height: 26),

            // Save button.
            FilledButton.icon(
              onPressed: _isSaving ? null : _saveTransaction,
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
              label: Text(
                widget.isEditing ? 'Update Transaction' : 'Save Transaction',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmartSuggestionBanner extends StatelessWidget {
  const _SmartSuggestionBanner({
    required this.suggestion,
    required this.isApplied,
    required this.onApply,
  });

  final CategorySuggestion suggestion;
  final bool isApplied;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catColor = AppConstants.colorForCategory(suggestion.category);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: catColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: catColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, size: 18, color: catColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Smart suggestion: ${suggestion.category} (${suggestion.confidencePercent}%)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: catColor,
                  ),
                ),
                Text(
                  'Offline rule match${suggestion.matchedKeywords.isNotEmpty ? ' • "${suggestion.matchedKeywords.take(2).join(', ')}"' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: theme.brightness == Brightness.dark
                        ? AppTheme.darkTextSecondary
                        : AppTheme.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!isApplied)
            TextButton(
              onPressed: onApply,
              style: TextButton.styleFrom(
                foregroundColor: catColor,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text(
                'Apply',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          else
            Icon(Icons.check_circle_rounded, size: 18, color: catColor),
        ],
      ),
    );
  }
}
