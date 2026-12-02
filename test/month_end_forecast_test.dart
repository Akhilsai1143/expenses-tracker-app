import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/models/month_end_forecast.dart';

void main() {
  group('Month-End Spending Forecast & Velocity Tracking Tests', () {
    test('Calculates velocity and projected overspend correctly at mid-month', () {
      final forecast = MonthEndForecast.calculate(
        year: 2026,
        month: 11, // November has 30 days
        currentExpenses: 12000,
        plannedIncome: 20000,
        currentDate: DateTime(2026, 11, 15), // Day 15
      );

      expect(forecast.totalDaysInMonth, 30);
      expect(forecast.daysElapsed, 15);
      expect(forecast.daysRemaining, 15);
      expect(forecast.averageDailySpend, 800.0); // 12000 / 15
      expect(forecast.projectedTotalExpense, 24000.0); // 12000 + (800 * 15)
      expect(forecast.projectedSavingsOrOverspend, -4000.0); // 20000 - 24000
      expect(forecast.isOverspendingProjected, true);
      // Safe daily pace: remaining budget (8000) / 15 days = 533.33
      expect(forecast.safeDailyPace, closeTo(533.33, 0.01));
      expect(forecast.paceStatusLabel, contains('overspend'));
    });

    test('Identifies projected savings when projected expense is below budget', () {
      final forecast = MonthEndForecast.calculate(
        year: 2026,
        month: 11,
        currentExpenses: 8000,
        plannedIncome: 24000,
        currentDate: DateTime(2026, 11, 15),
      );

      expect(forecast.averageDailySpend, closeTo(533.33, 0.01)); // 8000 / 15
      expect(forecast.projectedTotalExpense, closeTo(16000.0, 0.01)); // 8000 + (533.33 * 15)
      expect(forecast.isOverspendingProjected, false);
      expect(forecast.projectedSavingsOrOverspend, closeTo(8000.0, 0.01));
      expect(forecast.safeDailyPace, closeTo(1066.67, 0.01)); // (24000 - 8000) / 15
      expect(forecast.paceStatusLabel, contains('savings'));
    });

    test('Handles Day 1 clamped elapsed days without division by zero', () {
      final forecast = MonthEndForecast.calculate(
        year: 2026,
        month: 11,
        currentExpenses: 500,
        plannedIncome: 15000,
        currentDate: DateTime(2026, 11, 1),
      );

      expect(forecast.daysElapsed, 1);
      expect(forecast.daysRemaining, 29);
      expect(forecast.averageDailySpend, 500.0);
      expect(forecast.projectedTotalExpense, 15000.0); // 500 + (500 * 29)
      expect(forecast.isOverspendingProjected, false);
    });

    test('Handles month-end (0 days remaining) gracefully', () {
      final forecast = MonthEndForecast.calculate(
        year: 2026,
        month: 11,
        currentExpenses: 19500,
        plannedIncome: 20000,
        currentDate: DateTime(2026, 11, 30),
      );

      expect(forecast.daysElapsed, 30);
      expect(forecast.daysRemaining, 0);
      expect(forecast.projectedTotalExpense, 19500.0);
      expect(forecast.safeDailyPace, 0.0);
      expect(forecast.isOverspendingProjected, false);
      expect(forecast.paceStatusLabel, 'Month complete');
    });
  });
}
