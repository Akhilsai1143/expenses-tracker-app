class MonthEndForecast {
  final int year;
  final int month;
  final int daysElapsed;
  final int totalDaysInMonth;
  final int daysRemaining;
  final double currentExpenses;
  final double plannedIncome;
  final double averageDailySpend;
  final double projectedTotalExpense;
  final double projectedSavingsOrOverspend;
  final double safeDailyPace;
  final double remainingBudget;
  final bool isOverspendingProjected;
  final double paceRatio;

  const MonthEndForecast({
    required this.year,
    required this.month,
    required this.daysElapsed,
    required this.totalDaysInMonth,
    required this.daysRemaining,
    required this.currentExpenses,
    required this.plannedIncome,
    required this.averageDailySpend,
    required this.projectedTotalExpense,
    required this.projectedSavingsOrOverspend,
    required this.safeDailyPace,
    required this.remainingBudget,
    required this.isOverspendingProjected,
    required this.paceRatio,
  });

  factory MonthEndForecast.calculate({
    required int year,
    required int month,
    required double currentExpenses,
    required double plannedIncome,
    DateTime? currentDate,
  }) {
    final now = currentDate ?? DateTime.now();
    final totalDays = DateTime(year, month + 1, 0).day;
    final isCurrentMonth = (now.year == year && now.month == month);

    final daysElapsed = isCurrentMonth ? now.day.clamp(1, totalDays) : totalDays;
    final daysRemaining = isCurrentMonth ? (totalDays - daysElapsed) : 0;

    final avgDaily = daysElapsed > 0 ? (currentExpenses / daysElapsed) : 0.0;
    final projectedTotal = isCurrentMonth
        ? currentExpenses + (avgDaily * daysRemaining)
        : currentExpenses;

    final remainingBudget = plannedIncome - currentExpenses;
    final projectedSavings = plannedIncome - projectedTotal;

    final safeDailyPace = (isCurrentMonth && daysRemaining > 0 && remainingBudget > 0)
        ? (remainingBudget / daysRemaining)
        : 0.0;

    final isOverspend = plannedIncome > 0 && projectedTotal > plannedIncome;
    final paceRatio = plannedIncome > 0 ? (projectedTotal / plannedIncome) : 0.0;

    return MonthEndForecast(
      year: year,
      month: month,
      daysElapsed: daysElapsed,
      totalDaysInMonth: totalDays,
      daysRemaining: daysRemaining,
      currentExpenses: currentExpenses,
      plannedIncome: plannedIncome,
      averageDailySpend: avgDaily,
      projectedTotalExpense: projectedTotal,
      projectedSavingsOrOverspend: projectedSavings,
      safeDailyPace: safeDailyPace,
      remainingBudget: remainingBudget,
      isOverspendingProjected: isOverspend,
      paceRatio: paceRatio,
    );
  }

  String get paceStatusLabel {
    if (plannedIncome <= 0) return 'No budget set';
    if (isOverspendingProjected) {
      final overBy = (projectedTotalExpense - plannedIncome);
      return 'Projected overspend: ₹${overBy.toStringAsFixed(0)}';
    }
    if (daysRemaining == 0) return 'Month complete';
    final surplus = projectedSavingsOrOverspend;
    return 'Projected savings: ₹${surplus.toStringAsFixed(0)}';
  }
}
