import 'dart:convert';

import '../utils/app_constants.dart';
import 'transaction_model.dart';

enum ChatSender {
  user,
  assistant,
}

enum ProposalStatus {
  pending,
  confirmed,
  cancelled,
}

/// Structured transaction detected from natural language that requires
/// explicit user confirmation before writing to SQLite.
class PendingTransactionProposal {
  const PendingTransactionProposal({
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    required this.date,
    this.note,
    this.status = ProposalStatus.pending,
    this.savedTransactionId,
  });

  final String title;
  final double amount;
  final String type; // 'expense' or 'income'
  final String category;
  final DateTime date;
  final String? note;
  final ProposalStatus status;
  final int? savedTransactionId;

  bool get isIncome => type == AppConstants.typeIncome;
  bool get isExpense => type == AppConstants.typeExpense;
  bool get isPending => status == ProposalStatus.pending;

  PendingTransactionProposal copyWith({
    String? title,
    double? amount,
    String? type,
    String? category,
    DateTime? date,
    String? note,
    ProposalStatus? status,
    int? savedTransactionId,
  }) {
    return PendingTransactionProposal(
      title: title ?? this.title,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      category: category ?? this.category,
      date: date ?? this.date,
      note: note ?? this.note,
      status: status ?? this.status,
      savedTransactionId: savedTransactionId ?? this.savedTransactionId,
    );
  }

  /// Validates the proposed transaction using the same strict rules as [TransactionModel].
  String? validate() {
    return toTransactionModel().validate();
  }

  TransactionModel toTransactionModel() {
    return TransactionModel(
      title: title.trim(),
      amount: amount,
      type: type,
      category: category.trim(),
      date: date,
      note: (note != null && note!.trim().isNotEmpty) ? note!.trim() : null,
      createdAt: DateTime.now(),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'title': title,
      'amount': amount,
      'type': type,
      'category': category,
      'date': date.toIso8601String(),
      'note': note,
      'status': status.name,
      'saved_transaction_id': savedTransactionId,
    };
  }

  factory PendingTransactionProposal.fromJson(Map<String, Object?> json) {
    final statusStr = json['status'] as String? ?? ProposalStatus.pending.name;
    final parsedStatus = ProposalStatus.values.firstWhere(
      (s) => s.name == statusStr,
      orElse: () => ProposalStatus.pending,
    );
    final rawDate = json['date'] as String?;
    return PendingTransactionProposal(
      title: (json['title'] as String? ?? '').trim(),
      amount: (json['amount'] as num? ?? 0).toDouble(),
      type: json['type'] as String? ?? AppConstants.typeExpense,
      category: (json['category'] as String? ?? 'Other').trim(),
      date: rawDate != null ? DateTime.parse(rawDate) : DateTime.now(),
      note: json['note'] as String?,
      status: parsedStatus,
      savedTransactionId: json['saved_transaction_id'] as int?,
    );
  }
}

/// Persisted message exchanged between the user and the AI Financial Assistant.
class ChatMessageModel {
  const ChatMessageModel({
    this.id,
    required this.sender,
    required this.content,
    required this.timestamp,
    this.intent,
    this.pendingTransaction,
  });

  final int? id;
  final ChatSender sender;
  final String content;
  final DateTime timestamp;
  final String? intent;
  final PendingTransactionProposal? pendingTransaction;

  bool get isUser => sender == ChatSender.user;
  bool get isAssistant => sender == ChatSender.assistant;

  ChatMessageModel copyWith({
    int? id,
    ChatSender? sender,
    String? content,
    DateTime? timestamp,
    String? intent,
    PendingTransactionProposal? pendingTransaction,
    bool clearPendingTransaction = false,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      sender: sender ?? this.sender,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      intent: intent ?? this.intent,
      pendingTransaction: clearPendingTransaction
          ? null
          : (pendingTransaction ?? this.pendingTransaction),
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'sender': sender.name,
      'content': content,
      'timestamp': timestamp.toIso8601String(),
      'intent': intent,
      'pending_transaction_json': pendingTransaction == null
          ? null
          : jsonEncode(pendingTransaction!.toJson()),
    };
  }

  factory ChatMessageModel.fromMap(Map<String, Object?> map) {
    final senderStr = map['sender'] as String? ?? ChatSender.assistant.name;
    final parsedSender = senderStr == ChatSender.user.name
        ? ChatSender.user
        : ChatSender.assistant;
    final rawTime = map['timestamp'] as String?;
    final rawProposal = map['pending_transaction_json'] as String?;

    PendingTransactionProposal? proposal;
    if (rawProposal != null && rawProposal.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProposal);
        if (decoded is Map<String, dynamic>) {
          proposal = PendingTransactionProposal.fromJson(decoded);
        }
      } catch (_) {
        proposal = null;
      }
    }

    return ChatMessageModel(
      id: map['id'] as int?,
      sender: parsedSender,
      content: map['content'] as String? ?? '',
      timestamp: rawTime != null ? DateTime.parse(rawTime) : DateTime.now(),
      intent: map['intent'] as String?,
      pendingTransaction: proposal,
    );
  }
}
