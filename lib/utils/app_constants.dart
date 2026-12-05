import 'package:flutter/material.dart';

/// Application-wide constants, supported currencies, and default categories.
class AppConstants {
  AppConstants._();

  static const String appName = 'AI Expense Tracker';
  static const String appSubtitle = 'Smart Personal Finance Management';
  static const String appTagline = 'Track. Analyze. Save.';
  static const String appVersion = '1.1.0';
  static const String appLogoAsset = 'assets/images/app_logo.png';
  static const String appIconAsset = 'assets/images/app_launcher_icon.png';
  static const String databaseName = 'ai_expense_tracker.db';
  static const int databaseVersion = 2;

  // Transaction type string identifiers stored in SQLite.
  static const String typeExpense = 'expense';
  static const String typeIncome = 'income';

  // SharedPreferences keys.
  static const String prefThemeMode = 'theme_mode';
  static const String prefCurrencyCode = 'currency_code';
  static const String prefNotificationsEnabled = 'notifications_enabled';
  static const String prefSentBudgetAlerts = 'sent_budget_alerts';

  // Default currency.
  static const String defaultCurrencyCode = 'PKR';

  // Budget alert thresholds (percentage integers).
  static const List<int> budgetAlertThresholds = [75, 90, 100];

  /// Supported currencies with display metadata.
  static const List<CurrencyInfo> supportedCurrencies = [
    CurrencyInfo(code: 'PKR', symbol: 'PKR', name: 'Pakistani Rupee', decimalDigits: 0),
    CurrencyInfo(code: 'USD', symbol: '\$', name: 'US Dollar', decimalDigits: 2),
    CurrencyInfo(code: 'EUR', symbol: '€', name: 'Euro', decimalDigits: 2),
    CurrencyInfo(code: 'GBP', symbol: '£', name: 'British Pound', decimalDigits: 2),
    CurrencyInfo(code: 'AED', symbol: 'AED', name: 'UAE Dirham', decimalDigits: 2),
    CurrencyInfo(code: 'SAR', symbol: 'SAR', name: 'Saudi Riyal', decimalDigits: 2),
    CurrencyInfo(code: 'INR', symbol: '₹', name: 'Indian Rupee', decimalDigits: 0),
    CurrencyInfo(code: 'CAD', symbol: 'CA\$', name: 'Canadian Dollar', decimalDigits: 2),
  ];

  static CurrencyInfo currencyByCode(String code) {
    return supportedCurrencies.firstWhere(
      (c) => c.code == code,
      orElse: () => supportedCurrencies.first,
    );
  }

  /// Default expense categories seeded on first database creation.
  static const List<DefaultCategorySeed> defaultExpenseCategories = [
    DefaultCategorySeed(name: 'Food & Groceries', type: typeExpense, icon: 'restaurant'),
    DefaultCategorySeed(name: 'Transport', type: typeExpense, icon: 'directions_car'),
    DefaultCategorySeed(name: 'Shopping', type: typeExpense, icon: 'shopping_bag'),
    DefaultCategorySeed(name: 'Bills & Utilities', type: typeExpense, icon: 'receipt_long'),
    DefaultCategorySeed(name: 'Education', type: typeExpense, icon: 'school'),
    DefaultCategorySeed(name: 'Entertainment', type: typeExpense, icon: 'movie'),
    DefaultCategorySeed(name: 'Health', type: typeExpense, icon: 'medical_services'),
    DefaultCategorySeed(name: 'Rent', type: typeExpense, icon: 'home'),
    DefaultCategorySeed(name: 'Personal Care', type: typeExpense, icon: 'spa'),
    DefaultCategorySeed(name: 'Other', type: typeExpense, icon: 'category'),
  ];

  /// Default income categories seeded on first database creation.
  static const List<DefaultCategorySeed> defaultIncomeCategories = [
    DefaultCategorySeed(name: 'Salary', type: typeIncome, icon: 'payments'),
    DefaultCategorySeed(name: 'Freelancing', type: typeIncome, icon: 'laptop_mac'),
    DefaultCategorySeed(name: 'Business', type: typeIncome, icon: 'storefront'),
    DefaultCategorySeed(name: 'Gift', type: typeIncome, icon: 'card_giftcard'),
    DefaultCategorySeed(name: 'Other Income', type: typeIncome, icon: 'account_balance_wallet'),
  ];

