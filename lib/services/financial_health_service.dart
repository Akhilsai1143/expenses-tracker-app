import '../models/bill_reminder.dart';
import '../models/category_budget.dart';
import '../utils/currency_helper.dart';
import 'database_service.dart';

class MonthSnapshot {
  final int year;
  final int month;
  final double income;
  final double expense;
  final double savings;
  final double? savingsRate;

  const MonthSnapshot({
    required this.year,
    required this.month,
    required this.income,
    required this.expense,
    required this.savings,
    required this.savingsRate,
  });
}

class FinancialHealthReport {
  final int year;
  final int month;
  final int? overallScore; // null when insufficient data
  final String scoreStatus;
  final double actualIncome;
  final double actualExpense;
  final double? savingsRate; // null when actualIncome <= 0
  final double savingsScore;
  final bool savingsAvailable;

  final bool budgetAvailable;
  final String budgetStatus;
  final double budgetScore;
  final int categoriesWithinBudget;
  final int categoriesExceededBudget;

  final bool consistencyAvailable;
  final String consistencyStatus;
  final double consistencyScore;
  final double? spendingChangePercent;

  final bool billsAvailable;
  final String billsStatus;
  final double billsScore;
  final int paidBillsCount;
  final int overdueBillsCount;
  final int upcomingBillsCount;

  final MonthSnapshot currentSnapshot;
  final MonthSnapshot previousSnapshot;
  final List<String> strengths;
  final List<String> areasToImprove;
  final List<String> moneySavingSuggestions;
  final String currencySymbol;

  const FinancialHealthReport({
    required this.year,
    required this.month,
    required this.overallScore,
    required this.scoreStatus,
    required this.actualIncome,
    required this.actualExpense,
    required this.savingsRate,
    required this.savingsScore,
    required this.savingsAvailable,
    required this.budgetAvailable,
    required this.budgetStatus,
    required this.budgetScore,
    required this.categoriesWithinBudget,
    required this.categoriesExceededBudget,
    required this.consistencyAvailable,
    required this.consistencyStatus,
    required this.consistencyScore,
    required this.spendingChangePercent,
    required this.billsAvailable,
    required this.billsStatus,
    required this.billsScore,
    required this.paidBillsCount,
    required this.overdueBillsCount,
    required this.upcomingBillsCount,
    required this.currentSnapshot,
    required this.previousSnapshot,
    required this.strengths,
    required this.areasToImprove,
    required this.moneySavingSuggestions,
    required this.currencySymbol,
  });

  bool get hasAnyData =>
      actualIncome > 0 ||
      actualExpense > 0 ||
      budgetAvailable ||
      billsAvailable;
}

class FinancialHealthService {
  FinancialHealthService._();
  static final FinancialHealthService instance = FinancialHealthService._();

  static const Set<String> _essentialCategories = {
    'Rent',
    'Health & Medical',
    'Education',
    'Bills & Utilities',
  };

