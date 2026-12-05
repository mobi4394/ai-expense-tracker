import '../utils/app_constants.dart';

/// Immutable domain model representing an income or expense transaction.
class TransactionModel {
  const TransactionModel({
    this.id,
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    required this.date,
    this.note,
    required this.createdAt,
  });

  final int? id;
  final String title;
  final double amount;
  final String type; // 'income' or 'expense'
  final String category;
  final DateTime date;
  final String? note;
  final DateTime createdAt;

  bool get isIncome => type == AppConstants.typeIncome;
  bool get isExpense => type == AppConstants.typeExpense;

  TransactionModel copyWith({
    int? id,
    String? title,
    double? amount,
    String? type,
    String? category,
    DateTime? date,
    String? note,
    bool clearNote = false,
    DateTime? createdAt,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      category: category ?? this.category,
      date: date ?? this.date,
      note: clearNote ? null : (note ?? this.note),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title.trim(),
      'amount': amount,
      'type': type,
      'category': category.trim(),
      'date': date.toIso8601String(),
      'note': (note != null && note!.trim().isNotEmpty) ? note!.trim() : null,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory TransactionModel.fromMap(Map<String, Object?> map) {
    final rawDate = map['date'] as String?;
    final rawCreatedAt = map['created_at'] as String?;
    return TransactionModel(
      id: map['id'] as int?,
      title: (map['title'] as String? ?? '').trim(),
      amount: (map['amount'] as num? ?? 0).toDouble(),
      type: (map['type'] as String? ?? AppConstants.typeExpense),
      category: (map['category'] as String? ?? 'Other').trim(),
      date: rawDate != null ? DateTime.parse(rawDate) : DateTime.now(),
      note: map['note'] as String?,
      createdAt: rawCreatedAt != null
          ? DateTime.parse(rawCreatedAt)
          : DateTime.now(),
    );
  }

  /// Validates business rules prior to persistence.
  String? validate() {
    if (title.trim().isEmpty) {
      return 'Transaction title cannot be empty.';
    }
    if (amount.isNaN || amount.isInfinite || amount <= 0) {
      return 'Amount must be greater than zero.';
    }
    if (type != AppConstants.typeExpense && type != AppConstants.typeIncome) {
      return 'Invalid transaction type.';
    }
    if (category.trim().isEmpty) {
      return 'Please select a category.';
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TransactionModel &&
        other.id == id &&
        other.title == title &&
        other.amount == amount &&
        other.type == type &&
        other.category == category &&
        other.date == date &&
        other.note == note &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        title,
        amount,
        type,
        category,
        date,
        note,
        createdAt,
      );
}
