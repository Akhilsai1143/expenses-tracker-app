import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/transaction.dart';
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

  group('First-Time Unknown Payment Category Confirmation Tests', () {
    test('1. Unknown payment source asks for category confirmation', () async {
      const sms = 'Dear UPI user A/C X1234 debited by 150.00 on 30-Nov-26 to VPA 9876543210@paytm (UPI Ref no 432987654321).';

      final outcome = await SmsDetectorService.instance.processAndSaveSms(
        body: sms,
        sender: 'VM-HDFCBK',
      );

      expect(outcome.isDuplicate, isFalse);
      expect(outcome.needsConfirmation, isTrue);
      expect(outcome.savedTransaction, isNotNull);
      expect(outcome.savedTransaction!.amount, 150.0);
      expect(outcome.savedTransaction!.category, 'Other Expenses');
      expect(outcome.savedTransaction!.note, contains('Needs Review'));
      expect(outcome.savedTransaction!.merchant, '9876543210@paytm');
      expect(outcome.savedTransaction!.rawSms, sms);
    });

    test('2 & 3. User-selected category is saved and future payments from same source use it automatically', () async {
      const firstSms = 'Dear UPI user A/C X1234 debited by 150.00 on 30-Nov-26 to VPA 9876543210@paytm (UPI Ref no 111122223333).';
      final firstOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: firstSms,
        sender: 'VM-HDFCBK',
      );
      expect(firstOutcome.needsConfirmation, isTrue);

      // User selects Shopping and optionally names the source
      final ruleSaved = await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: firstOutcome.savedTransaction!,
        selectedCategory: 'Shopping',
        customSourceName: 'Raju Variety Store',
        rememberRule: true,
      );
      expect(ruleSaved, isTrue);

      // Verify transaction was updated cleanly without Needs Review tag
      final txnsAfterConfirm = await DatabaseService.instance.getTransactions();
      expect(txnsAfterConfirm.length, 1);
      expect(txnsAfterConfirm.first.category, 'Shopping');
      expect(txnsAfterConfirm.first.title, 'Raju Variety Store');
      expect(txnsAfterConfirm.first.note.contains('Needs Review'), isFalse);

      // Second payment from the SAME identifiable VPA source
      const secondSms = 'Dear UPI user A/C X1234 debited by 275.00 on 01-Dec-26 to VPA 9876543210@paytm (UPI Ref no 444455556666).';
      final secondOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: secondSms,
        sender: 'VM-HDFCBK',
      );

      expect(secondOutcome.needsConfirmation, isFalse);
      expect(secondOutcome.savedTransaction, isNotNull);
      expect(secondOutcome.savedTransaction!.category, 'Shopping');
      expect(secondOutcome.savedTransaction!.note.contains('Needs Review'), isFalse);
    });

    test('4. Different payment sources do not share incorrect categories', () async {
      const firstSms = 'Dear UPI user A/C X1234 debited by 150.00 on 30-Nov-26 to VPA 9876543210@paytm (UPI Ref no 111122223333).';
      final firstOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: firstSms,
        sender: 'HDFCBK',
      );
      await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: firstOutcome.savedTransaction!,
        selectedCategory: 'Shopping',
        rememberRule: true,
      );

      // Payment to a DIFFERENT unknown VPA
      const otherSms = 'Dear UPI user A/C X1234 debited by 320.00 on 01-Dec-26 to VPA 8888888888@ybl (UPI Ref no 777788889999).';
      final otherOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: otherSms,
        sender: 'HDFCBK',
      );

      expect(otherOutcome.needsConfirmation, isTrue);
      expect(otherOutcome.savedTransaction!.category, 'Other Expenses');
    });

    test('5. Generic UPI messages do not create unsafe merchant rules', () async {
      expect(SmsParser.isSafePaymentSourceIdentifier('UPI payment'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('Card / UPI Payment'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('150'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('HDFCBK'), isFalse);
      expect(SmsParser.isSafePaymentSourceIdentifier('FP-20261130-150-abcd1234'), isFalse);

      // Generic SMS with no VPA, no merchant, no payee account
      const genericSms1 = 'INR 150.00 debited from A/C XX1234 on 30-NOV-26 via UPI.';
      final outcome1 = await SmsDetectorService.instance.processAndSaveSms(
        body: genericSms1,
        sender: 'HDFCBK',
      );
      expect(outcome1.needsConfirmation, isTrue);

      final ruleSaved = await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: outcome1.savedTransaction!,
        selectedCategory: 'Shopping',
        customSourceName: 'Local Stall',
        rememberRule: true,
      );
      expect(ruleSaved, isFalse); // Must NOT create a generic rule

      final rules = await DatabaseService.instance.getMerchantRules();
      expect(rules, isEmpty);

      // Next unrelated generic SMS must STILL ask instead of assuming Shopping
      const genericSms2 = 'INR 200.00 debited from A/C XX1234 on 01-DEC-26 via UPI.';
      final outcome2 = await SmsDetectorService.instance.processAndSaveSms(
        body: genericSms2,
        sender: 'HDFCBK',
      );
      expect(outcome2.needsConfirmation, isTrue);
      expect(outcome2.savedTransaction!.category, 'Other Expenses');
    });

    test('6. Existing income/expense classification remains correct', () async {
      const creditSms = 'INR 45,000.00 credited to A/C **1234 on 01-DEC-26 by NEFT Salary. Avl bal: INR 55,000.00.';
      const debitSms = 'INR 450.00 debited from A/C **1234 on 01-DEC-26 to SWIGGY. Ref: 998877.';

      final creditOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: creditSms,
        sender: 'HDFCBK',
      );
      final debitOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: debitSms,
        sender: 'HDFCBK',
      );

      expect(creditOutcome.savedTransaction!.type, 'income');
      expect(creditOutcome.needsConfirmation, isFalse);
      expect(debitOutcome.savedTransaction!.type, 'expense');
      expect(debitOutcome.savedTransaction!.category, 'Food & Dining');
    });

    test('7. Duplicate SMS detection continues working', () async {
      const sms = 'Dear UPI user A/C X1234 debited by 150.00 on 30-Nov-26 to VPA 9876543210@paytm (UPI Ref no 432987654321).';

      final first = await SmsDetectorService.instance.processAndSaveSms(body: sms, sender: 'HDFCBK');
      final second = await SmsDetectorService.instance.processAndSaveSms(body: sms, sender: 'HDFCBK');

      expect(first.savedTransaction, isNotNull);
      expect(second.savedTransaction, isNull);
      expect(second.isDuplicate, isTrue);

      final all = await DatabaseService.instance.getTransactions();
      expect(all.length, 1);
    });

    test('8. Existing transactions and database data are preserved when updating category rules', () async {
      // Pre-existing unrelated transaction
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Unrelated Payment',
          category: 'Entertainment',
          amount: 499,
          type: 'expense',
          date: DateTime(2026, 11, 20),
          paymentMethod: 'UPI',
          note: 'Movie ticket',
          source: 'manual',
        ),
      );

      const unknownSms = 'Dear UPI user A/C X1234 debited by 150.00 on 30-Nov-26 to VPA 9876543210@paytm (UPI Ref no 555666777888).';
      final outcome = await SmsDetectorService.instance.processAndSaveSms(body: unknownSms, sender: 'HDFCBK');

      await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: outcome.savedTransaction!,
        selectedCategory: 'Groceries',
        rememberRule: true,
      );

      final txns = await DatabaseService.instance.getTransactions();
      expect(txns.length, 2);

      final unrelated = txns.firstWhere((t) => t.title == 'Unrelated Payment');
      expect(unrelated.category, 'Entertainment');
      expect(unrelated.amount, 499);
    });
  });

  group('CategoryClassifier Safe Rule Learning Tests', () {
    test('learnCorrection ignores unsafe identifiers and accepts stable VPA/merchant', () async {
      final savedUnsafe = await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'Card / UPI Payment',
        category: 'Shopping',
      );
      expect(savedUnsafe, isFalse);

      final savedSafe = await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'tea.stall@oksbi',
        category: 'Food & Dining',
      );
      expect(savedSafe, isTrue);
    });
  });

  group('Incoming & Outgoing SMS Integration & Dashboard Summary Tests', () {
    test('Incoming credit, refund, outgoing debit, balance-only ignore, and duplicate prevention', () async {
      final now = DateTime.now();

      // Pre-existing expense rule for a contact VPA must NOT override an incoming credit.
      await CategoryClassifier.learnCorrection(
        merchantOrTitle: 'friend.pay@oksbi',
        category: 'Shopping',
      );

      const incomingSms = 'Your account XX1234 was credited with Rs. 5,000.00 from friend.pay@oksbi (UPI Ref no 900112233445).';
      final inOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: incomingSms,
        sender: 'SAMPLBK',
      );
      expect(inOutcome.isDuplicate, isFalse);
      expect(inOutcome.savedTransaction, isNotNull);
      expect(inOutcome.savedTransaction!.type, 'income');
      expect(inOutcome.savedTransaction!.category, isNot('Shopping'));
      expect(inOutcome.savedTransaction!.amount, 5000.0);

      // Duplicate incoming SMS should be skipped.
      final dupOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: incomingSms,
        sender: 'SAMPLBK',
      );
      expect(dupOutcome.isDuplicate, isTrue);
      expect(dupOutcome.savedTransaction, isNull);

      // Refund received should be recorded as income.
      const refundSms = 'Refund received: Rs. 450.00 credited to A/C XX1234 from Metro Store (Ref no 800112233445).';
      final refundOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: refundSms,
        sender: 'SAMPLBK',
      );
      expect(refundOutcome.isDuplicate, isFalse);
      expect(refundOutcome.savedTransaction, isNotNull);
      expect(refundOutcome.savedTransaction!.type, 'income');
      expect(refundOutcome.savedTransaction!.amount, 450.0);

      // Outgoing debit should be recorded as expense.
      const outgoingSms = 'Payment sent of Rs. 1,200.00 from A/C XX1234 to City Mart (Ref no 700112233445).';
      final outOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: outgoingSms,
        sender: 'SAMPLBK',
      );
      expect(outOutcome.isDuplicate, isFalse);
      expect(outOutcome.savedTransaction, isNotNull);
      expect(outOutcome.savedTransaction!.type, 'expense');
      expect(outOutcome.savedTransaction!.amount, 1200.0);

      // Balance-only message must be ignored.
      const balanceSms = 'Closing balance for A/C XX1234 is Rs. 24,250.00.';
      final balOutcome = await SmsDetectorService.instance.processAndSaveSms(
        body: balanceSms,
        sender: 'SAMPLBK',
      );
      expect(balOutcome.savedTransaction, isNull);

      final txns = await DatabaseService.instance.getTransactions();
      expect(txns.length, 3);

      final summary = await DatabaseService.instance.getMonthlySummary(now.year, now.month);
      expect(summary['income'], 5450.0);
      expect(summary['expense'], 1200.0);
      expect(summary['balance'], 4250.0);
    });
  });
}
