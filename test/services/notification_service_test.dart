import 'package:ai_expense_tracker/models/budget_model.dart';
import 'package:ai_expense_tracker/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotificationDispatcher implements LocalNotificationDispatcher {
  final List<Map<String, Object?>> sent = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    sent.add({
      'id': id,
      'title': title,
      'body': body,
      'payload': payload,
    });
  }
}

void main() {
  group('NotificationService (Budget Threshold Alerts)', () {
    late _FakeNotificationDispatcher dispatcher;
    late NotificationService service;

    final foodBudget = BudgetModel(
      id: 1,
      category: 'Food & Groceries',
      amount: 10000,
      month: '2026-11',
      createdAt: DateTime(2026, 11, 1),
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      dispatcher = _FakeNotificationDispatcher();
      service = NotificationService(dispatcher: dispatcher, prefs: prefs);
      await service.initialize();
    });

    test('does not notify below 75% utilization', () async {
      final triggered = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 7400)],
        notificationsEnabled: true,
      );
      expect(triggered, isEmpty);
      expect(dispatcher.sent, isEmpty);
    });

    test('triggers once per threshold (75%, 90%, 100%) without duplicates',
        () async {
      // 75% reached.
      final first = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 7500)],
        notificationsEnabled: true,
      );
      expect(first, hasLength(1));
      expect(dispatcher.sent.last['title'], contains('75%'));

      // Duplicate check at 80% should NOT re-notify 75%.
      final duplicate = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 8000)],
        notificationsEnabled: true,
      );
      expect(duplicate, isEmpty);
      expect(dispatcher.sent, hasLength(1));

      // 90% reached -> triggers new alert.
      final at90 = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 9200)],
        notificationsEnabled: true,
      );
      expect(at90, hasLength(1));
      expect(dispatcher.sent.last['title'], contains('90%'));

      // 100% reached -> triggers exceeded alert.
      final at100 = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 10500)],
        notificationsEnabled: true,
      );
      expect(at100, hasLength(1));
      expect(dispatcher.sent.last['title'], contains('Exceeded'));

      // Re-checking at 120% should NOT duplicate 100% alert.
      final repeat100 = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 12000)],
        notificationsEnabled: true,
      );
      expect(repeat100, isEmpty);
      expect(dispatcher.sent, hasLength(3));
    });

    test('suppresses all notifications when user disables notifications',
        () async {
      final triggered = await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 12000)],
        notificationsEnabled: false,
      );
      expect(triggered, isEmpty);
      expect(dispatcher.sent, isEmpty);
    });

    test('allows re-notification after resetting alerts for edited budget',
        () async {
      await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 8000)],
        notificationsEnabled: true,
      );
      expect(dispatcher.sent, hasLength(1));

      await service.resetAlertsForBudget(foodBudget);

      await service.checkAndNotifyBudgetThresholds(
        budgets: [BudgetProgress(budget: foodBudget, spent: 8000)],
        notificationsEnabled: true,
      );
      expect(dispatcher.sent, hasLength(2));
    });
  });
}
