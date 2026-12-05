/// Immutable domain model for monthly category or overall spending budgets.
class BudgetModel {
  const BudgetModel({
    this.id,
    this.category,
    required this.amount,
    required this.month,
    required this.createdAt,
  });

  final int? id;

  /// Null or empty string indicates an overall monthly spending limit.
  final String? category;

  final double amount;

  /// Storage month key in `YYYY-MM` format.
  final String month;

  final DateTime createdAt;

  bool get isOverall => category == null || category!.trim().isEmpty;

  String get displayName => isOverall ? 'Overall Monthly Budget' : category!.trim();

  /// Stable logical key for deduplicating threshold alerts per budget & month.
  String get logicalKey =>
      isOverall ? '__overall__' : category!.trim().toLowerCase();

  BudgetModel copyWith({
    int? id,
    String? category,
    bool clearCategory = false,
    double? amount,
    String? month,
    DateTime? createdAt,
  }) {
    return BudgetModel(
      id: id ?? this.id,
      category: clearCategory ? null : (category ?? this.category),
      amount: amount ?? this.amount,
      month: month ?? this.month,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'category': isOverall ? null : category!.trim(),
      'amount': amount,
      'month': month,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory BudgetModel.fromMap(Map<String, Object?> map) {
    final rawCreatedAt = map['created_at'] as String?;
    final rawCategory = map['category'] as String?;
    return BudgetModel(
      id: map['id'] as int?,
      category: (rawCategory != null && rawCategory.trim().isNotEmpty)
          ? rawCategory.trim()
          : null,
      amount: (map['amount'] as num? ?? 0).toDouble(),
      month: map['month'] as String? ?? '',
      createdAt: rawCreatedAt != null
          ? DateTime.parse(rawCreatedAt)
          : DateTime.now(),
    );
  }

  String? validate() {
    if (amount.isNaN || amount.isInfinite || amount <= 0) {
      return 'Budget amount must be greater than zero.';
    }
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(month)) {
      return 'Budget month must be in YYYY-MM format.';
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BudgetModel &&
        other.id == id &&
        other.category == category &&
        other.amount == amount &&
        other.month == month &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, category, amount, month, createdAt);
}

/// Utilization status tier for a budget.
enum BudgetStatus {
  healthy,
  warning75,
  warning90,
  exceeded,
}

/// Calculated progress state combining a [BudgetModel] with actual spending.
class BudgetProgress {
  const BudgetProgress({
    required this.budget,
    required this.spent,
  });

  final BudgetModel budget;
  final double spent;

  /// Remaining Budget = Budget Amount - Actual Spending (can be negative when exceeded).
  double get remaining => budget.amount - spent;

  /// Raw utilization ratio (e.g. 0.75 for 75%, 1.2 for 120%).
  double get ratio => budget.amount > 0 ? (spent / budget.amount) : 0.0;

  /// Clamped 0..1 progress bar value.
  double get clampedRatio => ratio.clamp(0.0, 1.0);

  /// Percentage utilized (e.g. 82.5).
  double get percentage => ratio * 100.0;

  bool get isExceeded => spent >= budget.amount && budget.amount > 0;

  double get exceededAmount => isExceeded ? (spent - budget.amount) : 0.0;

  BudgetStatus get status {
    if (percentage >= 100) return BudgetStatus.exceeded;
    if (percentage >= 90) return BudgetStatus.warning90;
    if (percentage >= 75) return BudgetStatus.warning75;
    return BudgetStatus.healthy;
  }

  /// Highest reached alert threshold among 75, 90, 100 (or null if < 75%).
  int? get highestTriggeredThreshold {
    if (percentage >= 100) return 100;
    if (percentage >= 90) return 90;
    if (percentage >= 75) return 75;
    return null;
  }
}
