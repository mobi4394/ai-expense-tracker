import '../models/chat_message_model.dart';
import '../utils/app_constants.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helpers.dart';
import 'ai_insights_service.dart';
import 'ai_intent_service.dart';
import 'financial_tools_service.dart';

/// Structured response produced by an [AiChatProvider].
class AiChatResponse {
  const AiChatResponse({
    required this.replyText,
    required this.intent,
    this.pendingTransaction,
  });

  final String replyText;
  final FinancialIntent intent;
  final PendingTransactionProposal? pendingTransaction;
}

/// Provider-agnostic abstraction supporting our modular hybrid AI architecture.
///
/// The default implementation runs 100% offline using controlled SQLite financial
/// tools. A future optional LLM backend can implement this interface (or
/// [ExternalLlmAdapter]) behind an explicit user-consent gate without modifying
/// any UI or repository code.
abstract class AiChatProvider {
  Future<AiChatResponse> generateResponse(
    String userMessage, {
    String currencyCode = AppConstants.defaultCurrencyCode,
    DateTime? referenceDate,
  });
}

/// Optional future external LLM adapter contract (disabled by default).
/// Never embed private API keys in the APK and never transmit user financial
/// records without explicit opt-in consent.
abstract class ExternalLlmAdapter {
  bool get isConfigured;
  bool get hasExplicitUserConsent;
  Future<String?> enhanceResponse({
    required String userPrompt,
    required String localSummaryContext,
  });
}

/// Offline-first hybrid AI Financial Assistant service connected to SQLite.
class AiChatService implements AiChatProvider {
  AiChatService({
    FinancialToolsService? financialTools,
    AiIntentService? intentService,
    AiInsightsService? insightsService,
    ExternalLlmAdapter? optionalLlmAdapter,
  })  : _tools = financialTools ?? FinancialToolsService(),
        _intentService = intentService ?? AiIntentService(),
        _insightsService = insightsService ?? const AiInsightsService(),
        _optionalLlm = optionalLlmAdapter;

  final FinancialToolsService _tools;
  final AiIntentService _intentService;
  final AiInsightsService _insightsService;
  final ExternalLlmAdapter? _optionalLlm;

  /// Suggested starter questions shown in the chatbot welcome experience.
  static const List<String> suggestedQuestions = [
    'How much did I spend this month?',
    'Where is most of my money going?',
    'How much money do I have left?',
    'Am I exceeding my budget?',
    'How can I save more money?',
    'Give me my financial summary.',
  ];

