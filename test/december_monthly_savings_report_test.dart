import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/salary_plan.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/screens/monthly_savings_screen.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/monthly_savings_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseService.instance.clearAllData();
    await DatabaseService.instance.setMonthlyBudget(0);
  });

  group('December 2026 Monthly Savings Report Tests', () {
    test('1 & 4. Actual income ₹14,000 and expenses ₹10,500 gives ₹3,500 without double-counting planned income', () async {
      await DatabaseService.instance.setSalaryPlan(
        const SalaryPlan(month: 12, year: 2026, monthlySalary: 14000),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dec Salary',
          category: 'Income',
          amount: 14000,
          type: 'income',
          date: DateTime(2026, 12, 1),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Rent',
          category: 'Bills & Utilities',
          amount: 10000,
          type: 'expense',
          date: DateTime(2026, 12, 5),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Lunch',
          category: 'Food & Dining',
          amount: 500,
          type: 'expense',
          date: DateTime(2026, 12, 10),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final report = await MonthlySavingsService.instance.getMonthReport(
        year: 2026,
        month: 12,
        referenceDate: DateTime(2026, 12, 15),
      );

      expect(report.totalIncome, 14000.0);
      expect(report.plannedIncome, 14000.0);
      expect(report.totalExpense, 10500.0);
      expect(report.netRemaining, 3500.0);
      expect(report.isDisplayOverspent, isFalse);
      expect(report.isClosed, isFalse);
    });

    test('2. Actual income ₹0 and planned income ₹0 with ₹10,500 expenses shows genuine overspending', () async {
      await DatabaseService.instance.setSalaryPlan(
        const SalaryPlan(month: 12, year: 2026, monthlySalary: 0),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Rent',
          category: 'Bills & Utilities',
          amount: 10500,
          type: 'expense',
          date: DateTime(2026, 12, 5),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );

      final report = await MonthlySavingsService.instance.getMonthReport(
        year: 2026,
        month: 12,
        referenceDate: DateTime(2026, 12, 15),
      );

      expect(report.totalIncome, 0.0);
      expect(report.plannedIncome, 0.0);
      expect(report.totalExpense, 10500.0);
      expect(report.overspentAmount, 10500.0);
      expect(report.isDisplayOverspent, isTrue);
    });

    test('5 & 6. December 2026 boundaries include Dec 31 ms timestamps and exclude Nov/Jan', () async {
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Nov Income',
          category: 'Income',
          amount: 9999,
          type: 'income',
          date: DateTime(2026, 11, 30, 23, 59, 59, 999),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dec Income',
          category: 'Income',
          amount: 14000,
          type: 'income',
          date: DateTime(2026, 12, 31, 23, 59, 59, 500),
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Jan Income',
          category: 'Income',
          amount: 8888,
          type: 'income',
          date: DateTime(2027, 1, 1, 0, 0, 0),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final decSummary = await DatabaseService.instance.getMonthlySummary(2026, 12);
      expect(decSummary['income'], 14000.0);
    });

    test('7, 10 & 11. Category budget savings are not added to monthly savings, current month is not finalized, and no duplicates', () async {
      await DatabaseService.instance.setCategoryBudget('Food & Dining', 2000);
      await DatabaseService.instance.setCategoryBudget('Groceries', 1000);

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dec Income',
          category: 'Income',
          amount: 14000,
          type: 'income',
          date: DateTime(2026, 12, 1),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Rent',
          category: 'Bills & Utilities',
          amount: 10000,
          type: 'expense',
          date: DateTime(2026, 12, 2),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Food',
          category: 'Food & Dining',
          amount: 500,
          type: 'expense',
          date: DateTime(2026, 12, 3),
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final liveReport = await MonthlySavingsService.instance.getMonthReport(
        year: 2026,
        month: 12,
        referenceDate: DateTime(2026, 12, 20),
      );

      expect(liveReport.isClosed, isFalse);
      expect(liveReport.savedAmount, 3500.0); // Not 3500 + 1500 + 1000

      // Current month must NOT be finalized in monthly_savings yet
      expect(await DatabaseService.instance.getMonthlySavingsForMonth(2026, 12), isNull);

      // Once Jan 2027 begins, Dec closes once and cannot be duplicated
      await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2027, 1, 2),
      );
      await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: DateTime(2027, 1, 5),
      );

      final allClosed = await DatabaseService.instance.getAllMonthlySavings();
      expect(allClosed.where((m) => m.year == 2026 && m.month == 12).length, 1);
      expect(allClosed.firstWhere((m) => m.year == 2026 && m.month == 12).savedAmount, 3500.0);
    });

    testWidgets('3, 8 & 9. MonthlySavingsScreen shows Projected Remaining, No budget set, and refreshes on month navigation', (tester) async {
      final now = DateTime.now();
      final prevMonth = DateTime(now.year, now.month - 1, 10);

      await tester.runAsync(() async {
        await DatabaseService.instance.setSalaryPlan(
          SalaryPlan(month: now.month, year: now.year, monthlySalary: 14000),
        );
        await DatabaseService.instance.setCategoryBudget('Food & Dining', 2000);
        await DatabaseService.instance.setCategoryBudget('Groceries', 1000);

        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Rent',
            category: 'Rent',
            amount: 10000,
            type: 'expense',
            date: now,
            paymentMethod: 'Bank transfer',
            note: '',
          ),
        );
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Food',
            category: 'Food & Dining',
            amount: 500,
            type: 'expense',
            date: now,
            paymentMethod: 'UPI',
            note: '',
          ),
        );

        // Previous month data for navigation check
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Prev Salary',
            category: 'Income',
            amount: 18000,
            type: 'income',
            date: prevMonth,
            paymentMethod: 'Bank transfer',
            note: '',
          ),
        );
      });

      await tester.pumpWidget(const MaterialApp(home: MonthlySavingsScreen()));

      bool loaded = false;
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Projected Remaining').evaluate().isNotEmpty) {
          loaded = true;
          break;
        }
      }

      expect(loaded, isTrue);
      expect(find.text('Overspent This Month'), findsNothing);
      expect(find.textContaining('3,500'), findsWidgets);
      expect(find.text('Not finalized yet'), findsOneWidget);
      expect(find.textContaining('No budget set'), findsOneWidget);

      // Navigate to previous month and verify refresh
      await tester.tap(find.byTooltip('Previous Month'));
      await tester.pump();

      bool prevLoaded = false;
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Monthly Savings').evaluate().length >= 2) {
          prevLoaded = true;
          break;
        }
      }
      expect(prevLoaded, isTrue);
      expect(find.textContaining('18,000'), findsWidgets);
    });
  });
}
