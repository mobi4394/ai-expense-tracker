import 'package:intl/intl.dart';

import 'app_constants.dart';

/// Formats monetary values consistently according to the selected currency.
class CurrencyFormatter {
  CurrencyFormatter._();

  /// Formats an amount, e.g. `PKR 8,000` or `$125.50`.
  static String format(
    double amount, {
    String currencyCode = AppConstants.defaultCurrencyCode,
    bool showSign = false,
  }) {
    final info = AppConstants.currencyByCode(currencyCode);
    final isNegative = amount < 0;
    final absValue = amount.abs();

    final hasFraction = (absValue - absValue.truncateToDouble()).abs() > 0.004;
    final digits = info.decimalDigits > 0
        ? info.decimalDigits
        : (hasFraction ? 2 : 0);

    final numberFormat = NumberFormat.decimalPatternDigits(
      locale: 'en_US',
      decimalDigits: digits,
    );

    final formattedNumber = numberFormat.format(absValue);
    final prefix = _symbolPrefix(info);

    if (isNegative) {
      return '-$prefix$formattedNumber';
    }
    if (showSign && absValue > 0) {
      return '+$prefix$formattedNumber';
    }
    return '$prefix$formattedNumber';
  }

  /// Formats a signed transaction amount (`+PKR 50,000` or `-PKR 1,200`).
  static String formatTransaction(
    double amount, {
    required bool isIncome,
    String currencyCode = AppConstants.defaultCurrencyCode,
  }) {
    final signed = isIncome ? amount.abs() : -amount.abs();
    return format(signed, currencyCode: currencyCode, showSign: true);
  }

  /// Compact representation for tight chart axes, e.g. `8K`, `1.2M`.
  static String formatCompact(
    double amount, {
    String currencyCode = AppConstants.defaultCurrencyCode,
    bool includeSymbol = false,
  }) {
    final absVal = amount.abs();
    final sign = amount < 0 ? '-' : '';
    final info = AppConstants.currencyByCode(currencyCode);
    final prefix = includeSymbol ? _symbolPrefix(info) : '';

    if (absVal >= 1000000) {
      final val = absVal / 1000000;
      return '$sign$prefix${val.toStringAsFixed(val >= 10 ? 0 : 1)}M';
    }
    if (absVal >= 1000) {
      final val = absVal / 1000;
      return '$sign$prefix${val.toStringAsFixed(val >= 10 ? 0 : 1)}K';
    }
    return '$sign$prefix${absVal.toStringAsFixed(0)}';
  }

  static String _symbolPrefix(CurrencyInfo info) {
    // Letter codes like PKR, AED, SAR look cleaner with a trailing space.
    final needsSpace = RegExp(r'^[A-Za-z]+$').hasMatch(info.symbol);
    return needsSpace ? '${info.symbol} ' : info.symbol;
  }
}
