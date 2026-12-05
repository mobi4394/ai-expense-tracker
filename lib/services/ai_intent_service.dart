import '../models/chat_message_model.dart';
import '../utils/app_constants.dart';
import 'ai_categorizer.dart';

/// Recognized offline financial assistant intents.
enum FinancialIntent {
  greeting,
  monthlyExpenses,
  monthlyIncome,
  totalIncome,
  totalExpenses,
  currentBalance,
  highestExpenseCategory,
  categorySpending,
  budgetStatus,
  monthlyComparison,
  averageDailyExpenses,
  recentTransactions,
  savingRecommendations,
  financialSummary,
  logTransaction,
  invalidTransactionAttempt,
  unsupported,
}

/// Output of offline intent classification and optional entity extraction.
class IntentResolution {
  const IntentResolution({
    required this.intent,
    this.targetCategory,
    this.usePreviousMonth = false,
    this.useAllTime = false,
    this.proposedTransaction,
    this.validationError,
  });

  final FinancialIntent intent;
  final String? targetCategory;
  final bool usePreviousMonth;
  final bool useAllTime;
  final PendingTransactionProposal? proposedTransaction;
  final String? validationError;
}

/// Offline rule-based natural-language intent classifier and transaction parser.
///
/// NOTE: Uses deterministic pattern matching rather than a generative LLM,
/// keeping financial assistant parsing 100% offline, fast, and predictable.
class AiIntentService {
  AiIntentService({ExpenseCategorizer? categorizer})
      : _categorizer = categorizer ?? AiCategorizer();

  final ExpenseCategorizer _categorizer;

  static final RegExp _questionStarter = RegExp(
    r'^(how|what|where|when|why|which|am i|are my|do i|did i|can i|could i|show|give|tell|list|compare|check|summarize|summary)',
  );

  static final RegExp _expenseActionPattern = RegExp(
    r'\b(spent|spend|paid|pay|bought|buy|purchased|purchase|ordered|order|charged|debited|deducted|cost|add expense|log expense|record expense)\b',
  );

  static final RegExp _incomeActionPattern = RegExp(
    r'\b(earned|earn|received|receive|got paid|got|credited|deposited|deposit|add income|log income|record income|income of|salary of|made)\b',
  );

  static const Map<String, List<String>> _categoryAliases = {
    'Food & Groceries': ['food', 'groceries', 'grocery', 'dining', 'restaurant', 'lunch', 'dinner', 'breakfast', 'coffee', 'meal'],
    'Transport': ['transport', 'uber', 'careem', 'fuel', 'petrol', 'taxi', 'commute', 'bus', 'travel', 'ride'],
    'Shopping': ['shopping', 'clothes', 'shoes', 'daraz', 'amazon', 'mall', 'electronics', 'gadgets'],
    'Bills & Utilities': ['bills', 'bill', 'utilities', 'utility', 'electricity', 'gas', 'water', 'internet', 'wifi'],
    'Education': ['education', 'tuition', 'university', 'school', 'college', 'books', 'course', 'semester'],
    'Entertainment': ['entertainment', 'movies', 'movie', 'cinema', 'netflix', 'gaming', 'games', 'outing'],
    'Health': ['health', 'medical', 'medicine', 'pharmacy', 'doctor', 'hospital', 'clinic', 'gym'],
    'Rent': ['rent', 'hostel', 'apartment', 'house rent', 'room rent'],
    'Personal Care': ['personal care', 'salon', 'barber', 'haircut', 'grooming', 'laundry', 'skincare'],
    'Other': ['other'],
  };

