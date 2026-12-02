import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/services/category_classifier.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/sms_detector_service.dart';
import 'package:expense_tracker/services/sms_parser.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseService.instance.clearAllData();
  });

  group('Automatic Merchant Category Learning Tests', () {
    test('1, 2, 3, 4 & 5. Unknown merchant defaults to Other Expenses, rule is saved on correction, and future amounts auto-categorize as Groceries', () async {
      const sms1 = 'Rs. 200.00 debited from A/C XX1234 to VPA ramesh.veg@upi on 01-Dec-26 (UPI Ref no 100011112222).';
      final first = await SmsDetectorService.instance.processAndSaveSms(
        body: sms1,
        sender: 'VM-HDFCBK',
      );

      expect(first.savedTransaction, isNotNull);
      expect(first.savedTransaction!.category, 'Other Expenses');
      expect(first.needsConfirmation, isTrue);

      // User changes category to Groceries
      final saved = await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: first.savedTransaction!,
        selectedCategory: 'Groceries',
        rememberRule: true,
      );
      expect(saved, isTrue);

      final rules = await DatabaseService.instance.getMerchantRules();
      expect(rules.length, 1);
      expect(rules.first.keyword, 'ramesh.veg@upi');
      expect(rules.first.category, 'Groceries');

      // Second transaction with different amount (₹150)
      const sms2 = 'Rs. 150.00 debited from A/C XX1234 to VPA ramesh.veg@upi on 02-Dec-26 (UPI Ref no 100011113333).';
      final second = await SmsDetectorService.instance.processAndSaveSms(
        body: sms2,
        sender: 'VM-HDFCBK',
      );
      expect(second.savedTransaction, isNotNull);
      expect(second.savedTransaction!.category, 'Groceries');
      expect(second.needsConfirmation, isFalse);

      // Third transaction with different amount (₹350)
      const sms3 = 'Rs. 350.00 debited from A/C XX1234 to VPA RAMESH.VEG@UPI on 03-Dec-26 (UPI Ref no 100011114444).';
      final third = await SmsDetectorService.instance.processAndSaveSms(
        body: sms3,
        sender: 'VM-HDFCBK',
      );
      expect(third.savedTransaction, isNotNull);
      expect(third.savedTransaction!.category, 'Groceries');
      expect(third.needsConfirmation, isFalse);
    });

    test('6. Similar but different merchant names do not incorrectly match', () async {
      await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'Local Shop',
        category: 'Groceries',
      );

      final unrelated = await CategoryClassifier.classifyWithConfidence(
        text: 'Paid Rs. 500 to Local Shoppers Mall',
        type: 'expense',
        merchant: 'Local Shoppers Mall',
      );

      expect(unrelated.category, isNot('Groceries'));
    });

    test('7. Manual category correction updates existing rule without creating duplicates', () async {
      await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'Local   Vegetable-Shop.',
        category: 'Other Expenses',
      );
      await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'local vegetable shop',
        category: 'Groceries',
      );

      var rules = await DatabaseService.instance.getMerchantRules();
      expect(rules.length, 1);
      expect(rules.first.category, 'Groceries');

      var res = await CategoryClassifier.classifyWithConfidence(
        text: 'Paid Rs. 120 to LOCAL VEGETABLE SHOP',
        type: 'expense',
        merchant: 'LOCAL VEGETABLE SHOP',
      );
      expect(res.category, 'Groceries');

      // Change again to Shopping
      await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'Local Vegetable Shop',
        category: 'Shopping',
      );

      rules = await DatabaseService.instance.getMerchantRules();
      expect(rules.length, 1);
      expect(rules.first.category, 'Shopping');

      res = await CategoryClassifier.classifyWithConfidence(
        text: 'Paid Rs. 240 to Local Vegetable Shop',
        type: 'expense',
        merchant: 'Local Vegetable Shop',
      );
      expect(res.category, 'Shopping');
    });

    test('8. Duplicate SMS does not create duplicate transactions or rules', () async {
      const sms = 'Rs. 200.00 debited from A/C XX1234 to VPA corner_mart@ybl on 01-Dec-26 (UPI Ref no 555666777001).';
      final first = await SmsDetectorService.instance.processAndSaveSms(body: sms, sender: 'HDFCBK');
      expect(first.savedTransaction, isNotNull);

      await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: first.savedTransaction!,
        selectedCategory: 'Groceries',
        rememberRule: true,
      );

      final dup = await SmsDetectorService.instance.processAndSaveSms(body: sms, sender: 'HDFCBK');
      expect(dup.isDuplicate, isTrue);
      expect(dup.savedTransaction, isNull);

      final txns = await DatabaseService.instance.getTransactions();
      final rules = await DatabaseService.instance.getMerchantRules();
      expect(txns.length, 1);
      expect(rules.length, 1);
    });

    test('9 & 10. Rules persist in SQLite across queries and match extra spaces / capitalization', () async {
      await DatabaseService.instance.learnMerchantRule('raju kirana store', 'Groceries');

      final rules = await DatabaseService.instance.getMerchantRules();
      expect(rules.any((r) => r.keyword == 'raju kirana store' && r.category == 'Groceries'), isTrue);

      final res = await CategoryClassifier.classifyWithConfidence(
        text: 'Paid Rs. 180 to   Raju   Kirana  Store ',
        type: 'expense',
        merchant: 'Raju  Kirana Store',
      );
      expect(res.category, 'Groceries');
      expect(res.isConfident, isTrue);
    });

    test('11. SMS without a reliable merchant identifier does not create a false rule', () async {
      expect(SmsParser.isSafePaymentSourceIdentifier('UPI'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('UPI payment'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('HDFCBK'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('123456'), isFalse);

      final savedGeneric = await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'UPI payment',
        category: 'Groceries',
      );
      expect(savedGeneric, isFalse);

      final rules = await DatabaseService.instance.getMerchantRules();
      expect(rules, isEmpty);
    });
  });
}