  static List<DefaultCategorySeed> get allDefaultCategories => [
        ...defaultExpenseCategories,
        ...defaultIncomeCategories,
      ];

  /// Maps stored icon keys to Material icons.
  static IconData iconForKey(String? key) {
    switch (key) {
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'directions_car':
        return Icons.directions_car_rounded;
      case 'shopping_bag':
        return Icons.shopping_bag_rounded;
      case 'receipt_long':
        return Icons.receipt_long_rounded;
      case 'school':
        return Icons.school_rounded;
      case 'movie':
        return Icons.movie_rounded;
      case 'medical_services':
        return Icons.medical_services_rounded;
      case 'home':
        return Icons.home_rounded;
      case 'spa':
        return Icons.spa_rounded;
      case 'payments':
        return Icons.payments_rounded;
      case 'laptop_mac':
        return Icons.laptop_mac_rounded;
      case 'storefront':
        return Icons.storefront_rounded;
      case 'card_giftcard':
        return Icons.card_giftcard_rounded;
      case 'account_balance_wallet':
        return Icons.account_balance_wallet_rounded;
      case 'savings':
        return Icons.savings_rounded;
      case 'flight':
        return Icons.flight_rounded;
      case 'pets':
        return Icons.pets_rounded;
      case 'fitness_center':
        return Icons.fitness_center_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  /// Resolves an icon directly from a category name if icon key is unavailable.
  static IconData iconForCategory(String categoryName, {String? iconKey}) {
    if (iconKey != null && iconKey.isNotEmpty) {
      return iconForKey(iconKey);
    }
    for (final seed in allDefaultCategories) {
      if (seed.name.toLowerCase() == categoryName.toLowerCase()) {
        return iconForKey(seed.icon);
      }
    }
    return Icons.category_rounded;
  }

  /// Consistent, visually distinct chart & badge palette per category.
  static Color colorForCategory(String categoryName) {
    switch (categoryName.toLowerCase()) {
      case 'food & groceries':
        return const Color(0xFFEA580C);
      case 'transport':
        return const Color(0xFF2563EB);
      case 'shopping':
        return const Color(0xFF9333EA);
      case 'bills & utilities':
        return const Color(0xFFD97706);
      case 'education':
        return const Color(0xFF0891B2);
      case 'entertainment':
        return const Color(0xFFDB2777);
      case 'health':
        return const Color(0xFFDC2626);
      case 'rent':
        return const Color(0xFF4F46E5);
      case 'personal care':
        return const Color(0xFF0D9488);
      case 'other':
        return const Color(0xFF64748B);
      case 'salary':
        return const Color(0xFF10B981);
      case 'freelancing':
        return const Color(0xFF059669);
      case 'business':
        return const Color(0xFF16A34A);
      case 'gift':
        return const Color(0xFF84CC16);
      case 'other income':
        return const Color(0xFF14B8A6);
      default:
        // Deterministic fallback color for custom user categories.
        const palette = [
          Color(0xFF6366F1),
          Color(0xFFEC4899),
          Color(0xFF0EA5E9),
          Color(0xFFF59E0B),
          Color(0xFF10B981),
          Color(0xFF8B5CF6),
        ];
        final hash = categoryName.codeUnits.fold<int>(0, (a, b) => a + b);
        return palette[hash % palette.length];
    }
  }
}

class CurrencyInfo {
  const CurrencyInfo({
    required this.code,
    required this.symbol,
    required this.name,
    required this.decimalDigits,
  });

  final String code;
  final String symbol;
  final String name;
  final int decimalDigits;
}

class DefaultCategorySeed {
  const DefaultCategorySeed({
    required this.name,
    required this.type,
    required this.icon,
  });

  final String name;
  final String type;
  final String icon;
}
