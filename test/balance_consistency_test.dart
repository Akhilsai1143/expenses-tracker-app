import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/models/salary_plan.dart';
import 'package:expense_tracker/models/transaction.dart';
import 'package:expense_tracker/screens/dashboard_tab.dart';
import 'package:expense_tracker/screens/transaction_form_screen.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/monthly_savings_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseService.instance.clearAllData();
    await DatabaseService.instance.setMonthlyBudget(25000);
  });

  group('Dashboard Balance & Category Budget Tests', () {
    test('Planned income (₹25,000) is not counted as actual available balance (₹0)', () async {
      final now = DateTime.now();
      await DatabaseService.instance.setSalaryPlan(
        SalaryPlan(
          month: now.month,
          year: now.year,
          monthlySalary: 25000,
          additionalIncome: 0,
        ),
      );

      expect(await DatabaseService.instance.getAvailableBalance(), 0.0);
    });

    test('Actual income updates available balance and expenses reduce it', () async {
      final now = DateTime.now();

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Monthly Salary',
          category: 'Income',
          amount: 25000,
          type: 'income',
          date: now,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      expect(await DatabaseService.instance.getAvailableBalance(), 25000.0);

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Dinner',
          category: 'Food & Dining',
          amount: 1000,
          type: 'expense',
          date: now,
          paymentMethod: 'UPI',
          note: '',
        ),
      );
      expect(await DatabaseService.instance.getAvailableBalance(), 24000.0);
    });

    test('Monthly savings are not double-counted in available balance across months', () async {
      final prevMonth = DateTime(2026, 10, 10);
      final currMonth = DateTime(2026, 11, 5);

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Oct Income',
          category: 'Income',
          amount: 20000,
          type: 'income',
          date: prevMonth,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Oct Expense',
          category: 'Shopping',
          amount: 16500,
          type: 'expense',
          date: prevMonth,
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      await MonthlySavingsService.instance.processPendingMonths(
        referenceDate: currMonth,
      );

      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Nov Income',
          category: 'Income',
          amount: 25000,
          type: 'income',
          date: currMonth,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );

      expect(await DatabaseService.instance.getAvailableBalance(), 25000.0);
    });

    test('Category budget check detects exceeded budget accurately', () async {
      final now = DateTime.now();
      await DatabaseService.instance.setCategoryBudget('Food & Dining', 3000);
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Groceries',
          category: 'Food & Dining',
          amount: 2500,
          type: 'expense',
          date: now,
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      final budgetCheck = await MonthlySavingsService.instance.checkCategoryBudgetExceeded(
        newAmount: 800,
        newType: 'expense',
        category: 'Food & Dining',
        transactionDate: now,
      );

      expect(budgetCheck, isNotNull);
      expect(budgetCheck!.isExceeded, isTrue);
      expect(budgetCheck.displayRemainingBudget, 500.0);
      expect(budgetCheck.exceededBy, 300.0);
    });

    testWidgets('Dashboard displays Monthly Remaining Budget separately from Available Balance', (tester) async {
      final now = DateTime.now();
      await tester.runAsync(() async {
        await DatabaseService.instance.insertTransaction(
          MoneyTransaction(
            title: 'Prior Carry Forward',
            category: 'Income',
            amount: 5000,
            type: 'income',
            date: DateTime(now.year, now.month - 1, 15),
            paymentMethod: 'Bank transfer',
            note: '',
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardTab(
              onAdd: () {},
              onNavigateToTransactions: () {},
              onNavigateToBudgets: () {},
              onNavigateToBills: () {},
              onNavigateToGoals: () {},
            ),
          ),
        ),
      );

      bool loaded = false;
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
        if (find.text('MONTHLY REMAINING BUDGET').evaluate().isNotEmpty) {
          loaded = true;
          break;
        }
      }

      expect(loaded, isTrue);
      expect(find.text('MONTHLY REMAINING BUDGET'), findsOneWidget);
      expect(find.textContaining('Available Balance: ₹ 5,000'), findsOneWidget);
    });

    test('Recognizes income, Income, and credit types across current and previous months', () async {
      final now = DateTime.now();
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary 1',
          category: 'Income',
          amount: 15000,
          type: 'income',
          date: DateTime(now.year, now.month - 1, 10),
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Salary 2',
          category: 'Income',
          amount: 5000,
          type: 'Income',
          date: now,
          paymentMethod: 'Bank transfer',
          note: '',
        ),
      );
      await DatabaseService.instance.insertTransaction(
        MoneyTransaction(
          title: 'Credit',
          category: 'Income',
          amount: 5000,
          type: 'credit',
          date: now,
          paymentMethod: 'UPI',
          note: '',
        ),
      );

      expect(await DatabaseService.instance.getAvailableBalance(), 25000.0);
    });

    testWidgets('TransactionFormScreen saves ₹1,000 expense when available balance is ₹0 without warning', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: TransactionFormScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '1000');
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
        expect(txns.length, 1);
        expect(txns.first.amount, 1000.0);
        expect(await DatabaseService.instance.getAvailableBalance(), -1000.0);
      });
    });
  });
}