  IntentResolution analyze(
    String rawInput, {
    DateTime? referenceDate,
  }) {
    final trimmed = rawInput.trim();
    final lower = trimmed.toLowerCase();
    final now = referenceDate ?? DateTime.now();

    if (trimmed.isEmpty) {
      return const IntentResolution(intent: FinancialIntent.unsupported);
    }

    // 1. Check natural-language transaction logging first (only for non-questions).
    final isQuestion = trimmed.endsWith('?') || _questionStarter.hasMatch(lower);
    if (!isQuestion) {
      final parsedTx = _tryExtractTransaction(trimmed, lower, now);
      if (parsedTx != null) {
        return parsedTx;
      }
    }

    final usePreviousMonth = lower.contains('last month') ||
        lower.contains('previous month') ||
        lower.contains('past month');
    final useAllTime = lower.contains('all time') ||
        lower.contains('overall') ||
        lower.contains('in total') ||
        lower.contains('total ');

    // 2. Financial summary / overview.
    if (_matchesAny(lower, [
      'financial summary',
      'summary',
      'overview',
      'full report',
      'financial report',
      'financial health',
      'how am i doing',
      'my finances',
    ])) {
      return IntentResolution(
        intent: FinancialIntent.financialSummary,
        usePreviousMonth: usePreviousMonth,
      );
    }

    // 3. Month-over-month comparison / trends.
    if (_matchesAny(lower, [
      'compare',
      'comparison',
      'vs last month',
      'versus last month',
      'compared to last month',
      'compared with last month',
      'spending trend',
      'trends',
      'more or less than last month',
    ])) {
      return const IntentResolution(intent: FinancialIntent.monthlyComparison);
    }

    // 4. Budget status & overspending.
    if (_matchesAny(lower, [
      'budget',
      'budgets',
      'exceeding',
      'exceeded',
      'over budget',
      'spending limit',
      'monthly limit',
      'within budget',
    ])) {
      return IntentResolution(
        intent: FinancialIntent.budgetStatus,
        usePreviousMonth: usePreviousMonth,
      );
    }

    // 5. Saving recommendations / advice.
    if (_matchesAny(lower, [
      'save more',
      'save money',
      'saving tips',
      'savings tips',
      'how can i save',
      'how to save',
      'cut expenses',
      'reduce spending',
      'reduce expenses',
      'recommend',
      'recommendation',
      'advice',
      'suggestions',
      'improve saving',
    ])) {
      return const IntentResolution(
        intent: FinancialIntent.savingRecommendations,
      );
    }

    // 6. Highest / top spending category.
    if (_matchesAny(lower, [
      'most of my money',
      'where is my money going',
      'where did my money go',
      'where did most',
      'where is most',
      'highest spending',
      'highest expense',
      'top spending',
      'top category',
      'biggest expense',
      'largest category',
      'spend the most',
      'spending the most',
    ])) {
      return IntentResolution(
        intent: FinancialIntent.highestExpenseCategory,
        usePreviousMonth: usePreviousMonth,
        useAllTime: lower.contains('all time') || lower.contains('ever'),
      );
    }

    // 7. Recent transactions.
    if (_matchesAny(lower, [
      'recent transaction',
      'recent expenses',
      'last transaction',
      'latest transaction',
      'transaction history',
      'what did i buy',
      'recent spending',
    ])) {
      return const IntentResolution(intent: FinancialIntent.recentTransactions);
    }

    // 8. Average daily spending.
    if (_matchesAny(lower, [
      'daily average',
      'average daily',
      'per day',
      'a day',
      'daily spend',
      'daily expense',
    ])) {
      return IntentResolution(
        intent: FinancialIntent.averageDailyExpenses,
        usePreviousMonth: usePreviousMonth,
      );
    }

    // 9. Specific category or category breakdown question.
    final matchedCategory = _extractMentionedCategory(lower);
    if (matchedCategory != null ||
        _matchesAny(lower, [
          'by category',
          'category breakdown',
          'spending categories',
          'categories',
          'category wise',
        ])) {
      return IntentResolution(
        intent: FinancialIntent.categorySpending,
        targetCategory: matchedCategory,
        usePreviousMonth: usePreviousMonth,
        useAllTime: lower.contains('all time') || lower.contains('overall'),
      );
    }

    // 10. Current balance / money left.
    if (_matchesAny(lower, [
      'balance',
      'money do i have left',
      'how much left',
      'money left',
      'remaining money',
      'available money',
      'net worth',
      'how much do i have',
    ])) {
      return const IntentResolution(intent: FinancialIntent.currentBalance);
    }

    // 11. Income queries (monthly vs total).
    if (_matchesAny(lower, [
      'income',
      'earned',
      'earn',
      'salary',
      'made this month',
      'make this month',
    ])) {
      if (lower.contains('this month') || usePreviousMonth) {
        return IntentResolution(
          intent: FinancialIntent.monthlyIncome,
          usePreviousMonth: usePreviousMonth,
        );
      }
      return IntentResolution(
        intent: useAllTime
            ? FinancialIntent.totalIncome
            : FinancialIntent.monthlyIncome,
        usePreviousMonth: usePreviousMonth,
      );
    }

    // 12. Expense queries (monthly vs total).
    if (_matchesAny(lower, [
      'spend',
      'spent',
      'expense',
      'expenses',
      'spending',
      'cost',
    ])) {
      if (lower.contains('this month') || usePreviousMonth) {
        return IntentResolution(
          intent: FinancialIntent.monthlyExpenses,
          usePreviousMonth: usePreviousMonth,
        );
      }
      return IntentResolution(
        intent: useAllTime
            ? FinancialIntent.totalExpenses
            : FinancialIntent.monthlyExpenses,
        usePreviousMonth: usePreviousMonth,
      );
    }

    // 13. Savings amount check.
    if (_matchesAny(lower, ['savings', 'saved'])) {
      return IntentResolution(
        intent: FinancialIntent.financialSummary,
        usePreviousMonth: usePreviousMonth,
      );
    }

    // 14. Greeting / help.
    if (_matchesAny(lower, [
      'hello',
      'hi',
      'hey',
      'salam',
      'assalam',
      'help',
      'what can you do',
      'who are you',
    ])) {
      return const IntentResolution(intent: FinancialIntent.greeting);
    }

    return const IntentResolution(intent: FinancialIntent.unsupported);
  }

