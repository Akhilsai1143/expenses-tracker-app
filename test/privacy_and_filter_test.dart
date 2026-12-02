import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/privacy_service.dart';
import 'package:expense_tracker/utils/currency_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PrivacyService & Masked Formatting Tests', () {
    test('CurrencyHelper.formatMasked masks when hide is true', () {
      expect(CurrencyHelper.formatMasked(12500.5, hide: true), '••••••');
      expect(CurrencyHelper.formatMasked(12500.5, hide: true, compact: true), '••••••');
      expect(CurrencyHelper.formatMasked(12500.5, hide: false), contains('12,500.50'));
    });

    test('PrivacyService toggles and notifies listeners consistently', () async {
      await PrivacyService.instance.setHideBalances(false);
      expect(PrivacyService.instance.isHidden, isFalse);

      await PrivacyService.instance.toggleHideBalances();
      expect(PrivacyService.instance.isHidden, isTrue);

      await PrivacyService.instance.setHideBalances(false);
      expect(PrivacyService.instance.isHidden, isFalse);
    });
  });

  group('Transaction Date Filter & Search Query Tests', () {
    test('Filters by date range and matches category/amount search', () async {
      await DatabaseService.instance.clearAllData();

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Morning Coffee',
          category: 'Food & Dining',
          amount: 220,
          type: 'expense',
          date: DateTime(2026, 11, 5, 9, 0),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Metro Card',
          category: 'Transportation',
          amount: 500,
          type: 'expense',
          date: DateTime(2026, 11, 20, 10, 0),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final rangeMatches = await DatabaseService.instance.getFilteredTransactions(
        startDate: DateTime(2026, 11, 15),
        endDate: DateTime(2026, 11, 25, 23, 59, 59),
      );
      expect(rangeMatches.length, 1);
      expect(rangeMatches.first.title, 'Metro Card');

      final categoryMatches = await DatabaseService.instance.getFilteredTransactions(
        query: 'Transportation',
      );
      expect(categoryMatches.length, 1);
      expect(categoryMatches.first.amount, 500);

      final amountMatches = await DatabaseService.instance.getFilteredTransactions(
        query: '220',
      );
      expect(amountMatches.length, 1);
      expect(amountMatches.first.title, 'Morning Coffee');
    });
  });
}
