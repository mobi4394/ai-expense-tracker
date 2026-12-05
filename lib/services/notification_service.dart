import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/budget_model.dart';
import '../utils/app_constants.dart';
import '../utils/currency_formatter.dart';

/// Abstraction over platform notification display to support clean unit testing.
abstract class LocalNotificationDispatcher {
  Future<void> initialize();
  Future<bool> requestPermission();
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  });
}

/// Concrete dispatcher backed by `flutter_local_notifications`.
class FlutterLocalNotificationDispatcher implements LocalNotificationDispatcher {
  FlutterLocalNotificationDispatcher({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const String _channelId = 'budget_threshold_alerts';
  static const String _channelName = 'Budget Alerts';
  static const String _channelDescription =
      'Alerts when monthly spending reaches 75%, 90%, or 100% of a budget.';

  @override
  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android) {
      _initialized = true;
      return;
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);

    try {
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      // Non-fatal on unsupported hosts (e.g. unit/widget test VM).
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      return granted ?? true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    if (!_initialized) {
      await initialize();
    }

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const details = NotificationDetails(android: androidDetails);

    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
    } catch (_) {
      // Gracefully ignore platform channel unavailability in headless tests.
    }
  }
}

/// Manages local budget threshold alerts (75%, 90%, 100%) and guarantees that
/// the same threshold for a budget and month is never notified twice.
class NotificationService {
  NotificationService({
    LocalNotificationDispatcher? dispatcher,
    SharedPreferences? prefs,
  }) : _dispatcher = dispatcher ?? FlutterLocalNotificationDispatcher() {
    _prefs = prefs;
  }

  final LocalNotificationDispatcher _dispatcher;
  SharedPreferences? _prefs;

  Future<void> initialize() async {
    await _dispatcher.initialize();
    _prefs ??= await SharedPreferences.getInstance();
  }

  Future<bool> requestPermission() async {
    return _dispatcher.requestPermission();
  }

  /// Evaluates each [BudgetProgress] item against 75%, 90%, and 100% thresholds.
  ///
  /// Returns the list of newly triggered alert keys (for diagnostics/tests).
  Future<List<String>> checkAndNotifyBudgetThresholds({
    required List<BudgetProgress> budgets,
    required bool notificationsEnabled,
    String currencyCode = AppConstants.defaultCurrencyCode,
  }) async {
    if (!notificationsEnabled || budgets.isEmpty) {
      return const [];
    }

    _prefs ??= await SharedPreferences.getInstance();
    final sentKeys =
        (_prefs?.getStringList(AppConstants.prefSentBudgetAlerts) ?? const [])
            .toSet();
    final newlyTriggered = <String>[];

    for (final progress in budgets) {
      final highestThreshold = progress.highestTriggeredThreshold;
      if (highestThreshold == null) continue;

      final alertKey = _buildAlertKey(
        budgetKey: progress.budget.logicalKey,
        month: progress.budget.month,
        threshold: highestThreshold,
      );

      if (sentKeys.contains(alertKey)) {
        continue;
      }

      // Mark lower thresholds as covered so jumping straight from 40% to 100%
      // emits only the highest applicable alert without spamming 75% and 90%.
      for (final threshold in AppConstants.budgetAlertThresholds) {
        if (threshold <= highestThreshold) {
          sentKeys.add(
            _buildAlertKey(
              budgetKey: progress.budget.logicalKey,
              month: progress.budget.month,
              threshold: threshold,
            ),
          );
        }
      }

      final spentStr = CurrencyFormatter.format(
        progress.spent,
        currencyCode: currencyCode,
      );
      final limitStr = CurrencyFormatter.format(
        progress.budget.amount,
        currencyCode: currencyCode,
      );
      final label = progress.budget.displayName;

      final String title;
      final String body;
      if (highestThreshold >= 100) {
        title = 'Budget Exceeded: $label';
        body =
            'You have reached ${progress.percentage.toStringAsFixed(0)}% ($spentStr of $limitStr).';
      } else if (highestThreshold >= 90) {
        title = 'Budget Critical (90%): $label';
        body =
            'Spending is at $spentStr of $limitStr (${progress.percentage.toStringAsFixed(0)}%).';
      } else {
        title = 'Budget Warning (75%): $label';
        body =
            'You have used $spentStr of your $limitStr budget (${progress.percentage.toStringAsFixed(0)}%).';
      }

      await _dispatcher.show(
        id: alertKey.hashCode & 0x7FFFFFFF,
        title: title,
        body: body,
        payload: alertKey,
      );
      newlyTriggered.add(alertKey);
    }

    if (newlyTriggered.isNotEmpty) {
      await _prefs?.setStringList(
        AppConstants.prefSentBudgetAlerts,
        sentKeys.toList(),
      );
    }

    return newlyTriggered;
  }

  /// Clears stored deduplication keys (called when user clears all app data
  /// or significantly edits/recreates a budget).
  Future<void> clearAlertHistory() async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.remove(AppConstants.prefSentBudgetAlerts);
  }

  /// Resets alert keys for a specific budget scope & month when its limit changes.
  Future<void> resetAlertsForBudget(BudgetModel budget) async {
    _prefs ??= await SharedPreferences.getInstance();
    final sentKeys =
        (_prefs?.getStringList(AppConstants.prefSentBudgetAlerts) ?? const [])
            .toList();
    final prefix = '${budget.logicalKey}|${budget.month}|';
    final updated = sentKeys.where((k) => !k.startsWith(prefix)).toList();
    await _prefs?.setStringList(AppConstants.prefSentBudgetAlerts, updated);
  }

  static String _buildAlertKey({
    required String budgetKey,
    required String month,
    required int threshold,
  }) {
    return '$budgetKey|$month|$threshold';
  }
}
