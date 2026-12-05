import 'package:ai_expense_tracker/services/ai_categorizer.dart';
import 'package:ai_expense_tracker/utils/app_constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AiCategorizer (Offline Rule-Based Engine)', () {
    late AiCategorizer categorizer;

    setUp(() {
      categorizer = AiCategorizer();
    });

    test('categorizes specification examples accurately', () {
      final grocery = categorizer.suggestCategory(
        'Bought groceries from supermarket',
        transactionType: AppConstants.typeExpense,
      );
      expect(grocery.category, 'Food & Groceries');
      expect(grocery.isFallback, isFalse);
      expect(grocery.confidence, greaterThan(0.6));

      final uber = categorizer.suggestCategory(
        'Uber ride to university',
        transactionType: AppConstants.typeExpense,
      );
      expect(uber.category, 'Transport');
      expect(uber.isFallback, isFalse);

      final bill = categorizer.suggestCategory(
        'Electricity bill payment',
        transactionType: AppConstants.typeExpense,
      );
      expect(bill.category, 'Bills & Utilities');
      expect(bill.isFallback, isFalse);

      final shoes = categorizer.suggestCategory(
        'Purchased new shoes',
        transactionType: AppConstants.typeExpense,
      );
      expect(shoes.category, 'Shopping');
      expect(shoes.isFallback, isFalse);

      final salary = categorizer.suggestCategory(
        'Received monthly salary',
        transactionType: AppConstants.typeIncome,
      );
      expect(salary.category, 'Salary');
      expect(salary.isFallback, isFalse);
    });

    test('performs case-insensitive matching', () {
      final res = categorizer.suggestCategory(
        'ELECTRICITY BILL FROM LESCO',
        transactionType: AppConstants.typeExpense,
      );
      expect(res.category, 'Bills & Utilities');
      expect(res.isFallback, isFalse);
    });

    test('increases confidence when multiple keywords match', () {
      final single = categorizer.suggestCategory(
        'coffee',
        transactionType: AppConstants.typeExpense,
      );
      final multiple = categorizer.suggestCategory(
        'coffee and breakfast lunch at restaurant',
        transactionType: AppConstants.typeExpense,
      );

      expect(single.category, 'Food & Groceries');
      expect(multiple.category, 'Food & Groceries');
      expect(multiple.confidence, greaterThan(single.confidence));
      expect(multiple.matchedKeywords.length, greaterThanOrEqualTo(3));
    });

    test('returns fallback category when no rule matches', () {
      final expenseFallback = categorizer.suggestCategory(
        'zxqv random miscellaneous item',
        transactionType: AppConstants.typeExpense,
      );
      expect(expenseFallback.category, 'Other');
      expect(expenseFallback.isFallback, isTrue);

      final incomeFallback = categorizer.suggestCategory(
        'zxqv unexpected credit',
        transactionType: AppConstants.typeIncome,
      );
      expect(incomeFallback.category, 'Other Income');
      expect(incomeFallback.isFallback, isTrue);
    });

    test('respects manual category corrections', () {
      categorizer.recordManualCorrection(
        description: 'Monthly gym membership',
        suggestedCategory: 'Health',
        chosenCategory: 'Personal Care',
        transactionType: AppConstants.typeExpense,
      );

      final suggestion = categorizer.suggestCategory(
        'Monthly gym membership',
        transactionType: AppConstants.typeExpense,
      );
      expect(suggestion.category, 'Personal Care');
      expect(suggestion.isFallback, isFalse);
      expect(suggestion.confidence, greaterThanOrEqualTo(0.9));
    });
  });
}