  Future<FinancialHealthReport> generateReport({
    required int year,
    required int month,
  }) async {
    final db = DatabaseService.instance;
    final prevDate = DateTime(year, month - 1, 1);
    final twoMonthsAgo = DateTime(year, month - 2, 1);

    final results = await Future.wait<dynamic>([
      db.getMonthlySummary(year, month),
      db.getMonthlySummary(prevDate.year, prevDate.month),
      db.getMonthlySummary(twoMonthsAgo.year, twoMonthsAgo.month),
      db.getCategorySpending(year, month),
      db.getCategoryBudgets(),
      db.getMonthlyBudget(),
      db.getBills(),
      db.getSetting('currency_symbol', '₹'),
    ]);

    final currSummary = results[0] as Map<String, double>;
    final prevSummary = results[1] as Map<String, double>;
    final olderSummary = results[2] as Map<String, double>;
    final categorySpending = results[3] as Map<String, double>;
    final categoryBudgets = results[4] as List<CategoryBudget>;
    final monthlyBudget = results[5] as double;
    final bills = results[6] as List<BillReminder>;
    final symbol = results[7] as String;

    final actualIncome = currSummary['income'] ?? 0.0;
    final actualExpense = currSummary['expense'] ?? 0.0;
    final prevIncome = prevSummary['income'] ?? 0.0;
    final prevExpense = prevSummary['expense'] ?? 0.0;
    final olderExpense = olderSummary['expense'] ?? 0.0;

    final currSavings = (actualIncome - actualExpense) > 0 ? (actualIncome - actualExpense) : 0.0;
    final prevSavings = (prevIncome - prevExpense) > 0 ? (prevIncome - prevExpense) : 0.0;

    // 1. Savings Rate (35 pts)
    double? savingsRate;
    double? prevSavingsRate;
    bool savingsAvailable = false;
    double savingsScore = 0.0;

    if (actualIncome > 0) {
      savingsAvailable = true;
      savingsRate = ((actualIncome - actualExpense) / actualIncome) * 100.0;
      if (savingsRate >= 30) {
        savingsScore = 35.0;
      } else if (savingsRate >= 20) {
        savingsScore = 28.0 + ((savingsRate - 20.0) / 10.0) * 7.0;
      } else if (savingsRate >= 10) {
        savingsScore = 20.0 + ((savingsRate - 10.0) / 10.0) * 8.0;
      } else if (savingsRate > 0) {
        savingsScore = (savingsRate / 10.0) * 20.0;
      } else {
        savingsScore = 0.0;
      }
      savingsScore = savingsScore.clamp(0.0, 35.0);
    }

    if (prevIncome > 0) {
      prevSavingsRate = ((prevIncome - prevExpense) / prevIncome) * 100.0;
    }

    // 2. Budget Management (30 pts)
    final budgeted = categoryBudgets.where((b) => b.budgetAmount > 0).toList();
    bool budgetAvailable = false;
    double budgetScore = 0.0;
    String budgetStatus = 'No budgets set';
    int withinCount = 0;
    int exceededCount = 0;
    final withinCategories = <String>[];
    final exceededCategories = <String>[];

    if (budgeted.isNotEmpty) {
      budgetAvailable = true;
      for (final b in budgeted) {
        final spent = categorySpending[b.category] ?? 0.0;
        if (spent <= b.budgetAmount) {
          withinCount++;
          if (spent > 0) withinCategories.add(b.category);
        } else {
          exceededCount++;
          exceededCategories.add(b.category);
        }
      }
      final ratio = withinCount / budgeted.length;
      budgetScore = 30.0 * ratio;
      if (monthlyBudget > 0 && actualExpense > monthlyBudget) {
        final overRatio = ((actualExpense - monthlyBudget) / monthlyBudget).clamp(0.0, 1.0);
        budgetScore = (budgetScore - (overRatio * 8.0)).clamp(0.0, 30.0);
      }
    } else if (monthlyBudget > 0 && actualExpense > 0) {
      budgetAvailable = true;
      if (actualExpense <= monthlyBudget) {
        budgetScore = 26.0;
      } else {
        final overRatio = ((actualExpense - monthlyBudget) / monthlyBudget).clamp(0.0, 1.0);
        budgetScore = (22.0 * (1.0 - overRatio)).clamp(0.0, 30.0);
      }
    }

    if (budgetAvailable) {
      if (budgetScore >= 25) {
        budgetStatus = 'Excellent';
      } else if (budgetScore >= 18) {
        budgetStatus = 'Good';
      } else if (budgetScore >= 10) {
        budgetStatus = 'Fair';
      } else {
        budgetStatus = 'Needs attention';
      }
    }

    // 3. Spending Consistency (20 pts)
    bool consistencyAvailable = false;
    double consistencyScore = 0.0;
    String consistencyStatus = 'Insufficient data';
    double? spendingChangePercent;

    final priorExpenses = <double>[
      if (prevExpense > 0) prevExpense,
      if (olderExpense > 0) olderExpense,
    ];

    if (actualExpense > 0 && priorExpenses.isNotEmpty) {
      consistencyAvailable = true;
      final avgPrior = priorExpenses.reduce((a, b) => a + b) / priorExpenses.length;
      spendingChangePercent = ((actualExpense - avgPrior) / avgPrior) * 100.0;

      if (spendingChangePercent <= 5.0) {
        consistencyScore = 20.0;
        consistencyStatus = spendingChangePercent < -5.0 ? 'Improved' : 'Stable';
      } else if (spendingChangePercent <= 20.0) {
        consistencyScore = 14.0;
        consistencyStatus = 'Slightly higher';
      } else if (spendingChangePercent <= 40.0) {
        consistencyScore = 8.0;
        consistencyStatus = 'Elevated';
      } else {
        consistencyScore = 3.0;
        consistencyStatus = 'Volatile';
      }
    }

    // 4. Bill Management (15 pts)
    bool billsAvailable = bills.isNotEmpty;
    double billsScore = 0.0;
    String billsStatus = 'No bills recorded';
    final paidBills = bills.where((b) => b.isPaid).toList();
    final overdueBills = bills.where((b) => b.isOverdue).toList();
    final upcomingBills = bills.where((b) => !b.isPaid && !b.isOverdue).toList();

    if (billsAvailable) {
      if (overdueBills.isEmpty) {
        billsScore = 15.0;
        billsStatus = paidBills.isNotEmpty
            ? 'All bills paid on time'
            : 'Upcoming bills on track';
      } else {
        billsScore = (15.0 - (overdueBills.length * 5.0)).clamp(0.0, 15.0);
        billsStatus = '${overdueBills.length} overdue bill${overdueBills.length == 1 ? '' : 's'}';
      }
    }

    // Overall Score (0-100): require actualIncome > 0 so missing income never yields a misleading score
    int? overallScore;
    String scoreStatus = 'Insufficient data';
    if (savingsAvailable) {
      double earned = savingsScore;
      double maxPts = 35.0;
      if (budgetAvailable) {
        earned += budgetScore;
        maxPts += 30.0;
      }
      if (consistencyAvailable) {
        earned += consistencyScore;
        maxPts += 20.0;
      }
      if (billsAvailable) {
        earned += billsScore;
        maxPts += 15.0;
      }
      overallScore = ((earned / maxPts) * 100.0).round().clamp(0, 100);
      if (overallScore >= 80) {
        scoreStatus = 'Excellent financial health';
      } else if (overallScore >= 65) {
        scoreStatus = 'Good financial health';
      } else if (overallScore >= 45) {
        scoreStatus = 'Fair financial health';
      } else {
        scoreStatus = 'Needs attention';
      }
    }

    // 5. Financial Strengths (strictly data-backed)
    final strengths = <String>[];
    for (final cat in withinCategories.take(2)) {
      strengths.add('You stayed within your $cat budget this month.');
    }
    if (savingsRate != null && prevSavingsRate != null && savingsRate > prevSavingsRate + 1.0) {
      strengths.add('Your savings rate improved compared with last month.');
    }
    if (billsAvailable && overdueBills.isEmpty && paidBills.isNotEmpty) {
      strengths.add('You paid all recorded bills on time.');
    }
    if (prevExpense > 0 && actualExpense > 0 && actualExpense < prevExpense) {
      strengths.add('Your monthly spending decreased compared with last month.');
    }

    // 6. Areas to Improve
    final areasToImprove = <String>[];
    for (final cat in exceededCategories.take(2)) {
      areasToImprove.add('Your $cat expenses exceeded your budget.');
    }
    if (prevExpense > 0 && actualExpense > prevExpense * 1.15) {
      areasToImprove.add('Your spending increased compared with last month.');
    }
    if (overdueBills.isNotEmpty) {
      areasToImprove.add(
        'You have ${overdueBills.length} overdue bill${overdueBills.length == 1 ? '' : 's'} to settle.',
      );
    } else if (upcomingBills.isNotEmpty) {
      areasToImprove.add(
        'You have ${upcomingBills.length} upcoming unpaid bill${upcomingBills.length == 1 ? '' : 's'}.',
      );
    }
    if (monthlyBudget <= 0 && budgeted.isEmpty) {
      areasToImprove.add('You have not configured a monthly budget.');
    }
    if (savingsRate != null && prevSavingsRate != null && savingsRate < prevSavingsRate - 5.0) {
      areasToImprove.add('Your savings rate is lower compared with last month.');
    }

    // 7. Personalized Money-Saving Suggestions (local, non-essential categories)
    final suggestions = <String>[];
    final sortedCategories = categorySpending.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    for (final entry in sortedCategories) {
      if (_essentialCategories.contains(entry.key)) continue;
      if (entry.value < 500) continue;

      final rawCut = entry.value * 0.125;
      final roundedCut = ((rawCut / 100).round() * 100).clamp(100, entry.value.toInt()).toDouble();
      final spentStr = CurrencyHelper.formatShort(entry.value, symbol: symbol);
      final cutStr = CurrencyHelper.formatShort(roundedCut, symbol: symbol);

      final text =
          'You spent $spentStr on ${entry.key} this month. Reducing it by $cutStr next month could increase your savings.';
      if (!suggestions.contains(text)) {
        suggestions.add(text);
      }
      if (suggestions.length >= 3) break;
    }

    return FinancialHealthReport(
      year: year,
      month: month,
      overallScore: overallScore,
      scoreStatus: scoreStatus,
      actualIncome: actualIncome,
      actualExpense: actualExpense,
      savingsRate: savingsRate,
      savingsScore: savingsScore,
      savingsAvailable: savingsAvailable,
      budgetAvailable: budgetAvailable,
      budgetStatus: budgetStatus,
      budgetScore: budgetScore,
      categoriesWithinBudget: withinCount,
      categoriesExceededBudget: exceededCount,
      consistencyAvailable: consistencyAvailable,
      consistencyStatus: consistencyStatus,
      consistencyScore: consistencyScore,
      spendingChangePercent: spendingChangePercent,
      billsAvailable: billsAvailable,
      billsStatus: billsStatus,
      billsScore: billsScore,
      paidBillsCount: paidBills.length,
      overdueBillsCount: overdueBills.length,
      upcomingBillsCount: upcomingBills.length,
      currentSnapshot: MonthSnapshot(
        year: year,
        month: month,
        income: actualIncome,
        expense: actualExpense,
        savings: currSavings,
        savingsRate: savingsRate,
      ),
      previousSnapshot: MonthSnapshot(
        year: prevDate.year,
        month: prevDate.month,
        income: prevIncome,
        expense: prevExpense,
        savings: prevSavings,
        savingsRate: prevSavingsRate,
      ),
      strengths: strengths,
      areasToImprove: areasToImprove,
      moneySavingSuggestions: suggestions,
      currencySymbol: symbol,
    );
  }
}
