import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/screens/transaction_form_screen.dart';
import 'package:expense_tracker/services/alert_and_notification_service.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/sms_detector_service.dart';

class _CapturedNotification {
  final int id;
  final String title;
  final String body;
  final String channelId;
  final String channelName;

  const _CapturedNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.channelId,
    required this.channelName,
  });
}

void main() {
  final captured = <_CapturedNotification>[];

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    captured.clear();
    await DatabaseService.instance.clearAllData();
    await DatabaseService.instance.setSetting('currency_symbol', '₹');
    await DatabaseService.instance.setSetting('expense_notifications_enabled', 'true');
    await DatabaseService.instance.setSetting('income_notifications_enabled', 'false');
    await DatabaseService.instance.setSetting('low_balance_alerts_enabled', 'false');

    AlertAndNotificationService.instance.clearNotifiedExpenseCache();
    AlertAndNotificationService.instance.testPermissionChecker = () async => true;
    AlertAndNotificationService.instance.testNotificationHandler = ({
      required int id,
      required String title,
      required String body,
      required String channelId,
      required String channelName,
    }) {
      captured.add(
        _CapturedNotification(
          id: id,
          title: title,
          body: body,
          channelId: channelId,
          channelName: channelName,
        ),
      );
    };
  });

  tearDown(() {
    AlertAndNotificationService.instance.testNotificationHandler = null;
    AlertAndNotificationService.instance.testPermissionChecker = null;
    AlertAndNotificationService.instance.clearNotifiedExpenseCache();
  });

  group('Manual Expense Notification Tests', () {
    test('Formats notification with bank and merchant on Expense Transactions channel', () async {
      final txn = MoneyTransaction(
        id: 101,
        title: 'Petrol Pump',
        category: 'Fuel',
        amount: 200,
        type: 'expense',
        date: DateTime(2026, 12, 1),
        paymentMethod: 'UPI',
        note: '',
        bankName: 'SBI',
        merchant: 'Petrol Pump',
      );

      final sent = await AlertAndNotificationService.instance.notifyExpenseSaved(txn);
      expect(sent, isTrue);
      expect(captured.length, 1);
      expect(captured.first.channelId, 'expense_transactions');
      expect(captured.first.channelName, 'Expense Transactions');
      expect(captured.first.title, '₹200 debited from SBI');
      expect(captured.first.body, 'Added to Fuel category • Petrol Pump');
    });

    test('Omits bank and merchant gracefully when unavailable', () async {
      final txn = MoneyTransaction(
        id: 102,
        title: 'Lunch',
        category: 'Food & Dining',
        amount: 250,
        type: 'expense',
        date: DateTime(2026, 12, 1),
        paymentMethod: 'Cash',
        note: '',
      );

      final sent = await AlertAndNotificationService.instance.notifyExpenseSaved(txn);
      expect(sent, isTrue);
      expect(captured.length, 1);
      expect(captured.first.title, '₹250 debited from your bank');
      expect(captured.first.body, 'Added to Food & Dining category');
    });

    testWidgets('TransactionFormScreen notifies only after saving and does not notify on cancel', (tester) async {
      // Set a ₹100 Food & Dining budget so ₹500 expense triggers the category budget confirmation dialog
      await tester.runAsync(() async {
        await DatabaseService.instance.setCategoryBudget('Food & Dining', 100);
      });

      await tester.pumpWidget(const MaterialApp(home: TransactionFormScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '500');
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('Save Transaction'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save Transaction'));
      await tester.pump();

      for (int i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Food & Dining budget exceeded').evaluate().isNotEmpty) break;
      }

      // Cancel -> no transaction saved, no notification
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(captured, isEmpty);

      // Try again and Continue anyway -> transaction saved, notification sent
      await tester.scrollUntilVisible(
        find.text('Save Transaction'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save Transaction'));
      await tester.pump();

      for (int i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Food & Dining budget exceeded').evaluate().isNotEmpty) break;
      }

      await tester.tap(find.text('Continue anyway'));
      await tester.pump();

      for (int i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (captured.isNotEmpty) break;
      }

      expect(captured.length, 1);
      expect(captured.first.title, '₹500 debited from your bank');
    });
  });

  group('SMS Expense Notification & Safeguard Tests', () {
    test('SMS-detected expense triggers notification once; duplicate SMS does not notify again', () async {
      const sms = 'Your SBI A/C XX1234 debited by Rs. 200.00 to Petrol Pump (UPI Ref no 998877665544).';

      final first = await SmsDetectorService.instance.processAndSaveSms(
        body: sms,
        sender: 'VM-SBIINB',
      );
      expect(first.isDuplicate, isFalse);
      expect(first.savedTransaction, isNotNull);
      expect(captured.length, 1);
      expect(captured.first.channelName, 'Expense Transactions');
      expect(captured.first.title, 'Expense detected');
      expect(captured.first.body, contains('₹200 debited'));

      // Scan the same SMS again -> duplicate skipped, no second notification
      final second = await SmsDetectorService.instance.processAndSaveSms(
        body: sms,
        sender: 'VM-SBIINB',
      );
      expect(second.isDuplicate, isTrue);
      expect(captured.length, 1);
    });

    test('Ignored SMS (OTP, promo, balance-only) and income SMS do not trigger expense notifications', () async {
      await SmsDetectorService.instance.processAndSaveSms(
        body: 'Your OTP for transaction is 482910. Do not share with anyone.',
        sender: 'SAMPLBK',
      );
      await SmsDetectorService.instance.processAndSaveSms(
        body: 'Closing balance for A/C XX1234 is Rs. 15,000.00.',
        sender: 'SAMPLBK',
      );
      await SmsDetectorService.instance.processAndSaveSms(
        body: 'Your account XX1234 was credited with Rs. 2,500.00 via NEFT.',
        sender: 'SAMPLBK',
      );

      expect(captured, isEmpty);
    });

    test('Permission denied still saves transaction normally without throwing or notifying', () async {
      AlertAndNotificationService.instance.testPermissionChecker = () async => false;

      const sms = 'Your A/C XX1234 debited by Rs. 350.00 to City Cafe (UPI Ref no 112233445566).';
      final outcome = await SmsDetectorService.instance.processAndSaveSms(
        body: sms,
        sender: 'SAMPLBK',
      );

      expect(outcome.savedTransaction, isNotNull);
      expect(outcome.savedTransaction!.amount, 350.0);
      expect(captured, isEmpty);

      final txns = await DatabaseService.instance.getTransactions();
      expect(txns.length, 1);
    });

    test('Disabled expense notifications setting saves transaction without notifying', () async {
      await DatabaseService.instance.setSetting('expense_notifications_enabled', 'false');

      final txn = MoneyTransaction(
        id: 201,
        title: 'Groceries',
        category: 'Groceries',
        amount: 450,
        type: 'expense',
        date: DateTime(2026, 12, 1),
        paymentMethod: 'UPI',
        note: '',
      );

      final sent = await AlertAndNotificationService.instance.notifyExpenseSaved(txn);
      expect(sent, isFalse);
      expect(captured, isEmpty);
    });

    test('Bulk restoreAllData does not trigger expense notifications', () async {
      await DatabaseService.instance.restoreAllData({
        'transactions': [
          {
            'title': 'Restored Expense',
            'category': 'Shopping',
            'amount': 999.0,
            'type': 'expense',
            'date': DateTime(2026, 11, 20).toIso8601String(),
            'payment_method': 'Card',
            'note': '',
            'source': 'manual',
          },
        ],
      });

      expect(captured, isEmpty);
    });
  });
}
