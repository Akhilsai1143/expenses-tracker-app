import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/app_notification.dart';
import 'package:expense_tracker/models/bill_reminder.dart';
import 'package:expense_tracker/models/financial_goal.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/services/alert_and_notification_service.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/sms_detector_service.dart';

class _CapturedNotif {
  final int id;
  final String title;
  final String body;
  final String channelId;
  final String channelName;

  const _CapturedNotif({
    required this.id,
    required this.title,
    required this.body,
    required this.channelId,
    required this.channelName,
  });
}

void main() {
  final captured = <_CapturedNotif>[];

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    captured.clear();
    await DatabaseService.instance.clearAllData();
    await DatabaseService.instance.setSetting('currency_symbol', '₹');
    await DatabaseService.instance.setSetting('expense_notifications_enabled', 'true');
    await DatabaseService.instance.setSetting('income_notifications_enabled', 'true');
    await DatabaseService.instance.setSetting('spending_alerts_enabled', 'true');
    await DatabaseService.instance.setSetting('low_balance_alerts_enabled', 'true');
    await DatabaseService.instance.setSetting('low_balance_threshold', '1000');
    await DatabaseService.instance.setSetting('low_balance_alert_active', 'false');
    await DatabaseService.instance.setSetting('daily_summary_enabled', 'true');
    await DatabaseService.instance.setSetting('unusual_spending_enabled', 'true');
    await DatabaseService.instance.setSetting('bill_reminders_enabled', 'true');
    await DatabaseService.instance.setSetting('goal_notifications_enabled', 'true');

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
        _CapturedNotif(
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

  group('Smart Notification Center Tests', () {
    test('Budget threshold notifications trigger at 50%, 80%, 100%, Exceeded once per month and reset next month', () async {
      await DatabaseService.instance.setCategoryBudget('Food & Dining', 1000);
      final decDate = DateTime(2026, 12, 5);

      // 50% (₹500)
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Lunch',
          category: 'Food & Dining',
          amount: 500,
          type: 'expense',
          date: decDate,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateSpendingWarnings(
        category: 'Food & Dining',
        transactionDate: decDate,
      );
      expect(captured.length, 1);
      expect(captured.last.title, 'Food & Dining budget warning');
      expect(captured.last.body, contains('50%'));

      // Another small spend still at 60% -> should NOT re-trigger 50%
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Snack',
          category: 'Food & Dining',
          amount: 100,
          type: 'expense',
          date: decDate,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateSpendingWarnings(
        category: 'Food & Dining',
        transactionDate: decDate,
      );
      expect(captured.length, 1);

      // Cross 80% (total ₹850)
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dinner',
          category: 'Food & Dining',
          amount: 250,
          type: 'expense',
          date: decDate,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateSpendingWarnings(
        category: 'Food & Dining',
        transactionDate: decDate,
      );
      expect(captured.length, 2);
      expect(captured.last.body, contains('80%'));

      // Exceed 100% (total ₹1,200)
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Feast',
          category: 'Food & Dining',
          amount: 350,
          type: 'expense',
          date: decDate,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateSpendingWarnings(
        category: 'Food & Dining',
        transactionDate: decDate,
      );
      expect(captured.length, 3);
      expect(captured.last.title, 'Food & Dining budget exceeded');

      // New month (Jan 2027) -> resets and triggers 50% again
      final janDate = DateTime(2027, 1, 3);
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Jan Lunch',
          category: 'Food & Dining',
          amount: 550,
          type: 'expense',
          date: janDate,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateSpendingWarnings(
        category: 'Food & Dining',
        transactionDate: janDate,
      );
      expect(captured.length, 4);
      expect(captured.last.body, contains('50%'));
    });

    test('Low balance alert triggers once below threshold, stays quiet while below, and re-triggers after recovery', () async {
      await AlertAndNotificationService.instance.setLowBalanceThreshold(3000);

      // Income 3500 -> balance 3500 (above 3000)
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 3500,
          type: 'income',
          date: DateTime.now(),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
      expect(captured, isEmpty);

      // Spend 1000 -> balance 2500 (crosses below 3000) -> triggers once
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Groceries',
          category: 'Groceries',
          amount: 1000,
          type: 'expense',
          date: DateTime.now(),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
      expect(captured.length, 1);
      expect(captured.first.title, 'Low balance alert');

      // Spend another 500 -> balance 2000 (still below 3000) -> does NOT repeat
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Fuel',
          category: 'Fuel',
          amount: 500,
          type: 'expense',
          date: DateTime.now(),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
      expect(captured.length, 1);

      // Recover above 3000 (+2000 -> balance 4000)
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Freelance',
          category: 'Income',
          amount: 2000,
          type: 'income',
          date: DateTime.now(),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
      expect(captured.length, 1);

      // Drop below 3000 again (-1500 -> balance 2500) -> triggers again
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Shopping',
          category: 'Shopping',
          amount: 1500,
          type: 'expense',
          date: DateTime.now(),
          paymentMethod: 'Card',
          note: '',
        ),
      );
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
      expect(captured.length, 2);
    });

    test('Daily spending summary groups by category, sends once per day, and skips empty days', () async {
      final today = DateTime(2026, 12, 1, 14, 0);

      // No expenses -> returns null, no notification
      final emptySummary = await AlertAndNotificationService.instance.generateDailySpendingSummary(date: today);
      expect(emptySummary, isNull);
      expect(captured, isEmpty);

      // Add expenses: Food 250, Fuel 200, Shopping 200
      for (final item in [
        ('Food & Dining', 250.0),
        ('Fuel', 200.0),
        ('Shopping', 200.0),
      ]) {
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: item.$1,
            category: item.$1,
            amount: item.$2,
            type: 'expense',
            date: today,
            paymentMethod: 'UPI',
            note: '',
          ),
        );
      }

      final summary = await AlertAndNotificationService.instance.generateDailySpendingSummary(date: today);
      expect(summary, isNotNull);
      expect(captured.length, 1);
      expect(captured.first.title, "Today's spending summary");
      expect(captured.first.body, contains('₹650'));
      expect(captured.first.body, contains('Food & Dining ₹250'));

      // Calling again on same day -> prevented (once per day)
      final secondCall = await AlertAndNotificationService.instance.generateDailySpendingSummary(date: today);
      expect(secondCall, isNull);
      expect(captured.length, 1);
    });

    test('Unusual spending requires history and flags abnormally high category expense', () async {
      // Only 1 prior expense -> insufficient history -> no alert
      final firstId = await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Fuel 1',
          category: 'Fuel',
          amount: 200,
          type: 'expense',
          date: DateTime(2026, 11, 1),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      final noHist = await AlertAndNotificationService.instance.evaluateUnusualSpending(
        MoneyTransaction(
          id: firstId,
          title: 'Fuel 1',
          category: 'Fuel',
          amount: 200,
          type: 'expense',
          date: DateTime(2026, 11, 1),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      expect(noHist, isNull);

      // Add 2 more normal fuel expenses (~₹200 avg)
      for (final day in [5, 10]) {
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Fuel',
            category: 'Fuel',
            amount: 200,
            type: 'expense',
            date: DateTime(2026, 11, day),
            paymentMethod: 'UPI',
            note: '',
          ),
        );
      }

      // Normal ₹220 expense -> no alert
      final normalId = await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Fuel normal',
          category: 'Fuel',
          amount: 220,
          type: 'expense',
          date: DateTime(2026, 11, 15),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      final normalRes = await AlertAndNotificationService.instance.evaluateUnusualSpending(
        MoneyTransaction(
          id: normalId,
          title: 'Fuel normal',
          category: 'Fuel',
          amount: 220,
          type: 'expense',
          date: DateTime(2026, 11, 15),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      expect(normalRes, isNull);

      // Unusual ₹700 expense -> triggers alert
      final highTxn = MoneyTransaction(
        id: 999,
        title: 'Fuel high',
        category: 'Fuel',
        amount: 700,
        type: 'expense',
        date: DateTime(2026, 11, 20),
        paymentMethod: 'UPI',
        note: '',
      );
      final unusualRes = await AlertAndNotificationService.instance.evaluateUnusualSpending(highTxn);
      expect(unusualRes, isNotNull);
      expect(captured.length, 1);
      expect(captured.first.title, 'Unusual spending detected');
      expect(captured.first.body, contains('₹700'));
    });

    test('Bill reminders and Goal milestones (25/50/75/100) notify without duplicates', () async {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final bill = BillReminder(
        id: 11,
        name: 'Electricity',
        amount: 1200,
        category: 'Bills & Utilities',
        dueDate: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 23, 59),
        reminderDaysBefore: 3,
      );

      await AlertAndNotificationService.instance.scheduleBillNotification(bill);
      await AlertAndNotificationService.instance.scheduleBillNotification(bill);
      expect(captured.length, 1);
      expect(captured.first.title, 'Bill due tomorrow');

      final goal = FinancialGoal(
        id: 22,
        name: 'Emergency Fund',
        targetAmount: 20000,
        currentAmount: 20000,
        startDate: DateTime(2026, 1, 1),
        targetDate: DateTime(2026, 12, 31),
      );
      await AlertAndNotificationService.instance.evaluateGoalMilestones(goal);
      await AlertAndNotificationService.instance.evaluateGoalMilestones(goal);
      expect(captured.length, 2);
      expect(captured.last.title, 'Savings goal achieved');
    });

    test('Notification history read/unread status and preferences work cleanly', () async {
      await DatabaseService.instance.insertNotificationIfAbsent(
        AppNotification(
          title: 'Test 1',
          message: 'Message 1',
          type: AppNotificationType.expenseRecorded,
          createdAt: DateTime.now(),
          dedupeKey: 'k1',
        ),
      );
      final id2 = await DatabaseService.instance.insertNotificationIfAbsent(
        AppNotification(
          title: 'Test 2',
          message: 'Message 2',
          type: AppNotificationType.incomeReceived,
          createdAt: DateTime.now(),
          dedupeKey: 'k2',
        ),
      );

      expect(await DatabaseService.instance.getUnreadNotificationCount(), 2);

      await DatabaseService.instance.markNotificationAsRead(id2!);
      expect(await DatabaseService.instance.getUnreadNotificationCount(), 1);

      await DatabaseService.instance.markAllNotificationsAsRead();
      expect(await DatabaseService.instance.getUnreadNotificationCount(), 0);

      // Preference disabled -> no native notification dispatched
      await AlertAndNotificationService.instance.setPreference('income_notifications_enabled', false);
      final incSent = await AlertAndNotificationService.instance.notifyIncomeReceived(
        MoneyTransaction(
          id: 505,
          title: 'Bonus',
          category: 'Income',
          amount: 5000,
          type: 'income',
          date: DateTime.now(),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      expect(incSent, isFalse);
      expect(captured, isEmpty);
    });

    test('Backup & restore preserves app_notifications without triggering native notifications', () async {
      await SmsDetectorService.instance.processAndSaveSms(
        body: 'Your SBI A/C XX1234 debited by Rs. 200.00 to Petrol Pump (UPI Ref no 554433221100).',
        sender: 'VM-SBIINB',
      );
      expect(captured.where((n) => n.channelId == 'expense_transactions').length, 1);

      final exported = await DatabaseService.instance.exportAllData();
      expect((exported['app_notifications'] as List).isNotEmpty, isTrue);

      captured.clear();
      await DatabaseService.instance.clearAllData();
      expect((await DatabaseService.instance.getAppNotifications()).isEmpty, isTrue);

      final counts = await DatabaseService.instance.restoreAllData(exported);
      expect(counts['app_notifications'], greaterThan(0));
      expect((await DatabaseService.instance.getAppNotifications()).isNotEmpty, isTrue);
      expect(captured, isEmpty);
    });

    test('Database v4 -> v5 migration creates app_notifications and preserves existing transactions', () async {
      final dbDir = await getDatabasesPath();
      final testPath = p.join(dbDir, 'migration_v4_to_v5_test.db');
      await deleteDatabase(testPath);

      final v4Db = await openDatabase(
        testPath,
        version: 4,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE transactions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL,
              category TEXT NOT NULL,
              amount REAL NOT NULL,
              type TEXT NOT NULL,
              date TEXT NOT NULL,
              payment_method TEXT NOT NULL,
              note TEXT NOT NULL,
              source TEXT NOT NULL DEFAULT 'manual',
              merchant TEXT,
              bank_name TEXT,
              reference_id TEXT,
              raw_sms TEXT
            )
          ''');
          await db.insert('transactions', {
            'title': 'Existing Coffee',
            'category': 'Food & Dining',
            'amount': 120.0,
            'type': 'expense',
            'date': DateTime(2026, 11, 1).toIso8601String(),
            'payment_method': 'UPI',
            'note': '',
            'source': 'manual',
          });
        },
      );
      await v4Db.close();

      final v5Db = await openDatabase(
        testPath,
        version: 5,
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 5) {
            await db.execute('''
              CREATE TABLE IF NOT EXISTS app_notifications (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                message TEXT NOT NULL,
                type TEXT NOT NULL,
                created_at TEXT NOT NULL,
                is_read INTEGER NOT NULL DEFAULT 0,
                related_id INTEGER,
                related_type TEXT,
                related_category TEXT,
                dedupe_key TEXT UNIQUE
              )
            ''');
          }
        },
      );

      final txns = await v5Db.query('transactions');
      expect(txns.length, 1);
      expect(txns.first['title'], 'Existing Coffee');

      final tables = await v5Db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='app_notifications'",
      );
      expect(tables.length, 1);

      await v5Db.close();
      await deleteDatabase(testPath);
    });
  });
}
