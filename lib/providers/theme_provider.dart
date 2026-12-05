import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_constants.dart';

/// Persists and broadcasts user preferences: theme mode, currency, and notifications.
class ThemeProvider extends ChangeNotifier {
  ThemeProvider({SharedPreferences? prefs}) {
    _prefs = prefs;
  }

  SharedPreferences? _prefs;
  ThemeMode _themeMode = ThemeMode.light;
  String _currencyCode = AppConstants.defaultCurrencyCode;
  bool _notificationsEnabled = true;
  bool _isLoaded = false;

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  String get currencyCode => _currencyCode;
  CurrencyInfo get currencyInfo => AppConstants.currencyByCode(_currencyCode);
  bool get notificationsEnabled => _notificationsEnabled;
  bool get isLoaded => _isLoaded;

  Future<void> loadPreferences() async {
    _prefs ??= await SharedPreferences.getInstance();

    final savedTheme = _prefs?.getString(AppConstants.prefThemeMode);
    if (savedTheme == 'dark') {
      _themeMode = ThemeMode.dark;
    } else {
      _themeMode = ThemeMode.light;
    }

    final savedCurrency = _prefs?.getString(AppConstants.prefCurrencyCode);
    if (savedCurrency != null &&
        AppConstants.supportedCurrencies.any((c) => c.code == savedCurrency)) {
      _currencyCode = savedCurrency;
    } else {
      _currencyCode = AppConstants.defaultCurrencyCode;
    }

    _notificationsEnabled =
        _prefs?.getBool(AppConstants.prefNotificationsEnabled) ?? true;
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> setDarkMode(bool enabled) async {
    final target = enabled ? ThemeMode.dark : ThemeMode.light;
    if (_themeMode == target) return;
    _themeMode = target;
    notifyListeners();

    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setString(
      AppConstants.prefThemeMode,
      enabled ? 'dark' : 'light',
    );
  }

  Future<void> toggleTheme() => setDarkMode(!isDarkMode);

  Future<void> setCurrency(String code) async {
    if (_currencyCode == code) return;
    if (!AppConstants.supportedCurrencies.any((c) => c.code == code)) return;

    _currencyCode = code;
    notifyListeners();

    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setString(AppConstants.prefCurrencyCode, code);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    if (_notificationsEnabled == enabled) return;
    _notificationsEnabled = enabled;
    notifyListeners();

    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setBool(AppConstants.prefNotificationsEnabled, enabled);
  }
}
