import '../utils/app_constants.dart';

/// Immutable domain model for expense and income categories.
class CategoryModel {
  const CategoryModel({
    this.id,
    required this.name,
    required this.type,
    this.icon,
    this.isDefault = false,
  });

  final int? id;
  final String name;
  final String type; // 'expense' or 'income'
  final String? icon;
  final bool isDefault;

  bool get isIncome => type == AppConstants.typeIncome;
  bool get isExpense => type == AppConstants.typeExpense;

  CategoryModel copyWith({
    int? id,
    String? name,
    String? type,
    String? icon,
    bool? isDefault,
  }) {
    return CategoryModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      icon: icon ?? this.icon,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name.trim(),
      'type': type,
      'icon': icon,
      'is_default': isDefault ? 1 : 0,
    };
  }

  factory CategoryModel.fromMap(Map<String, Object?> map) {
    return CategoryModel(
      id: map['id'] as int?,
      name: (map['name'] as String? ?? '').trim(),
      type: map['type'] as String? ?? AppConstants.typeExpense,
      icon: map['icon'] as String?,
      isDefault: (map['is_default'] as int? ?? 0) == 1,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CategoryModel &&
        other.id == id &&
        other.name == name &&
        other.type == type &&
        other.icon == icon &&
        other.isDefault == isDefault;
  }

  @override
  int get hashCode => Object.hash(id, name, type, icon, isDefault);
}
