import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/bill_reminder.dart';
import 'package:expense_tracker/models/salary_plan.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/screens/financial_health_screen.dart';
import 'package:expense_tracker/screens/more_hub_screen.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/financial_health_service.dart';
import 'package:expense_tracker/theme/app_theme.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseService.instance.clearAllData();
    await DatabaseService.instance.setMonthlyBudget(0);
  });

  group('Financial Health Service Tests', () {
    test('Score stays between 0 and 100, uses actual income/expenses, and does not count planned income or budget underspending', () async {
      final now = DateTime.now();
      await DatabaseService.instance.setSalaryPlan(
        SalaryPlan(month: now.month, year: now.year, monthlySalary: 50000),
      );
      await DatabaseService.instance.setCategoryBudget('Food & Dining', 4000);
      await DatabaseService.instance.setCategoryBudget('Shopping', 3000);

      // Actual income = 20,000; actual expense = 15,000 -> savings = 5,000 (25% rate)
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 20000,
          type: 'income',
          date: now,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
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
          title: 'Shopping',
          category: 'Shopping',
          amount: 4000,
          type: 'expense',
          date: now,
          paymentMethod: 'Card',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Food',
          category: 'Food & Dining',
          amount: 1000,
          type: 'expense',
          date: now,
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final report = await FinancialHealthService.instance.generateReport(
        year: now.year,
        month: now.month,
      );

      expect(report.actualIncome, 20000.0);
      expect(report.actualExpense, 15000.0);
      expect(report.currentSnapshot.savings, 5000.0); // Not 5000 + 3000 Food underspend
      expect(report.savingsRate, closeTo(25.0, 0.01));
      expect(report.overallScore, isNotNull);
      expect(report.overallScore!, inInclusiveRange(0, 100));
      expect(report.categoriesWithinBudget, 1); // Food
      expect(report.categoriesExceededBudget, 1); // Shopping
      expect(report.strengths.any((s) => s.contains('Food & Dining')), isTrue);
      expect(report.areasToImprove.any((a) => a.contains('Shopping')), isTrue);
      // Suggestion for Shopping (4,000), NOT Rent (essential)
      expect(report.moneySavingSuggestions.any((s) => s.contains('Shopping')), isTrue);
      expect(report.moneySavingSuggestions.any((s) => s.contains('Rent')), isFalse);
    });

    test('Zero income does not divide by zero and marks savings/score as Insufficient data', () async {
      final now = DateTime.now();
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Coffee',
          category: 'Food & Dining',
          amount: 200,
          type: 'expense',
          date: now,
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final report = await FinancialHealthService.instance.generateReport(
        year: now.year,
        month: now.month,
      );

      expect(report.savingsAvailable, isFalse);
      expect(report.savingsRate, isNull);
      expect(report.overallScore, isNull);
      expect(report.scoreStatus, 'Insufficient data');
    });

    test('Bill management score uses paid, upcoming, and overdue bills accurately', () async {
      final now = DateTime.now();
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary',
          category: 'Income',
          amount: 10000,
          type: 'income',
          date: now,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );

      // Upcoming unpaid bill is NOT overdue
      await DatabaseService.instance.insertBill(
        BillReminder(
          name: 'Internet',
          amount: 800,
          category: 'Bills & Utilities',
          dueDate: now.add(const Duration(days: 5)),
          isPaid: false,
        ),
      );
      var report = await FinancialHealthService.instance.generateReport(
        year: now.year,
        month: now.month,
      );
      expect(report.billsAvailable, isTrue);
      expect(report.billsScore, 15.0);
      expect(report.overdueBillsCount, 0);

      // Add an overdue bill -> reduces bill score
      await DatabaseService.instance.insertBill(
        BillReminder(
          name: 'Electricity',
          amount: 1200,
          category: 'Bills & Utilities',
          dueDate: now.subtract(const Duration(days: 3)),
          isPaid: false,
        ),
      );
      report = await FinancialHealthService.instance.generateReport(
        year: now.year,
        month: now.month,
      );
      expect(report.overdueBillsCount, 1);
      expect(report.billsScore, 10.0);
    });

    test('Monthly comparison uses exact month boundaries', () async {
      final curr = DateTime(2026, 12, 10);
      final prev = DateTime(2026, 11, 15);

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Nov Salary',
          category: 'Income',
          amount: 18000,
          type: 'income',
          date: prev,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Nov Spend',
          category: 'Shopping',
          amount: 9000,
          type: 'expense',
          date: prev,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dec Salary',
          category: 'Income',
          amount: 22000,
          type: 'income',
          date: curr,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dec Spend',
          category: 'Shopping',
          amount: 7000,
          type: 'expense',
          date: curr,
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final report = await FinancialHealthService.instance.generateReport(
        year: 2026,
        month: 12,
      );

      expect(report.currentSnapshot.income, 22000.0);
      expect(report.currentSnapshot.expense, 7000.0);
      expect(report.previousSnapshot.income, 18000.0);
      expect(report.previousSnapshot.expense, 9000.0);
    });
  });

  group('Financial Health Widget Tests', () {
    testWidgets('Financial Health appears in MoreHubScreen and navigates cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MoreHubScreen(onDataChanged: () {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Financial Health'), findsOneWidget);
      expect(find.text('Understand your financial wellness'), findsOneWidget);

      await tester.tap(find.text('Financial Health'));
      await tester.pump();

      for (int i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('No Financial Data Yet').evaluate().isNotEmpty) break;
      }

      expect(find.byType(FinancialHealthScreen), findsOneWidget);
      expect(find.text('No Financial Data Yet'), findsOneWidget);
    });

    testWidgets('FinancialHealthScreen renders in dark theme with real SQLite data without overflow', (tester) async {
      final now = DateTime.now();
      await tester.runAsync(() async {
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Salary',
            category: 'Income',
            amount: 25000,
            type: 'income',
            date: now,
            paymentMethod: 'Bank transfer',
            note: '',
          ),
        );
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Shopping',
            category: 'Shopping',
            amount: 5000,
            type: 'expense',
            date: now,
            paymentMethod: 'Card',
            note: '',
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const FinancialHealthScreen(),
        ),
      );

      bool loaded = false;
      for (int i = 0; i < 25; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        if (find.text('Financial Health Score').evaluate().isNotEmpty) {
          loaded = true;
          break;
        }
      }

      expect(loaded, isTrue);
      expect(find.text('Monthly Savings Rate'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Monthly Comparison'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Monthly Comparison'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Financial Strengths'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Financial Strengths'), findsOneWidget);
    });
  });
}