  @override
  Future<AiChatResponse> generateResponse(
    String userMessage, {
    String currencyCode = AppConstants.defaultCurrencyCode,
    DateTime? referenceDate,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final resolution = _intentService.analyze(userMessage, referenceDate: now);

    final currentMonthKey = DateHelpers.toMonthKey(now);
    final targetMonthKey = resolution.usePreviousMonth
        ? DateHelpers.shiftMonthKey(currentMonthKey, -1)
        : currentMonthKey;
    final targetMonthLabel = DateHelpers.formatMonthLabel(targetMonthKey);

    switch (resolution.intent) {
      case FinancialIntent.greeting:
        return const AiChatResponse(
          replyText:
              'Hello! I\'m your offline AI Financial Assistant. Ask me about your monthly spending, top categories, balance, budgets, trends, or savings tips — or describe a transaction like "I spent 500 rupees on lunch" to record it with your confirmation.',
          intent: FinancialIntent.greeting,
        );

      case FinancialIntent.invalidTransactionAttempt:
        return AiChatResponse(
          replyText: resolution.validationError ??
              'Please provide a valid positive amount and description (e.g., "I spent 500 rupees on lunch").',
          intent: FinancialIntent.invalidTransactionAttempt,
        );

      case FinancialIntent.logTransaction:
        final proposal = resolution.proposedTransaction!;
        final formattedAmount = CurrencyFormatter.format(
          proposal.amount,
          currencyCode: currencyCode,
        );
        final typeLabel = proposal.isIncome ? 'Income' : 'Expense';
        final dateHint = DateHelpers.formatRelativeDay(
          proposal.date,
          reference: now,
        );
        return AiChatResponse(
          replyText: 'I detected the following transaction:\n\n'
              'Amount: $formattedAmount\n'
              'Type: $typeLabel\n'
              'Category: ${proposal.category}\n'
              'Description: ${proposal.title}\n'
              'Date: $dateHint\n\n'
              'Would you like me to add this transaction?',
          intent: FinancialIntent.logTransaction,
          pendingTransaction: proposal,
        );

      case FinancialIntent.monthlyExpenses:
        final spent = await _tools.getMonthlyExpenses(
          monthKey: targetMonthKey,
          referenceDate: now,
        );
        if (spent <= 0) {
          return AiChatResponse(
            replyText:
                'You have no recorded expenses for $targetMonthLabel yet. You can add one using the + button or tell me something like "I spent 500 rupees on lunch".',
            intent: FinancialIntent.monthlyExpenses,
          );
        }
        final top = await _tools.getHighestExpenseCategory(
          monthKey: targetMonthKey,
          referenceDate: now,
        );
        final spentStr =
            CurrencyFormatter.format(spent, currencyCode: currencyCode);
        final topPart = top != null
            ? ' Your largest category is ${top.category} (${CurrencyFormatter.format(top.amount, currencyCode: currencyCode)}, ${top.sharePercent.toStringAsFixed(0)}%).'
            : '';
        return AiChatResponse(
          replyText:
              'You spent $spentStr in $targetMonthLabel.$topPart',
          intent: FinancialIntent.monthlyExpenses,
        );

      case FinancialIntent.totalExpenses:
        final totalExp = await _tools.getTotalExpenses();
        if (totalExp <= 0) {
          return const AiChatResponse(
            replyText:
                'You haven\'t recorded any expenses yet. Add your first expense to begin tracking.',
            intent: FinancialIntent.totalExpenses,
          );
        }
        return AiChatResponse(
          replyText:
              'Your total recorded expenses across all dates are ${CurrencyFormatter.format(totalExp, currencyCode: currencyCode)}.',
          intent: FinancialIntent.totalExpenses,
        );

      case FinancialIntent.monthlyIncome:
        final income = await _tools.getMonthlyIncome(
          monthKey: targetMonthKey,
          referenceDate: now,
        );
        if (income <= 0) {
          return AiChatResponse(
            replyText:
                'You have no recorded income for $targetMonthLabel yet. You can add income via the + button or type "Received 50000 monthly salary".',
            intent: FinancialIntent.monthlyIncome,
          );
        }
        return AiChatResponse(
          replyText:
              'Your recorded income for $targetMonthLabel is ${CurrencyFormatter.format(income, currencyCode: currencyCode)}.',
          intent: FinancialIntent.monthlyIncome,
        );

      case FinancialIntent.totalIncome:
        final totalInc = await _tools.getTotalIncome();
        if (totalInc <= 0) {
          return const AiChatResponse(
            replyText: 'You have no recorded income transactions yet.',
            intent: FinancialIntent.totalIncome,
          );
        }
        return AiChatResponse(
          replyText:
              'Your total recorded income across all dates is ${CurrencyFormatter.format(totalInc, currencyCode: currencyCode)}.',
          intent: FinancialIntent.totalIncome,
        );

      case FinancialIntent.currentBalance:
        final allTx = await _tools.getAllTransactions();
        if (allTx.isEmpty) {
          return const AiChatResponse(
            replyText:
                'Your current balance is 0 because no income or expense transactions have been recorded yet.',
            intent: FinancialIntent.currentBalance,
          );
        }
        final income = await _tools.getTotalIncome();
        final expenses = await _tools.getTotalExpenses();
        final balance = income - expenses;
        final balanceStr =
            CurrencyFormatter.format(balance, currencyCode: currencyCode);
        final incomeStr =
            CurrencyFormatter.format(income, currencyCode: currencyCode);
        final expenseStr =
            CurrencyFormatter.format(expenses, currencyCode: currencyCode);
        return AiChatResponse(
          replyText:
              'Your current available balance is $balanceStr (Total Income: $incomeStr − Total Expenses: $expenseStr).',
          intent: FinancialIntent.currentBalance,
        );

      case FinancialIntent.highestExpenseCategory:
        final top = await _tools.getHighestExpenseCategory(
          monthKey: targetMonthKey,
          allTime: resolution.useAllTime,
          referenceDate: now,
        );
        if (top == null) {
          final fallbackTop = await _tools.getHighestExpenseCategory(
            allTime: true,
            referenceDate: now,
          );
          if (fallbackTop == null) {
            return const AiChatResponse(
              replyText:
                  'There are no expense records yet, so I cannot determine your top spending category.',
              intent: FinancialIntent.highestExpenseCategory,
            );
          }
          return AiChatResponse(
            replyText:
                'You have no expenses in $targetMonthLabel yet. Across your full history, your highest spending category is ${fallbackTop.category} with ${CurrencyFormatter.format(fallbackTop.amount, currencyCode: currencyCode)} (${fallbackTop.sharePercent.toStringAsFixed(0)}% of all expenses).',
            intent: FinancialIntent.highestExpenseCategory,
          );
        }
        final scopeLabel =
            resolution.useAllTime ? 'overall' : 'in $targetMonthLabel';
        return AiChatResponse(
          replyText:
              'Your highest spending category $scopeLabel is ${top.category}. You spent ${CurrencyFormatter.format(top.amount, currencyCode: currencyCode)} in this category, which is ${top.sharePercent.toStringAsFixed(0)}% of your total expenses.',
          intent: FinancialIntent.highestExpenseCategory,
        );

      case FinancialIntent.categorySpending:
        final byCategory = await _tools.getExpensesByCategory(
          monthKey: targetMonthKey,
          allTime: resolution.useAllTime,
          referenceDate: now,
        );
        final scopeLabel =
            resolution.useAllTime ? 'overall' : 'in $targetMonthLabel';
        if (resolution.targetCategory != null) {
          final target = resolution.targetCategory!;
          final amount = byCategory[target] ?? 0.0;
          if (amount <= 0) {
            return AiChatResponse(
              replyText:
                  'You have no recorded expenses under $target $scopeLabel.',
              intent: FinancialIntent.categorySpending,
            );
          }
          final total =
              byCategory.values.fold<double>(0.0, (sum, v) => sum + v);
          final pct = total > 0 ? (amount / total) * 100 : 0.0;
          return AiChatResponse(
            replyText:
                'You spent ${CurrencyFormatter.format(amount, currencyCode: currencyCode)} on $target $scopeLabel (${pct.toStringAsFixed(0)}% of your expenses).',
            intent: FinancialIntent.categorySpending,
          );
        }

        if (byCategory.isEmpty) {
          return AiChatResponse(
            replyText: 'No expense categories have recorded spending $scopeLabel.',
            intent: FinancialIntent.categorySpending,
          );
        }
        final total = byCategory.values.fold<double>(0.0, (sum, v) => sum + v);
        final lines = byCategory.entries.take(5).map((e) {
          final pct = total > 0 ? (e.value / total) * 100 : 0.0;
          return '• ${e.key}: ${CurrencyFormatter.format(e.value, currencyCode: currencyCode)} (${pct.toStringAsFixed(0)}%)';
        }).join('\n');
        return AiChatResponse(
          replyText: 'Here is your expense breakdown $scopeLabel:\n\n$lines',
          intent: FinancialIntent.categorySpending,
        );

      case FinancialIntent.budgetStatus:
        final budgets = await _tools.getBudgetStatus(
          monthKey: targetMonthKey,
          referenceDate: now,
        );
        if (budgets.isEmpty) {
          return AiChatResponse(
            replyText:
                'You haven\'t created any budgets for $targetMonthLabel yet. Open the Budgets tab to set an overall monthly limit or category limits.',
            intent: FinancialIntent.budgetStatus,
          );
        }
        final exceeded = budgets.where((b) => b.isExceeded).toList();
        final warnings = budgets
            .where((b) => !b.isExceeded && b.percentage >= 75)
            .toList();

        final header = exceeded.isNotEmpty
            ? 'Yes — you have exceeded ${exceeded.length} of ${budgets.length} budget(s) in $targetMonthLabel:'
            : warnings.isNotEmpty
                ? 'You are within budget, but ${warnings.length} budget(s) are at or above 75% in $targetMonthLabel:'
                : 'Great job! All ${budgets.length} budget(s) for $targetMonthLabel are currently on track:';

        final details = budgets.map((p) {
          final spentStr =
              CurrencyFormatter.format(p.spent, currencyCode: currencyCode);
          final limitStr = CurrencyFormatter.format(
            p.budget.amount,
            currencyCode: currencyCode,
          );
          final statusStr = p.isExceeded
              ? 'Over by ${CurrencyFormatter.format(p.exceededAmount, currencyCode: currencyCode)}'
              : '${CurrencyFormatter.format(p.remaining, currencyCode: currencyCode)} remaining';
          return '• ${p.budget.displayName}: $spentStr / $limitStr (${p.percentage.toStringAsFixed(0)}% — $statusStr)';
        }).join('\n');

        return AiChatResponse(
          replyText: '$header\n\n$details',
          intent: FinancialIntent.budgetStatus,
        );

      case FinancialIntent.monthlyComparison:
        final cmp = await _tools.getMonthlyComparison(
          monthKey: currentMonthKey,
          referenceDate: now,
        );
        final curLabel = DateHelpers.formatMonthLabel(cmp.currentMonthKey);
        final prevLabel = DateHelpers.formatMonthLabel(cmp.previousMonthKey);

        if (cmp.currentMonthExpense <= 0 && !cmp.hasPreviousMonthData) {
          return const AiChatResponse(
            replyText:
                'There are no expense records for this month or last month yet, so a monthly comparison isn\'t available.',
            intent: FinancialIntent.monthlyComparison,
          );
        }
        if (!cmp.hasPreviousMonthData) {
          return AiChatResponse(
            replyText:
                'You spent ${CurrencyFormatter.format(cmp.currentMonthExpense, currencyCode: currencyCode)} in $curLabel, but there are no recorded expenses for $prevLabel to compare against.',
            intent: FinancialIntent.monthlyComparison,
          );
        }
        final pct = cmp.percentageChange!;
        final curStr = CurrencyFormatter.format(
          cmp.currentMonthExpense,
          currencyCode: currencyCode,
        );
        final prevStr = CurrencyFormatter.format(
          cmp.previousMonthExpense,
          currencyCode: currencyCode,
        );
        final diffStr = CurrencyFormatter.format(
          cmp.difference.abs(),
          currencyCode: currencyCode,
        );

        final direction = pct > 0.5
            ? 'increased by ${pct.toStringAsFixed(0)}% ($diffStr more)'
            : pct < -0.5
                ? 'decreased by ${pct.abs().toStringAsFixed(0)}% ($diffStr less)'
                : 'remained nearly unchanged';

        return AiChatResponse(
          replyText:
              'Your expenses $direction in $curLabel ($curStr) compared with $prevLabel ($prevStr).',
          intent: FinancialIntent.monthlyComparison,
        );

      case FinancialIntent.averageDailyExpenses:
        final avg = await _tools.getAverageDailyExpenses(
          monthKey: targetMonthKey,
          referenceDate: now,
        );
        if (avg.totalExpense <= 0) {
          return AiChatResponse(
            replyText:
                'You have no recorded expenses in $targetMonthLabel to compute a daily average.',
            intent: FinancialIntent.averageDailyExpenses,
          );
        }
        final avgStr = CurrencyFormatter.format(
          avg.actualDailyAverage,
          currencyCode: currencyCode,
        );
        final estimatePart = avg.hasEnoughDataForEstimate
            ? '\nEstimated full-month pace (estimate): ${CurrencyFormatter.format(avg.estimatedMonthEndTotal!, currencyCode: currencyCode)}.'
            : '\nMore days of actual spending are needed before estimating a monthly pace.';
        return AiChatResponse(
          replyText:
              'Your actual average daily spending in $targetMonthLabel is $avgStr across ${avg.elapsedDays} elapsed day(s).$estimatePart',
          intent: FinancialIntent.averageDailyExpenses,
        );

      case FinancialIntent.recentTransactions:
        final recent = await _tools.getRecentTransactions(limit: 5);
        if (recent.isEmpty) {
          return const AiChatResponse(
            replyText: 'You don\'t have any recorded transactions yet.',
            intent: FinancialIntent.recentTransactions,
          );
        }
        final lines = recent.map((t) {
          final amt = CurrencyFormatter.formatTransaction(
            t.amount,
            isIncome: t.isIncome,
            currencyCode: currencyCode,
          );
          return '• ${t.title} (${t.category}) — $amt on ${DateHelpers.formatDate(t.date)}';
        }).join('\n');
        return AiChatResponse(
          replyText: 'Here are your ${recent.length} most recent transactions:\n\n$lines',
          intent: FinancialIntent.recentTransactions,
        );

      case FinancialIntent.savingRecommendations:
        return _buildSavingRecommendations(
          currencyCode: currencyCode,
          now: now,
        );

      case FinancialIntent.financialSummary:
        return _buildFinancialSummary(
          monthKey: targetMonthKey,
          monthLabel: targetMonthLabel,
          currencyCode: currencyCode,
          now: now,
        );

      case FinancialIntent.unsupported:
        final fallback =
            'I can answer offline financial questions based on your local SQLite records, such as:\n'
            '• "How much did I spend this month?"\n'
            '• "Where is most of my money going?"\n'
            '• "Am I exceeding my budget?"\n'
            '• "Compare this month with last month"\n'
            '• "How can I save more money?"\n'
            '• Or log a transaction: "I spent 500 rupees on lunch"';

        if (_optionalLlm != null &&
            _optionalLlm.isConfigured &&
            _optionalLlm.hasExplicitUserConsent) {
          final enhanced = await _optionalLlm.enhanceResponse(
            userPrompt: userMessage,
            localSummaryContext: fallback,
          );
          if (enhanced != null && enhanced.trim().isNotEmpty) {
            return AiChatResponse(
              replyText: enhanced.trim(),
              intent: FinancialIntent.unsupported,
            );
          }
        }

        return AiChatResponse(
          replyText: fallback,
          intent: FinancialIntent.unsupported,
        );
    }
  }

  Future<AiChatResponse> _buildSavingRecommendations({
    required String currencyCode,
    required DateTime now,
  }) async {
    final allTx = await _tools.getAllTransactions();
    if (allTx.isEmpty) {
      return const AiChatResponse(
        replyText:
            'I don\'t have any financial records yet to personalize savings advice. Start logging your daily expenses and income, and I will analyze your actual spending patterns.',
        intent: FinancialIntent.savingRecommendations,
      );
    }

    final monthKey = DateHelpers.toMonthKey(now);
    final budgets = await _tools.getBudgetStatus(
      monthKey: monthKey,
      referenceDate: now,
    );
    final insights = _insightsService.generateInsights(
      transactions: allTx,
      currentMonthBudgets: budgets,
      currencyCode: currencyCode,
      referenceDate: now,
    );

    final top = await _tools.getHighestExpenseCategory(
      monthKey: monthKey,
      referenceDate: now,
    );

    final buffer = StringBuffer(
      'Based on your actual spending records, here are personalized ways to save more:\n',
    );

    if (top != null) {
      final topAmt =
          CurrencyFormatter.format(top.amount, currencyCode: currencyCode);
      final suggestedLimit = CurrencyFormatter.format(
        (top.amount * 0.85).roundToDouble(),
        currencyCode: currencyCode,
      );
      buffer.writeln(
        '\n1. Focus on ${top.category}: You spent $topAmt (${top.sharePercent.toStringAsFixed(0)}% of this month\'s expenses). Consider setting a monthly limit around $suggestedLimit (estimated 15% reduction).',
      );
    }

    var itemIndex = top != null ? 2 : 1;
    for (final insight in insights.take(3)) {
      if (top != null && insight.title.startsWith('Top Spending')) continue;
      final tag = insight.isEstimate ? ' (Estimate)' : '';
      buffer.writeln(
        '\n$itemIndex. ${insight.title}$tag: ${insight.recommendation}',
      );
      itemIndex++;
    }

    return AiChatResponse(
      replyText: buffer.toString().trim(),
      intent: FinancialIntent.savingRecommendations,
    );
  }

  Future<AiChatResponse> _buildFinancialSummary({
    required String monthKey,
    required String monthLabel,
    required String currencyCode,
    required DateTime now,
  }) async {
    final allTx = await _tools.getAllTransactions();
    if (allTx.isEmpty) {
      return const AiChatResponse(
        replyText:
            'Your financial summary is currently empty because no transactions are stored yet. Add income or expenses to generate a live summary.',
        intent: FinancialIntent.financialSummary,
      );
    }

    final balance = await _tools.getCurrentBalance();
    final monthIncome = await _tools.getMonthlyIncome(
      monthKey: monthKey,
      referenceDate: now,
    );
    final monthExpense = await _tools.getMonthlyExpenses(
      monthKey: monthKey,
      referenceDate: now,
    );
    final top = await _tools.getHighestExpenseCategory(
      monthKey: monthKey,
      referenceDate: now,
    );
    final budgets = await _tools.getBudgetStatus(
      monthKey: monthKey,
      referenceDate: now,
    );
    final avg = await _tools.getAverageDailyExpenses(
      monthKey: monthKey,
      referenceDate: now,
    );

    final netMonth = monthIncome - monthExpense;
    final exceededCount = budgets.where((b) => b.isExceeded).length;

    final lines = <String>[
      'Financial Summary ($monthLabel — Actual Records):',
      '',
      '• Available Balance: ${CurrencyFormatter.format(balance, currencyCode: currencyCode)}',
      '• $monthLabel Income: ${CurrencyFormatter.format(monthIncome, currencyCode: currencyCode)}',
      '• $monthLabel Expenses: ${CurrencyFormatter.format(monthExpense, currencyCode: currencyCode)}',
      '• $monthLabel Net Savings: ${CurrencyFormatter.format(netMonth, currencyCode: currencyCode, showSign: true)}',
    ];

    if (top != null) {
      lines.add(
        '• Highest Category: ${top.category} (${CurrencyFormatter.format(top.amount, currencyCode: currencyCode)}, ${top.sharePercent.toStringAsFixed(0)}%)',
      );
    }
    if (avg.totalExpense > 0) {
      lines.add(
        '• Actual Daily Average: ${CurrencyFormatter.format(avg.actualDailyAverage, currencyCode: currencyCode)}/day',
      );
    }
    if (budgets.isNotEmpty) {
      lines.add(
        '• Budgets: ${budgets.length} active${exceededCount > 0 ? ' ($exceededCount exceeded)' : ' (all within limit)'}',
      );
    }

    return AiChatResponse(
      replyText: lines.join('\n'),
      intent: FinancialIntent.financialSummary,
    );
  }
}
