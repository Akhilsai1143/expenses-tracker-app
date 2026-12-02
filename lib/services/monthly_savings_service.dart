import '../models/category_budget.dart';
import '../models/monthly_savings.dart';
import '../models/transaction.dart';
import 'alert_and_notification_service.dart';
import 'database_service.dart';

class CategorySavingsBreakdown {
  final String category;
  final double? budgetAmount;
  final double spentAmount;

  const CategorySavingsBreakdown({
    required this.category,
    required this.budgetAmount,
    required this.spentAmount,
  });

  bool get hasBudget => budgetAmount != null && budgetAmount! > 0;
  bool get isOverspent => hasBudget && spentAmount > budgetAmount!;
  double get budgetRemaining => hasBudget ? (budgetAmount! - spentAmount).clamp(0.0, double.infinity) : 0.0;
  double get overspentBy => isOverspent ? (spentAmount - budgetAmount!) : 0.0;
}

class MonthlySavingsReport {
  final int year;
  final int month;
  final bool isClosed;
  final double totalIncome;
  final double plannedIncome;
  final double totalExpense;
  final double savedAmount;
  final double overspentAmount;
  final DateTime? recordedAt;
  final List<CategorySavingsBreakdown> categoryBreakdowns;

  const MonthlySavingsReport({
    required this.year,
    required this.month,
    required this.isClosed,
    required this.totalIncome,
    this.plannedIncome = 0.0,
    required this.totalExpense,
    required this.savedAmount,
    required this.overspentAmount,
    this.recordedAt,
    required this.categoryBreakdowns,
  });

  double get netRemaining => totalIncome - totalExpense;
  double get projectedRemaining => plannedIncome - totalExpense;
  bool get isOverspent => overspentAmount > 0;
  bool get isUsingProjectedPreview => !isClosed && totalIncome == 0 && plannedIncome > 0;
  double get effectiveRemaining => isUsingProjectedPreview ? projectedRemaining : netRemaining;
  bool get isDisplayOverspent => isUsingProjectedPreview ? (projectedRemaining < 0) : isOverspent;
}

class CategoryBudgetCheckResult {
  final bool isExceeded;
  final String category;
  final double budgetAmount;
  final double remainingBudget;
  final double expenseAmount;
  final double exceededBy;

  const CategoryBudgetCheckResult({
    required this.isExceeded,
    required this.category,
    required this.budgetAmount,
    required this.remainingBudget,
    required this.expenseAmount,
    required this.exceededBy,
  });

  double get displayRemainingBudget => remainingBudget > 0 ? remainingBudget : 0.0;
}

class MonthlySavingsService {
  MonthlySavingsService._();
  static final MonthlySavingsService instance = MonthlySavingsService._();

  bool _isProcessing = false;

  /// Pure calculation helper: computes a [MonthlySavings] record from monthly totals.
  /// Never produces negative savings; overspending is tracked in [overspentAmount].
  static MonthlySavings calculateRecord({
    required int year,
    required int month,
    required double totalIncome,
    required double totalExpense,
    DateTime? recordedAt,
  }) {
    final remaining = totalIncome - totalExpense;
    final saved = remaining > 0 ? remaining : 0.0;
    final overspent = remaining < 0 ? -remaining : 0.0;
    final status = remaining > 0
        ? 'saved'
        : (remaining < 0 ? 'overspent' : 'even');

    return MonthlySavings(
      year: year,
      month: month,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      savedAmount: saved,
      overspentAmount: overspent,
      status: status,
      recordedAt: recordedAt ?? DateTime.now(),
    );
  }

  /// Processes all completed months strictly before [referenceDate]'s month.
  /// Idempotent: already-recorded months are skipped so history is preserved
  /// and duplicates cannot be created.
  Future<List<MonthlySavings>> processPendingMonths({DateTime? referenceDate}) async {
    if (_isProcessing) return [];
    _isProcessing = true;
    try {
      final now = referenceDate ?? DateTime.now();
      final currentMonthStart = DateTime(now.year, now.month, 1);
      final earliest = await DatabaseService.instance.getEarliestTransactionDate();
      if (earliest == null) return [];

      var cursor = DateTime(earliest.year, earliest.month, 1);
      if (!cursor.isBefore(currentMonthStart)) {
        return [];
      }

      final newlyRecorded = <MonthlySavings>[];
      while (cursor.isBefore(currentMonthStart)) {
        final existing = await DatabaseService.instance.getMonthlySavingsForMonth(
          cursor.year,
          cursor.month,
        );
        if (existing == null) {
          final summary = await DatabaseService.instance.getMonthlySummary(
            cursor.year,
            cursor.month,
          );
          final record = calculateRecord(
            year: cursor.year,
            month: cursor.month,
            totalIncome: summary['income'] ?? 0.0,
            totalExpense: summary['expense'] ?? 0.0,
            recordedAt: now,
          );
          final inserted = await DatabaseService.instance.insertMonthlySavingsIfAbsent(record);
          if (inserted) {
            newlyRecorded.add(record);
            if (record.savedAmount > 0) {
              try {
                await AlertAndNotificationService.instance.notifyMonthlySavingsRecorded(record);
              } catch (_) {}
            }
          }
        }
        cursor = DateTime(cursor.year, cursor.month + 1, 1);
      }

      return newlyRecorded;
    } finally {
      _isProcessing = false;
    }
  }