  IntentResolution? _tryExtractTransaction(
    String raw,
    String lower,
    DateTime now,
  ) {
    final hasIncomeCue = _incomeActionPattern.hasMatch(lower);
    final hasExpenseCue = _expenseActionPattern.hasMatch(lower);

    if (!hasIncomeCue && !hasExpenseCue) {
      return null;
    }

    // Reject obvious negative numbers immediately.
    final negativeMatch = RegExp(r'-\s*\d+(?:,\d{3})*(?:\.\d+)?').firstMatch(raw);
    if (negativeMatch != null) {
      return const IntentResolution(
        intent: FinancialIntent.invalidTransactionAttempt,
        validationError:
            'Transaction amount must be greater than zero. Please enter a positive amount (for example: "I spent 500 rupees on lunch").',
      );
    }

    // Extract first positive numeric token (supports commas & decimals).
    final amountMatch =
        RegExp(r'(?:pkr|rs\.?|usd|\$|€|£|inr|₹|aed|sar)?\s*(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?', caseSensitive: false)
            .firstMatch(raw);

    if (amountMatch == null) {
      return const IntentResolution(
        intent: FinancialIntent.invalidTransactionAttempt,
        validationError:
            'I couldn\'t find a valid amount in that message. Try something like "I spent 500 rupees on lunch" or "Received 50000 salary".',
      );
    }

    final wholePart = amountMatch.group(1)!.replaceAll(',', '');
    final fracPart = amountMatch.group(2);
    final parsedAmount = double.tryParse(
      fracPart != null ? '$wholePart.$fracPart' : wholePart,
    );

    if (parsedAmount == null || parsedAmount <= 0 || parsedAmount.isNaN) {
      return const IntentResolution(
        intent: FinancialIntent.invalidTransactionAttempt,
        validationError:
            'Amount must be greater than zero. Please provide a valid positive number.',
      );
    }

    // Determine income vs expense (income cues win when both absent of expense verbs,
    // or when explicitly mentioning salary/freelance/gift/income/earned/received).
    final isIncome = hasIncomeCue && !hasExpenseCue;
    final txType = isIncome ? AppConstants.typeIncome : AppConstants.typeExpense;

    // Detect simple date cues ("yesterday").
    final txDate = lower.contains('yesterday')
        ? now.subtract(const Duration(days: 1))
        : now;

    // Extract clean description by removing numeric/currency & boilerplate verbs.
    final description = _extractDescription(raw, isIncome: isIncome);
    if (description.isEmpty) {
      return const IntentResolution(
        intent: FinancialIntent.invalidTransactionAttempt,
        validationError:
            'Please include what the transaction was for (for example: "I spent 500 rupees on lunch" or "Received 50000 monthly salary").',
      );
    }

    // Use existing offline AiCategorizer for consistent category suggestion.
    final suggestion = _categorizer.suggestCategory(
      '$description $raw',
      transactionType: txType,
    );

    final proposal = PendingTransactionProposal(
      title: description,
      amount: parsedAmount,
      type: txType,
      category: suggestion.category,
      date: txDate,
    );

    final validationError = proposal.validate();
    if (validationError != null) {
      return IntentResolution(
        intent: FinancialIntent.invalidTransactionAttempt,
        validationError: validationError,
      );
    }

    return IntentResolution(
      intent: FinancialIntent.logTransaction,
      proposedTransaction: proposal,
    );
  }

