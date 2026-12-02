import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/models/bill_reminder.dart';
import 'package:expense_tracker/models/financial_goal.dart';
import 'package:expense_tracker/models/salary_plan.dart';
import 'package:expense_tracker/models/transaction.dart';

void main() {
  group('Transaction Optional Title Tests', () {
    test('Empty title defaults to merchant name if merchant is provided', () {
      final title = MoneyTransaction.resolveTitle('', 'Food & Dining', 'Starbucks');
      expect(title, 'Starbucks');
    });

    test('Empty title and null merchant defaults to category name', () {
      final title = MoneyTransaction.resolveTitle('   ', 'Groceries', null);
      expect(title, 'Groceries');
    });

    test('Non-empty title is preserved exactly', () {
      final title = MoneyTransaction.resolveTitle('Weekly Grocery Run', 'Groceries', 'D-Mart');
      expect(title, 'Weekly Grocery Run');
    });
  });

  group('Salary and Income Planning Tests', () {
    test('Calculates total income correctly', () {
      const plan = SalaryPlan(
        month: 11,
        year: 2026,
        monthlySalary: 20000,
        additionalIncome: 5000,
      );
      expect(plan.totalIncome, 25000);
    });

    test('Unallocated calculation preserves savings buffer', () {
      const totalIncome = 20000.0;
      const allocatedToCategories = 18500.0;
      final unallocated = (totalIncome - allocatedToCategories).clamp(0.0, double.infinity);

      expect(unallocated, 1500.0);
    });
  });

  group('Smart Spending Warning Thresholds Tests', () {
    const foodBudget = 2000.0;

    test('Level 1: 75% limit reached at ₹1,500', () {
      const spent = 1500.0;
      final ratio = spent / foodBudget;

      expect(ratio >= 0.75, isTrue);
      expect(ratio < 0.90, isTrue);
    });

    test('Level 2: 90% limit reached at ₹1,800', () {
      const spent = 1800.0;
      final ratio = spent / foodBudget;
      final remaining = foodBudget - spent;

      expect(ratio >= 0.90, isTrue);
      expect(spent <= foodBudget, isTrue);
      expect(remaining, 200.0);
    });

    test('Level 3: Budget exceeded at ₹2,300', () {
      const spent = 2300.0;
      final isExceeded = spent > foodBudget;
      final overspent = spent - foodBudget;

      expect(isExceeded, isTrue);
      expect(overspent, 300.0);
    });
  });

  group('Bill Reminders Tests', () {
    test('Calculates due in 3 days correctly', () {
      final dueIn3Days = DateTime.now().add(const Duration(days: 3));
      final bill = BillReminder(
        name: 'Electricity',
        amount: 1500,
        category: 'Bills & Utilities',
        dueDate: dueIn3Days,
      );

      expect(bill.isOverdue, isFalse);
      expect(bill.daysUntilDue, 3);
      expect(bill.statusText, 'Due in 3 days');
    });

    test('Identifies overdue bill correctly', () {
      final pastDate = DateTime.now().subtract(const Duration(days: 2));
      final bill = BillReminder(
        name: 'Internet',
        amount: 800,
        category: 'Bills & Utilities',
        dueDate: pastDate,
      );

      expect(bill.isOverdue, isTrue);
      expect(bill.statusText, contains('Overdue'));
    });
  });

  group('Financial Goals Tests', () {
    test('Calculates progress percentage and remaining target correctly', () {
      final goal = FinancialGoal(
        name: 'Emergency Fund',
        targetAmount: 10000,
        currentAmount: 7000,
        startDate: DateTime.now(),
        targetDate: DateTime.now().add(const Duration(days: 60)),
      );

      expect((goal.progressRatio * 100).round(), 70);
      expect(goal.remainingAmount, 3000.0);
      expect(goal.isAchieved, isFalse);
      expect(goal.motivationalMessage, contains('70%'));
    });

    test('Achieved goal generates celebration message', () {
      final goal = FinancialGoal(
        name: 'Save ₹5000 this month',
        targetAmount: 5000,
        currentAmount: 5000,
        startDate: DateTime.now(),
        targetDate: DateTime.now().add(const Duration(days: 10)),
      );

      expect(goal.isAchieved, isTrue);
      expect(goal.motivationalMessage, contains('achieved'));
    });
  });

  group('Smart Insights & Averages Tests', () {
    test('Daily and weekly spending averages calculate correctly', () {
      const totalExpense = 6000.0;
      const daysElapsed = 15;
      final dailyAvg = totalExpense / daysElapsed;
      final weeklyAvg = dailyAvg * 7;

      expect(dailyAvg, 400.0);
      expect(weeklyAvg, 2800.0);
    });

    test('Savings rate calculates percentage of income remaining', () {
      const income = 50000.0;
      const expense = 35000.0;
      final savingsRate = (((income - expense) / income) * 100).clamp(0.0, 100.0);

      expect(savingsRate, 30.0);
    });

    test('Month over month category spending comparison calculates percentage change', () {
      const prevFoodSpending = 2000.0;
      const currentFoodSpending = 2500.0;
      final diffPercent = ((currentFoodSpending - prevFoodSpending) / prevFoodSpending) * 100;

      expect(diffPercent, 25.0);
      expect(currentFoodSpending > prevFoodSpending, isTrue);
    });
  });

  group('Transaction Sorting and Filtering Tests', () {
    final t1 = MoneyTransaction(
      title: 'Coffee',
      category: 'Food & Dining',
      amount: 150,
      type: 'expense',
      date: DateTime(2026, 11, 10),
      paymentMethod: 'UPI',
      note: '',
    );
    final t2 = MoneyTransaction(
      title: 'Groceries',
      category: 'Groceries',
      amount: 1200,
      type: 'expense',
      date: DateTime(2026, 11, 12),
      paymentMethod: 'Credit Card',
      note: '',
    );
    final t3 = MoneyTransaction(
      title: 'Salary',
      category: 'Salary',
      amount: 40000,
      type: 'income',
      date: DateTime(2026, 11, 1),
      paymentMethod: 'Bank Transfer',
      note: '',
    );

    test('Sorts transactions by highest amount descending', () {
      final list = [t1, t2, t3];
      list.sort((a, b) => b.amount.compareTo(a.amount));

      expect(list.first.amount, 40000);
      expect(list[1].amount, 1200);
      expect(list.last.amount, 150);
    });

    test('Sorts transactions by newest date descending', () {
      final list = [t1, t3, t2];
      list.sort((a, b) => b.date.compareTo(a.date));

      expect(list.first.title, 'Groceries'); // Nov 12
      expect(list[1].title, 'Coffee'); // Nov 10
      expect(list.last.title, 'Salary'); // Nov 1
    });

    test('Filters transactions by payment method', () {
      final list = [t1, t2, t3];
      final upiTransactions = list.where((t) => t.paymentMethod == 'UPI').toList();

      expect(upiTransactions.length, 1);
      expect(upiTransactions.first.title, 'Coffee');
    });
  });

  group('Financial Calendar Date Range Filtering Tests', () {
    final t1 = MoneyTransaction(
      title: 'Groceries at Supermarket',
      category: 'Groceries',
      amount: 2500,
      type: 'expense',
      date: DateTime(2026, 11, 16, 10, 30),
      paymentMethod: 'UPI',
      note: '',
    );
    final t2 = MoneyTransaction(
      title: 'Midweek Dinner',
      category: 'Food & Dining',
      amount: 1200,
      type: 'expense',
      date: DateTime(2026, 11, 19, 20, 15),
      paymentMethod: 'Credit Card',
      note: '',
    );
    final t3 = MoneyTransaction(
      title: 'Freelance Project Income',
      category: 'Salary',
      amount: 15000,
      type: 'income',
      date: DateTime(2026, 11, 22, 14, 0),
      paymentMethod: 'Bank Transfer',
      note: '',
    );
    final tOutside = MoneyTransaction(
      title: 'Early November Bill',
      category: 'Bills & Utilities',
      amount: 999,
      type: 'expense',
      date: DateTime(2026, 11, 5, 9, 0),
      paymentMethod: 'UPI',
      note: '',
    );

    final bill1 = BillReminder(
      name: 'Internet Fiber',
      amount: 1199,
      category: 'Bills & Utilities',
      dueDate: DateTime(2026, 11, 20),
      reminderDaysBefore: 3,
      recurrence: 'monthly',
      isPaid: false,
    );
    final billOutside = BillReminder(
      name: 'Rent',
      amount: 15000,
      category: 'Housing',
      dueDate: DateTime(2026, 11, 30),
      reminderDaysBefore: 5,
      recurrence: 'monthly',
      isPaid: false,
    );

    test('Includes transactions strictly within the selected range (16 Nov - 22 Nov)', () {
      final allTxns = [tOutside, t1, t2, t3];
      final startBoundary = DateTime(2026, 11, 16, 0, 0, 0);
      final endBoundary = DateTime(2026, 11, 22, 23, 59, 59, 999);

      final inRange = allTxns.where((t) {
        return (t.date.isAfter(startBoundary) || t.date.isAtSameMomentAs(startBoundary)) &&
            (t.date.isBefore(endBoundary) || t.date.isAtSameMomentAs(endBoundary));
      }).toList();

      expect(inRange.length, 3);
      expect(inRange.contains(tOutside), isFalse);
    });

    test('Accurately computes total income and total expense for the range', () {
      final allTxns = [tOutside, t1, t2, t3];
      final startBoundary = DateTime(2026, 11, 16, 0, 0, 0);
      final endBoundary = DateTime(2026, 11, 22, 23, 59, 59, 999);

      final inRange = allTxns.where((t) {
        return (t.date.isAfter(startBoundary) || t.date.isAtSameMomentAs(startBoundary)) &&
            (t.date.isBefore(endBoundary) || t.date.isAtSameMomentAs(endBoundary));
      }).toList();

      final totalExpense = inRange
          .where((t) => t.type == 'expense')
          .fold<double>(0, (s, t) => s + t.amount);
      final totalIncome = inRange
          .where((t) => t.type == 'income')
          .fold<double>(0, (s, t) => s + t.amount);

      expect(totalExpense, 3700.0); // 2500 + 1200
      expect(totalIncome, 15000.0);
    });

    test('Filters bills due in the selected range', () {
      final bills = [bill1, billOutside];
      final startDay = DateTime(2026, 11, 16);
      final endDay = DateTime(2026, 11, 22);

      final dueInRange = bills.where((b) {
        final due = DateTime(b.dueDate.year, b.dueDate.month, b.dueDate.day);
        return (due.isAfter(startDay) || due.isAtSameMomentAs(startDay)) &&
            (due.isBefore(endDay) || due.isAtSameMomentAs(endDay));
      }).toList();

      expect(dueInRange.length, 1);
      expect(dueInRange.first.name, 'Internet Fiber');
    });

    test('Sensibly reorders dates when an earlier end date is tapped', () {
      DateTime start = DateTime(2026, 11, 22);
      final tappedEarlier = DateTime(2026, 11, 16);

      DateTime end;
      if (tappedEarlier.isBefore(start)) {
        end = start;
        start = tappedEarlier;
      } else {
        end = tappedEarlier;
      }

      expect(start, DateTime(2026, 11, 16));
      expect(end, DateTime(2026, 11, 22));
    });
  });
}