  /// Builds a full report for [year]/[month], combining persisted savings (if closed)
  /// or live totals (if current/in-progress) with informational category budget breakdowns.
  Future<MonthlySavingsReport> getMonthReport({
    required int year,
    required int month,
    DateTime? referenceDate,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final currentMonthStart = DateTime(now.year, now.month, 1);
    final requestedMonthStart = DateTime(year, month, 1);

    if (requestedMonthStart.isBefore(currentMonthStart)) {
      await processPendingMonths(referenceDate: now);
    }

    final persisted = await DatabaseService.instance.getMonthlySavingsForMonth(year, month);
    final summary = await DatabaseService.instance.getMonthlySummary(year, month);
    final salaryPlan = await DatabaseService.instance.getSalaryPlan(year, month);
    final categorySpending = await DatabaseService.instance.getCategorySpending(year, month);
    final categoryBudgets = await DatabaseService.instance.getCategoryBudgets();

    final double income = persisted?.totalIncome ?? (summary['income'] ?? 0.0);
    final double plannedIncome = salaryPlan.totalIncome;
    final double expense = persisted?.totalExpense ?? (summary['expense'] ?? 0.0);
    final remaining = income - expense;
    final double saved = persisted?.savedAmount ?? (remaining > 0 ? remaining : 0.0);
    final double overspent = persisted?.overspentAmount ?? (remaining < 0 ? -remaining : 0.0);

    final budgetMap = <String, CategoryBudget>{
      for (final b in categoryBudgets) b.category: b,
    };

    final allCategories = <String>{
      ...budgetMap.keys,
      ...categorySpending.keys,
    }.toList()
      ..sort((a, b) => (categorySpending[b] ?? 0).compareTo(categorySpending[a] ?? 0));

    final breakdowns = allCategories.map((cat) {
      final budget = budgetMap[cat]?.budgetAmount;
      final spent = categorySpending[cat] ?? 0.0;
      return CategorySavingsBreakdown(
        category: cat,
        budgetAmount: (budget != null && budget > 0) ? budget : null,
        spentAmount: spent,
      );
    }).toList();

    return MonthlySavingsReport(
      year: year,
      month: month,
      isClosed: persisted != null,
      totalIncome: income,
      plannedIncome: plannedIncome,
      totalExpense: expense,
      savedAmount: saved,
      overspentAmount: overspent,
      recordedAt: persisted?.recordedAt,
      categoryBreakdowns: breakdowns,
    );
  }

  /// Checks whether saving a manual/edited expense would exceed the category budget.
  Future<CategoryBudgetCheckResult?> checkCategoryBudgetExceeded({
    required double newAmount,
    required String newType,
    required String category,
    required DateTime transactionDate,
    MoneyTransaction? existingTransaction,
  }) async {
    if (newType.toLowerCase() != 'expense' || newAmount <= 0 || !newAmount.isFinite) {
      return null;
    }

    final budgets = await DatabaseService.instance.getCategoryBudgets();
    final match = budgets.where((b) => b.category.toLowerCase() == category.toLowerCase());
    if (match.isEmpty) return null;

    final budget = match.first.budgetAmount;
    if (budget <= 0) return null;

    final spendingMap = await DatabaseService.instance.getCategorySpending(
      transactionDate.year,
      transactionDate.month,
    );
    double currentSpent = spendingMap[match.first.category] ?? 0.0;

    if (existingTransaction != null &&
        existingTransaction.type.toLowerCase() == 'expense' &&
        existingTransaction.category.toLowerCase() == category.toLowerCase() &&
        existingTransaction.date.year == transactionDate.year &&
        existingTransaction.date.month == transactionDate.month) {
      currentSpent = (currentSpent - existingTransaction.amount).clamp(0.0, double.infinity);
      if (newAmount <= existingTransaction.amount) {
        // Decreasing or keeping an already-saved expense the same should not nag again.
        return CategoryBudgetCheckResult(
          isExceeded: false,
          category: category,
          budgetAmount: budget,
          remainingBudget: budget - currentSpent,
          expenseAmount: newAmount,
          exceededBy: 0.0,
        );
      }
    }

    final remaining = budget - currentSpent;
    final projectedSpent = currentSpent + newAmount;
    final isExceeded = projectedSpent > budget;
    final exceededBy = isExceeded ? (projectedSpent - budget) : 0.0;

    return CategoryBudgetCheckResult(
      isExceeded: isExceeded,
      category: category,
      budgetAmount: budget,
      remainingBudget: remaining,
      expenseAmount: newAmount,
      exceededBy: exceededBy,
    );
  }
}