  String _extractDescription(String raw, {required bool isIncome}) {
    var cleaned = raw;

    // Prefer explicit phrase after "on", "for", or "from" when present.
    final prepMatch = RegExp(
      r'\b(?:on|for|from|as)\s+([a-zA-Z][a-zA-Z0-9\s&\-\/]{1,60})$',
      caseSensitive: false,
    ).firstMatch(cleaned.trim());

    if (prepMatch != null) {
      cleaned = prepMatch.group(1)!;
    } else {
      // Otherwise strip action verbs, pronouns, amounts, and currency tokens.
      cleaned = cleaned
          .replaceAll(
            RegExp(
              r'\b(i|just|today|yesterday|spent|spend|paid|pay|bought|buy|purchased|purchase|ordered|order|earned|earn|received|receive|got|credited|deposited|deposit|add|log|record|expense|income|made|of|a|an|the|my)\b',
              caseSensitive: false,
            ),
            ' ',
          )
          .replaceAll(
            RegExp(
              r'(?:pkr|rs\.?|rupees?|dollars?|usd|eur|gbp|inr|aed|sar|\$|€|£|₹|\/-)',
              caseSensitive: false,
            ),
            ' ',
          )
          .replaceAll(RegExp(r'\b\d{1,3}(?:,\d{3})*(?:\.\d+)?\b'), ' ');
    }

    cleaned = cleaned
        .replaceAll(
          RegExp(r'\b(today|yesterday)\b', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'\b(?:pkr|rs\.?|rupees?|dollars?|usd)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'^[\s\-:,.;]+|[\s\-:,.;]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.isEmpty) {
      return isIncome ? 'Income entry' : '';
    }

    // Capitalize first letter cleanly.
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  String? _extractMentionedCategory(String lower) {
    for (final entry in _categoryAliases.entries) {
      for (final alias in entry.value) {
        if (RegExp('\\b${RegExp.escape(alias)}\\b').hasMatch(lower)) {
          return entry.key;
        }
      }
    }
    return null;
  }

  bool _matchesAny(String text, List<String> keywords) {
    return keywords.any(text.contains);
  }
}
