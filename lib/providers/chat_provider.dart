import 'package:flutter/foundation.dart';

import '../models/chat_message_model.dart';
import '../repositories/chat_repository.dart';
import '../services/ai_chat_service.dart';
import '../utils/app_constants.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_helpers.dart';
import 'budget_provider.dart';
import 'theme_provider.dart';
import 'transaction_provider.dart';

/// Reactive state manager for the AI Financial Assistant conversation,
/// local SQLite chat history persistence, and confirmed transaction insertion.
class ChatProvider extends ChangeNotifier {
  ChatProvider({
    ChatRepository? chatRepository,
    AiChatProvider? chatService,
    this.typingDelay = const Duration(milliseconds: 220),
  })  : _chatRepo = chatRepository ?? ChatRepository(),
        _chatService = chatService ?? AiChatService();

  final ChatRepository _chatRepo;
  final AiChatProvider _chatService;
  final Duration typingDelay;

  List<ChatMessageModel> _messages = const [];
  bool _isLoading = false;
  bool _isTyping = false;
  String? _errorMessage;

  List<ChatMessageModel> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;
  bool get isTyping => _isTyping;
  String? get errorMessage => _errorMessage;
  bool get hasMessages => _messages.isNotEmpty;

  Future<void> loadHistory() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _messages = await _chatRepo.getAllMessages();
    } catch (_) {
      _errorMessage = 'Could not load conversation history.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sends a user message, persists both turns to SQLite, and generates an
  /// offline SQLite-backed assistant response.
  Future<void> sendMessage(
    String rawText, {
    String currencyCode = AppConstants.defaultCurrencyCode,
    DateTime? referenceDate,
  }) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty || _isTyping) return;

    _errorMessage = null;

    try {
      final userMessage = await _chatRepo.insertMessage(
        ChatMessageModel(
          sender: ChatSender.user,
          content: trimmed,
          timestamp: referenceDate ?? DateTime.now(),
        ),
      );
      _messages = [..._messages, userMessage];
      _isTyping = true;
      notifyListeners();

      if (typingDelay > Duration.zero) {
        await Future<void>.delayed(typingDelay);
      }

      final response = await _chatService.generateResponse(
        trimmed,
        currencyCode: currencyCode,
        referenceDate: referenceDate,
      );

      final assistantMessage = await _chatRepo.insertMessage(
        ChatMessageModel(
          sender: ChatSender.assistant,
          content: response.replyText,
          timestamp: DateTime.now(),
          intent: response.intent.name,
          pendingTransaction: response.pendingTransaction,
        ),
      );

      _messages = [..._messages, assistantMessage];
    } catch (_) {
      _errorMessage =
          'Something went wrong while analyzing your finances. Please try again.';
    } finally {
      _isTyping = false;
      notifyListeners();
    }
  }

  /// Explicitly confirms a detected transaction proposal, validates it, inserts
  /// it into SQLite via [TransactionProvider], checks budget alerts, and marks
  /// the proposal card as confirmed in local chat history.
  Future<bool> confirmPendingTransaction(
    ChatMessageModel message, {
    required TransactionProvider transactionProvider,
    required BudgetProvider budgetProvider,
    required ThemeProvider themeProvider,
  }) async {
    final proposal = message.pendingTransaction;
    if (proposal == null || !proposal.isPending) return false;

    final validationError = proposal.validate();
    if (validationError != null) {
      _errorMessage = validationError;
      notifyListeners();
      return false;
    }

    _errorMessage = null;
    try {
      final txToInsert = proposal.toTransactionModel();
      final saved = await transactionProvider.addTransaction(txToInsert);

      // Re-evaluate monthly budget thresholds (75/90/100%) for expenses.
      if (saved.isExpense) {
        await budgetProvider.evaluateAlertsForMonth(
          monthKey: DateHelpers.toMonthKey(saved.date),
          transactions: transactionProvider.transactions,
          notificationsEnabled: themeProvider.notificationsEnabled,
          currencyCode: themeProvider.currencyCode,
        );
      }

      final updatedProposal = proposal.copyWith(
        status: ProposalStatus.confirmed,
        savedTransactionId: saved.id,
      );
      final updatedMessage = message.copyWith(
        pendingTransaction: updatedProposal,
      );
      await _chatRepo.updateMessage(updatedMessage);

      final formattedAmt = CurrencyFormatter.format(
        saved.amount,
        currencyCode: themeProvider.currencyCode,
      );
      final ackMessage = await _chatRepo.insertMessage(
        ChatMessageModel(
          sender: ChatSender.assistant,
          content:
              'Transaction saved: ${saved.title} ($formattedAmt • ${saved.category}). Your dashboard and analytics have been updated.',
          timestamp: DateTime.now(),
          intent: 'transactionConfirmed',
        ),
      );

      _messages = _messages
          .map((m) => m.id == updatedMessage.id ? updatedMessage : m)
          .toList()
        ..add(ackMessage);
      notifyListeners();
      return true;
    } catch (_) {
      _errorMessage = 'Failed to save transaction. Please try again.';
      notifyListeners();
      return false;
    }
  }

  /// Explicitly cancels a detected transaction proposal without modifying any
  /// financial records in SQLite.
  Future<void> cancelPendingTransaction(ChatMessageModel message) async {
    final proposal = message.pendingTransaction;
    if (proposal == null || !proposal.isPending) return;

    _errorMessage = null;
    try {
      final updatedMessage = message.copyWith(
        pendingTransaction: proposal.copyWith(status: ProposalStatus.cancelled),
      );
      await _chatRepo.updateMessage(updatedMessage);

      final cancelReply = await _chatRepo.insertMessage(
        ChatMessageModel(
          sender: ChatSender.assistant,
          content:
              'Transaction cancelled. No changes were made to your financial records.',
          timestamp: DateTime.now(),
          intent: 'transactionCancelled',
        ),
      );

      _messages = _messages
          .map((m) => m.id == updatedMessage.id ? updatedMessage : m)
          .toList()
        ..add(cancelReply);
      notifyListeners();
    } catch (_) {
      _errorMessage = 'Could not cancel transaction proposal.';
      notifyListeners();
    }
  }

  /// Clears ONLY the local chat conversation while preserving all transactions and budgets.
  Future<void> clearConversation() async {
    try {
      await _chatRepo.clearHistory();
      _messages = const [];
      _errorMessage = null;
      notifyListeners();
    } catch (_) {
      _errorMessage = 'Could not clear chat history.';
      notifyListeners();
    }
  }

  void dismissError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }
}
