import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/screens/transaction_form_screen.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/monthly_savings_service.dart';
import 'package:expense_tracker/services/sms_detector_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseService.instance.clearAllData();
  });

  group('Automatic Monthly Savings Tests', () {
    test('Income â‚¹20,000 and expenses â‚¹16,500 produces savings of â‚¹3,500', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 20000,
          type: 'income',
          date: DateTime(2026, 10, 5),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Monthly Expenses',
          category: 'Food & Dining',
          amount: 16500,
          type: 'expense',
          date: DateTime(2026, 10, 20),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final recorded = await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2026, 11, 1),
      );

      expect(recorded.length, 1);
      expect(recorded.first.year, 2026);
      expect(recorded.first.month, 10);
      expect(recorded.first.savedAmount, 3500.0);
      expect(recorded.first.overspentAmount, 0.0);
    });

    test('Income â‚¹25,000 and expenses â‚¹21,000 produces savings of â‚¹4,000', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 25000,
          type: 'income',
          date: DateTime(2026, 9, 5),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Expenses',
          category: 'Shopping',
          amount: 21000,
          type: 'expense',
          date: DateTime(2026, 9, 18),
          paymentMethod: 'Card',
          note: '',
        ),
      );

      await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2026, 10, 2),
      );

      final saved = await DatabaseService.instance.getMonthlySavingsForMonth(2026, 9);
      expect(saved, isNotNull);
      expect(saved!.savedAmount, 4000.0);
      expect(saved.totalIncome, 25000.0);
      expect(saved.totalExpense, 21000.0);
    });

    test('Expenses greater than income do not create negative savings', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Income',
          category: 'Income',
          amount: 10000,
          type: 'income',
          date: DateTime(2026, 10, 2),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Overspend',
          category: 'Shopping',
          amount: 12500,
          type: 'expense',
          date: DateTime(2026, 10, 15),
          paymentMethod: 'Card',
          note: '',
        ),
      );

      await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2026, 11, 1),
      );

      final saved = await DatabaseService.instance.getMonthlySavingsForMonth(2026, 10);
      expect(saved, isNotNull);
      expect(saved!.savedAmount, 0.0);
      expect(saved.overspentAmount, 2500.0);
      expect(saved.isOverspent, isTrue);
    });

    test('The same month cannot be saved twice', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 20000,
          type: 'income',
          date: DateTime(2026, 10, 5),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Rent',
          category: 'Bills & Utilities',
          amount: 16500,
          type: 'expense',
          date: DateTime(2026, 10, 10),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final firstRun = await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2026, 11, 1),
      );
      final secondRun = await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2026, 11, 15),
      );

      expect(firstRun.length, 1);
      expect(secondRun.length, 0);

      final all = await DatabaseService.instance.getAllMonthlySavings();
      expect(all.length, 1);
      expect(all.first.savedAmount, 3500.0);
    });

    test('Category budget savings are calculated correctly and not double-counted', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 20000,
          type: 'income',
          date: DateTime(2026, 10, 1),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );

      await DatabaseService.instance.setCategoryBudget('Food & Dining', 4000);
      await DatabaseService.instance.setCategoryBudget('Shopping', 3000);
      await DatabaseService.instance.setCategoryBudget('Travel', 2000);

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Groceries & Meals',
          category: 'Food & Dining',
          amount: 2800,
          type: 'expense',
          date: DateTime(2026, 10, 10),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Clothes',
          category: 'Shopping',
          amount: 2000,
          type: 'expense',
          date: DateTime(2026, 10, 12),
          paymentMethod: 'Card',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Cab',
          category: 'Travel',
          amount: 2500,
          type: 'expense',
          date: DateTime(2026, 10, 14),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final report = await MonthlySavingsService.instance.getMonthReport(
        year: 2026,
        month: 10,
        referenceDate: DateTime(2026, 11, 1),
      );

      // Total income = 20000, Total expense = 2800 + 2000 + 2500 = 7300
      // Actual monthly savings = 20000 - 7300 = 12700 (NOT 12700 + 1200 + 1000)
      expect(report.totalIncome, 20000.0);
      expect(report.totalExpense, 7300.0);
      expect(report.savedAmount, 12700.0);

      final food = report.categoryBreakdowns.firstWhere((b) => b.category == 'Food & Dining');
      expect(food.budgetAmount, 4000.0);
      expect(food.spentAmount, 2800.0);
      expect(food.budgetRemaining, 1200.0);
      expect(food.isOverspent, isFalse);

      final shopping = report.categoryBreakdowns.firstWhere((b) => b.category == 'Shopping');
      expect(shopping.budgetRemaining, 1000.0);

      final travel = report.categoryBreakdowns.firstWhere((b) => b.category == 'Travel');
      expect(travel.isOverspent, isTrue);
      expect(travel.overspentBy, 500.0);
      expect(travel.budgetRemaining, 0.0);
    });

    test('Previous month savings remain visible and catch-up works after app reopen', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Oct Salary',
          category: 'Income',
          amount: 20000,
          type: 'income',
          date: DateTime(2026, 10, 3),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Oct Spend',
          category: 'Food & Dining',
          amount: 16500,
          type: 'expense',
          date: DateTime(2026, 10, 22),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      // Simulate app closed during Oct 31 -> reopened in Dec 2026 (Nov had no transactions)
      await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2026, 12, 2),
      );

      // Add a new month transaction in Dec
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dec Salary',
          category: 'Income',
          amount: 30000,
          type: 'income',
          date: DateTime(2026, 12, 2),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );

      final octSavings = await DatabaseService.instance.getMonthlySavingsForMonth(2026, 10);
      expect(octSavings, isNotNull);
      expect(octSavings!.savedAmount, 3500.0);

      // Available balance = (20000 + 30000) - 16500 - 3500 (saved) = 30000
      final available = await DatabaseService.instance.getAvailableBalance();
      expect(available, 30000.0);
    });
  });

  group('Expense Saving Without Balance Blocking & Category Budget Warning Tests', () {
    testWidgets('User can save an expense greater than available balance without insufficient balance dialog', (tester) async {
      await tester.runAsync(() async {
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Wallet',
            category: 'Income',
            amount: 3000,
            type: 'income',
            date: DateTime.now(),
            paymentMethod: 'Bank transfer',
            note: '',
          ),
        );
      });

      await tester.pumpWidget(const MaterialApp(home: TransactionFormScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '4000');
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
      }

      expect(find.text('Insufficient balance'), findsNothing);

      await tester.runAsync(() async {
        final txns = await DatabaseService.instance.getTransactions();
        expect(txns.where((t) => t.type == 'expense').length, 1);
        expect(txns.firstWhere((t) => t.type == 'expense').amount, 4000.0);
        expect(await DatabaseService.instance.getAvailableBalance(), -1000.0);
      });
    });

    testWidgets('Category budget warning still works with Cancel and Continue anyway', (tester) async {
      await tester.runAsync(() async {
        await DatabaseService.instance.setCategoryBudget('Food & Dining', 3000);
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Groceries',
            category: 'Food & Dining',
            amount: 2500,
            type: 'expense',
            date: DateTime.now(),
            paymentMethod: 'UPI',
            note: '',
          ),
        );
      });

      await tester.pumpWidget(const MaterialApp(home: TransactionFormScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '800');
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

      expect(find.text('Food & Dining budget exceeded'), findsOneWidget);
      expect(find.text('Insufficient balance'), findsNothing);

      // Cancel -> does not save
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final txns = await DatabaseService.instance.getTransactions();
        expect(txns.length, 1);
      });

      // Continue anyway -> saves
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
      }

      await tester.runAsync(() async {
        final txns = await DatabaseService.instance.getTransactions();
        expect(txns.length, 2);
      });
    });

    test('SMS-detected expense continues to record when balance is ₹0 or negative', () async {
      const sms = 'Your A/C XX1234 debited by Rs. 4,000.00 to Metro Store (UPI Ref no 123456789012).';
      final outcome = await SmsDetectorService.instance.processAndSaveSms(
        body: sms,
        sender: 'SAMPLBK',
      );

      expect(outcome.savedTransaction, isNotNull);
      expect(outcome.savedTransaction!.amount, 4000.0);
      expect(outcome.savedTransaction!.type, 'expense');
      expect(await DatabaseService.instance.getAvailableBalance(), -4000.0);
    });
  });
}
