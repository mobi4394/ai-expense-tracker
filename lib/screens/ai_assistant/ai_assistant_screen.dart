import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../providers/budget_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/ai_chat_service.dart';
import '../../utils/app_constants.dart';
import '../../widgets/chat_input_field.dart';
import '../../widgets/chat_message_bubble.dart';
import '../../widgets/suggested_question_card.dart';

/// Dedicated AI Financial Assistant chat screen connected to local SQLite records.
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({
    super.key,
    this.initialPrompt,
  });

  /// Optional starter prompt sent automatically when opened via a quick chip.
  final String? initialPrompt;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _lastRenderedCount = 0;

  static const List<IconData> _questionIcons = [
    Icons.calendar_month_rounded,
    Icons.pie_chart_outline_rounded,
    Icons.account_balance_wallet_outlined,
    Icons.warning_amber_rounded,
    Icons.savings_outlined,
    Icons.summarize_outlined,
  ];

  @override
  void initState() {
    super.initState();
    final prompt = widget.initialPrompt;
    if (prompt != null && prompt.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _submitQuestion(prompt);
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _submitCurrentInput() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();
    await _submitQuestion(text);
  }

  Future<void> _submitQuestion(String text) async {
    final chatProvider = context.read<ChatProvider>();
    final currency = context.read<ThemeProvider>().currencyCode;
    await chatProvider.sendMessage(text, currencyCode: currency);
    _scrollToBottom();
  }

  Future<void> _confirmClearChat() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Conversation?'),
        content: const Text(
          'This will clear your local chat history with the AI Financial Assistant. Your financial transactions and budgets will remain completely unchanged.',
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
            child: const Text('Clear Chat'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await context.read<ChatProvider>().clearConversation();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Conversation history cleared.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chatProvider = context.watch<ChatProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final txProvider = context.read<TransactionProvider>();
    final budgetProvider = context.read<BudgetProvider>();
    final currency = themeProvider.currencyCode;

    final itemCount =
        chatProvider.messages.length + (chatProvider.isTyping ? 1 : 0);
    if (itemCount != _lastRenderedCount) {
      _lastRenderedCount = itemCount;
      if (itemCount > 0) _scrollToBottom();
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.secondaryEmerald.withValues(alpha: 0.7),
                  width: 1.5,
                ),
              ),
              child: ClipOval(
                child: Image.asset(
                  AppConstants.appIconAsset,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI Financial Assistant',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppTheme.secondaryEmerald,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Offline • Connected to SQLite',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            color: theme.brightness == Brightness.dark
                                ? AppTheme.darkTextSecondary
                                : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (chatProvider.hasMessages)
            IconButton(
              tooltip: 'Clear conversation',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _confirmClearChat,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (chatProvider.errorMessage != null)
            MaterialBanner(
              content: Text(chatProvider.errorMessage!),
              leading: const Icon(
                Icons.error_outline_rounded,
                color: AppTheme.expenseRed,
              ),
              actions: [
                TextButton(
                  onPressed: chatProvider.dismissError,
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Expanded(
            child: chatProvider.isLoading
                ? const Center(child: CircularProgressIndicator())
                : !chatProvider.hasMessages && !chatProvider.isTyping
                    ? _buildWelcomeExperience(context)
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        itemCount: itemCount,
                        itemBuilder: (context, index) {
                          if (index >= chatProvider.messages.length) {
                            return const ChatTypingBubble();
                          }
                          final message = chatProvider.messages[index];
                          return ChatMessageBubble(
                            message: message,
                            currencyCode: currency,
                            onConfirmTransaction: () async {
                              await chatProvider.confirmPendingTransaction(
                                message,
                                transactionProvider: txProvider,
                                budgetProvider: budgetProvider,
                                themeProvider: themeProvider,
                              );
                              _scrollToBottom();
                            },
                            onCancelTransaction: () async {
                              await chatProvider
                                  .cancelPendingTransaction(message);
                              _scrollToBottom();
                            },
                          );
                        },
                      ),
          ),
          ChatInputField(
            controller: _inputController,
            isBusy: chatProvider.isTyping,
            onSend: _submitCurrentInput,
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeExperience(BuildContext context) {
    final theme = Theme.of(context);
    final secondaryText = theme.brightness == Brightness.dark
        ? AppTheme.darkTextSecondary
        : AppTheme.lightTextSecondary;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF0E2240),
                AppTheme.primaryNavy,
                Color(0xFF0B3B3A),
              ],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppTheme.secondaryEmerald.withValues(alpha: 0.38),
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.secondaryEmerald,
                    width: 2,
                  ),
                ),
                child: ClipOval(
                  child: Image.asset(
                    AppConstants.appIconAsset,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                "Hello! I'm your AI Financial Assistant.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'I can help you understand your spending, manage budgets, analyze your financial habits, and find opportunities to save money.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Tip: Type "I spent 500 rupees on lunch" to log an expense with confirmation',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.secondaryEmerald,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Suggested Questions',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: secondaryText,
          ),
        ),
        const SizedBox(height: 10),
        ...List.generate(AiChatService.suggestedQuestions.length, (i) {
          final q = AiChatService.suggestedQuestions[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SuggestedQuestionCard(
              question: q,
              icon: _questionIcons[i % _questionIcons.length],
              onTap: () => _submitQuestion(q),
            ),
          );
        }),
      ],
    );
  }
}
