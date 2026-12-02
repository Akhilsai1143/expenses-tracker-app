import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/app_notification.dart';
import '../models/bill_reminder.dart';
import '../models/financial_goal.dart';
import '../models/monthly_savings.dart';
import '../models/spending_alert.dart';
import '../models/transaction.dart';
import 'database_service.dart';

class AlertAndNotificationService {
  AlertAndNotificationService._();
  static final AlertAndNotificationService instance = AlertAndNotificationService._();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  final Set<String> _notifiedExpenseKeys = <String>{};

  @visibleForTesting
  void Function({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
  })? testNotificationHandler;

  @visibleForTesting
  Future<bool> Function()? testPermissionChecker;

  @visibleForTesting
  void clearNotifiedExpenseCache() {
    _notifiedExpenseKeys.clear();
  }

  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    try {
      await _notifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {},
      );
      _initialized = true;
    } catch (_) {
      // Platform channels not available in tests or some environments
    }
  }

  // ==================== PREFERENCES & PERMISSIONS ====================
  Future<bool> _getBoolSetting(String key, {bool defaultValue = true}) async {
    final val = await DatabaseService.instance.getSetting(key, defaultValue.toString());
    return val == 'true';
  }

  Future<void> setPreference(String key, bool value) async {
    await DatabaseService.instance.setSetting(key, value.toString());
  }

  Future<bool> areAlertsEnabled() => _getBoolSetting('spending_alerts_enabled');
  Future<bool> areBudgetWarningsEnabled() => _getBoolSetting('spending_alerts_enabled');
  Future<bool> areBillRemindersEnabled() => _getBoolSetting('bill_reminders_enabled');
  Future<bool> areExpenseNotificationsEnabled() => _getBoolSetting('expense_notifications_enabled');
  Future<bool> areIncomeNotificationsEnabled() => _getBoolSetting('income_notifications_enabled');
  Future<bool> areLowBalanceAlertsEnabled() => _getBoolSetting('low_balance_alerts_enabled');
  Future<bool> areDailySummaryEnabled() => _getBoolSetting('daily_summary_enabled');
  Future<bool> areUnusualSpendingEnabled() => _getBoolSetting('unusual_spending_enabled');
  Future<bool> areGoalNotificationsEnabled() => _getBoolSetting('goal_notifications_enabled');

  Future<void> setExpenseNotificationsEnabled(bool enabled) =>
      setPreference('expense_notifications_enabled', enabled);

  Future<double> getLowBalanceThreshold() async {
    final raw = await DatabaseService.instance.getSetting('low_balance_threshold', '1000');
    return double.tryParse(raw) ?? 1000.0;
  }

  Future<void> setLowBalanceThreshold(double threshold) async {
    final safe = (threshold.isFinite && threshold >= 0) ? threshold : 0.0;
    await DatabaseService.instance.setSetting('low_balance_threshold', safe.toStringAsFixed(0));
  }

  Future<bool> hasNotificationPermission() async {
    if (testPermissionChecker != null) {
      return testPermissionChecker!();
    }
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    try {
      final status = await Permission.notification.status;
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestNotificationPermissionIfNeeded() async {
    if (testPermissionChecker != null) {
      return testPermissionChecker!();
    }
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    try {
      final status = await Permission.notification.status;
      if (status.isGranted) return true;
      if (status.isPermanentlyDenied) return false;
      final requested = await Permission.notification.request();
      return requested.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<String> _formatAmount(double amount) async {
    final symbol = await DatabaseService.instance.getSetting('currency_symbol', '₹');
    final formattedNumber = NumberFormat('#,##,##0.##', 'en_IN').format(amount);
    return '$symbol$formattedNumber';
  }

  Future<bool> _recordAndDispatch({
    required String title,
    required String message,
    required String type,
    required String channelId,
    required String channelName,
    String? channelDescription,
    required int notificationId,
    String? dedupeKey,
    int? relatedId,
    String? relatedType,
    String? relatedCategory,
    bool dispatchNative = true,
  }) async {
    final insertedId = await DatabaseService.instance.insertNotificationIfAbsent(
      AppNotification(
        title: title,
        message: message,
        type: type,
        createdAt: DateTime.now(),
        relatedId: relatedId,
        relatedType: relatedType,
        relatedCategory: relatedCategory,
        dedupeKey: dedupeKey,
      ),
    );

    if (insertedId == null) {
      return false;
    }

    if (!dispatchNative) return false;
    if (!await hasNotificationPermission()) {
      return false;
    }

    await _showNotification(
      id: notificationId,
      title: title,
      body: message,
      channelId: channelId,
      channelName: channelName,
      channelDescription: channelDescription,
      subText: 'Expense Tracker',
    );
    return true;
  }

  // ==================== EXPENSE & INCOME NOTIFICATIONS ====================
  /// Displays a native phone notification and logs history after an expense is saved.
  Future<bool> notifyExpenseSaved(MoneyTransaction transaction) async {
    if (transaction.type.toLowerCase() != 'expense') return false;
    if (transaction.amount <= 0 || !transaction.amount.isFinite) return false;
    if (!await areExpenseNotificationsEnabled()) return false;

    final baseKey = _buildExpenseDedupeKey(transaction);
    if (_notifiedExpenseKeys.contains(baseKey)) {
      return false;
    }

    final formattedAmount = await _formatAmount(transaction.amount);
    final bank = transaction.bankName?.trim() ?? '';
    final merchant = transaction.merchant?.trim() ?? '';

    late final String title;
    late final String body;

    if (transaction.isAutoDetected) {
      title = 'Expense detected';
      final bankPart = bank.isNotEmpty ? ' from $bank' : '';
      final merchantPart = merchant.isNotEmpty ? ' • $merchant' : '';
      body = '$formattedAmount debited$bankPart and categorized under ${transaction.category}$merchantPart';
    } else {
      title = bank.isNotEmpty
          ? '$formattedAmount debited from $bank'
          : '$formattedAmount debited from your bank';
      body = merchant.isNotEmpty
          ? 'Added to ${transaction.category} category • $merchant'
          : 'Added to ${transaction.category} category';
    }

    final notifId = 30000 + ((transaction.id ?? baseKey.hashCode).abs() % 20000);
    final dispatched = await _recordAndDispatch(
      title: title,
      message: body,
      type: AppNotificationType.expenseRecorded,
      channelId: 'expense_transactions',
      channelName: 'Expense Transactions',
      channelDescription: 'Notifications when an expense transaction is recorded',
      notificationId: notifId,
      dedupeKey: 'expense:$baseKey',
      relatedId: transaction.id,
      relatedType: 'transaction',
      relatedCategory: transaction.category,
    );

    if (_notifiedExpenseKeys.length >= 200) {
      _notifiedExpenseKeys.remove(_notifiedExpenseKeys.first);
    }
    _notifiedExpenseKeys.add(baseKey);
    return dispatched;
  }

  /// Logs history and notifies when an income transaction is saved.
  Future<bool> notifyIncomeReceived(MoneyTransaction transaction) async {
    if (transaction.type.toLowerCase() != 'income') return false;
    if (transaction.amount <= 0 || !transaction.amount.isFinite) return false;
    if (!await areIncomeNotificationsEnabled()) return false;

    final baseKey = _buildExpenseDedupeKey(transaction);
    final formattedAmount = await _formatAmount(transaction.amount);
    final bank = transaction.bankName?.trim() ?? '';
    final merchant = transaction.merchant?.trim() ?? '';
    final sourceDetail = merchant.isNotEmpty ? merchant : bank;

    final body = sourceDetail.isNotEmpty
        ? '$formattedAmount credited to ${transaction.category} • $sourceDetail'
        : '$formattedAmount credited to ${transaction.category}';

    final notifId = 50000 + ((transaction.id ?? baseKey.hashCode).abs() % 20000);
    return _recordAndDispatch(
      title: 'Income received',
      message: body,
      type: AppNotificationType.incomeReceived,
      channelId: 'income_transactions',
      channelName: 'Income Transactions',
      channelDescription: 'Notifications when income is recorded',
      notificationId: notifId,
      dedupeKey: 'income:$baseKey',
      relatedId: transaction.id,
      relatedType: 'transaction',
      relatedCategory: transaction.category,
    );
  }

  String _buildExpenseDedupeKey(MoneyTransaction t) {
    if (t.id != null) return 'id:${t.id}';
    if (t.referenceId != null && t.referenceId!.trim().isNotEmpty) {
      return 'ref:${t.referenceId!.trim()}';
    }
    if (t.rawSms != null && t.rawSms!.trim().isNotEmpty) {
      return 'sms:${t.rawSms!.trim().hashCode}';
    }
    return 'manual:${t.amount}:${t.category}:${t.date.toIso8601String()}';
  }

  // ==================== SMART SPENDING WARNING SYSTEM (50 / 80 / 100 / EXCEEDED) ====================
  Future<SpendingAlert?> evaluateSpendingWarnings({
    required String category,
    required DateTime transactionDate,
  }) async {
    final enabled = await areBudgetWarningsEnabled();
    final now = transactionDate;
    final categoryBudgets = await DatabaseService.instance.getCategoryBudgets();
    final budgetMatch = categoryBudgets.where(
      (b) => b.category.toLowerCase() == category.toLowerCase(),
    );

    final spendingMap = await DatabaseService.instance.getCategorySpending(now.year, now.month);
    final spent = spendingMap[category] ?? 0.0;

    SpendingAlert? triggeredAlert;

    if (budgetMatch.isNotEmpty) {
      final budget = budgetMatch.first.budgetAmount;
      if (budget > 0) {
        final ratio = spent / budget;
        final formattedBudget = await _formatAmount(budget);
        final formattedSpent = await _formatAmount(spent);

        String? thresholdTag;
        String? title;
        String? body;
        int? alertLevel;
        String notifType = AppNotificationType.budgetWarning;

        if (spent > budget) {
          thresholdTag = 'exceeded';
          alertLevel = 3;
          notifType = AppNotificationType.budgetExceeded;
          title = '$category budget exceeded';
          body = 'You spent $formattedSpent against your $formattedBudget $category budget.';
        } else if (ratio >= 1.0) {
          thresholdTag = '100';
          alertLevel = 3;
          title = '$category budget warning';
          body = 'You have used 100% of your $formattedBudget $category budget.';
        } else if (ratio >= 0.80) {
          thresholdTag = '80';
          alertLevel = 2;
          title = '$category budget warning';
          body = 'You have used 80% of your $formattedBudget $category budget.';
        } else if (ratio >= 0.50) {
          thresholdTag = '50';
          alertLevel = 1;
          title = '$category budget warning';
          body = 'You have used 50% of your $formattedBudget $category budget.';
        }

        if (thresholdTag != null && title != null && body != null && alertLevel != null) {
          final dedupeKey = 'budget:$category:${now.year}-${now.month}:$thresholdTag';
          final insertedId = await DatabaseService.instance.insertNotificationIfAbsent(
            AppNotification(
              title: title,
              message: body,
              type: notifType,
              createdAt: DateTime.now(),
              relatedType: 'budget',
              relatedCategory: category,
              dedupeKey: dedupeKey,
            ),
          );

          if (insertedId != null) {
            triggeredAlert = SpendingAlert(
              category: category,
              alertLevel: alertLevel,
              message: body,
              createdAt: DateTime.now(),
            );
            await DatabaseService.instance.insertAlert(triggeredAlert);

            if (enabled && await hasNotificationPermission()) {
              await _showNotification(
                id: alertLevel * 1000 + (category.hashCode.abs() % 1000),
                title: title,
                body: body,
                channelId: 'spending_warnings',
                channelName: 'Spending Warnings',
                channelDescription: 'Category and monthly budget threshold warnings',
                subText: 'Expense Tracker',
              );
            }
          }
        }
      }
    }

    // Overall Monthly Budget check
    if (triggeredAlert == null) {
      final overallBudget = await DatabaseService.instance.getMonthlyBudget();
      final summary = await DatabaseService.instance.getMonthlySummary(now.year, now.month);
      final totalSpent = summary['expense'] ?? 0.0;

      if (overallBudget > 0 && totalSpent > overallBudget) {
        const title = 'Monthly budget exceeded';
        const body = "You're spending more than planned this month. Review your expenses to stay on track.";
        final dedupeKey = 'budget:Overall:${now.year}-${now.month}:exceeded';
        final insertedId = await DatabaseService.instance.insertNotificationIfAbsent(
          AppNotification(
            title: title,
            message: body,
            type: AppNotificationType.budgetExceeded,
            createdAt: DateTime.now(),
            relatedType: 'budget',
            relatedCategory: 'Overall',
            dedupeKey: dedupeKey,
          ),
        );

        if (insertedId != null) {
          triggeredAlert = SpendingAlert(
            category: 'Overall',
            alertLevel: 4,
            message: body,
            createdAt: DateTime.now(),
          );
          await DatabaseService.instance.insertAlert(triggeredAlert);

          if (enabled && await hasNotificationPermission()) {
            await _showNotification(
              id: 4001,
              title: title,
              body: body,
              channelId: 'spending_warnings',
              channelName: 'Spending Warnings',
              channelDescription: 'Category and monthly budget threshold warnings',
              subText: 'Expense Tracker',
            );
          }
        }
      }
    }

    return triggeredAlert;
  }

  // ==================== LOW BALANCE ALERT ====================
  /// Triggers once when available balance drops below threshold; resets only after recovery.
  Future<AppNotification?> evaluateLowBalanceAlert() async {
    if (!await areLowBalanceAlertsEnabled()) return null;

    final threshold = await getLowBalanceThreshold();
    if (threshold <= 0) return null;

    final balance = await DatabaseService.instance.getAvailableBalance();
    final isActive =
        (await DatabaseService.instance.getSetting('low_balance_alert_active', 'false')) == 'true';

    if (balance < threshold) {
      if (isActive) return null;

      await DatabaseService.instance.setSetting('low_balance_alert_active', 'true');
      final String title;
      final String message;
      if (balance < 0) {
        final overdrawn = await _formatAmount(balance.abs());
        title = 'Balance below zero';
        message =
            'Your available balance is now below zero (by $overdrawn). Try to control your upcoming expenses.';
      } else {
        final formattedBalance = await _formatAmount(balance);
        title = 'Low balance alert';
        message =
            'Your available balance is $formattedBalance. Try to control your upcoming expenses.';
      }

      final notif = AppNotification(
        title: title,
        message: message,
        type: AppNotificationType.lowBalance,
        createdAt: DateTime.now(),
        relatedType: 'dashboard',
        dedupeKey: 'low_balance:${DateTime.now().microsecondsSinceEpoch}',
      );

      await _recordAndDispatch(
        title: notif.title,
        message: notif.message,
        type: notif.type,
        channelId: 'low_balance_alerts',
        channelName: 'Low Balance Alerts',
        channelDescription: 'Alerts when available balance falls below threshold',
        notificationId: 70001,
        dedupeKey: notif.dedupeKey,
        relatedType: notif.relatedType,
      );
      return notif;
    } else {
      if (isActive) {
        await DatabaseService.instance.setSetting('low_balance_alert_active', 'false');
      }
      return null;
    }
  }

  // ==================== UNUSUAL SPENDING ALERT ====================
  /// Compares a newly recorded expense against historical category average.
  /// Requires at least 3 prior category expenses to avoid false positives.
  Future<AppNotification?> evaluateUnusualSpending(MoneyTransaction transaction) async {
    if (transaction.type.toLowerCase() != 'expense') return null;
    if (transaction.amount <= 0 || !transaction.amount.isFinite) return null;
    if (!await areUnusualSpendingEnabled()) return null;

    final history = await DatabaseService.instance.getCategoryExpenseAmounts(
      transaction.category,
      excludeTransactionId: transaction.id,
    );
    if (history.length < 3) return null;

    final avg = history.fold<double>(0.0, (s, v) => s + v) / history.length;
    if (avg <= 0) return null;

    final isUnusual = transaction.amount >= avg * 2.0 && (transaction.amount - avg) >= 200;
    if (!isUnusual) return null;

    final formattedAmount = await _formatAmount(transaction.amount);
    const title = 'Unusual spending detected';
    final message =
        'Your ${transaction.category} expense of $formattedAmount is higher than your usual spending.';
    final key = 'unusual:${_buildExpenseDedupeKey(transaction)}';

    final dispatched = await _recordAndDispatch(
      title: title,
      message: message,
      type: AppNotificationType.unusualSpending,
      channelId: 'unusual_spending',
      channelName: 'Unusual Spending Alerts',
      channelDescription: 'Alerts when an expense is significantly higher than usual',
      notificationId: 80000 + ((transaction.id ?? key.hashCode).abs() % 10000),
      dedupeKey: key,
      relatedId: transaction.id,
      relatedType: 'transaction',
      relatedCategory: transaction.category,
    );

    return AppNotification(
      title: title,
      message: message,
      type: AppNotificationType.unusualSpending,
      createdAt: DateTime.now(),
      relatedId: transaction.id,
      relatedType: 'transaction',
      relatedCategory: transaction.category,
      dedupeKey: key,
    ).copyWith(isRead: !dispatched && false);
  }

  // ==================== DAILY SPENDING SUMMARY ====================
  /// Generates at most one daily spending summary per calendar day if expenses > 0.
  Future<AppNotification?> generateDailySpendingSummary({DateTime? date}) async {
    if (!await areDailySummaryEnabled()) return null;

    final target = date ?? DateTime.now();
    final dayStart = DateTime(target.year, target.month, target.day);
    final dayEnd = DateTime(target.year, target.month, target.day, 23, 59, 59);

    final txns = await DatabaseService.instance.getFilteredTransactions(
      type: 'expense',
      startDate: dayStart,
      endDate: dayEnd,
    );

    if (txns.isEmpty) return null;

    double total = 0.0;
    final byCategory = <String, double>{};
    for (final t in txns) {
      total += t.amount;
      byCategory[t.category] = (byCategory[t.category] ?? 0.0) + t.amount;
    }

    if (total <= 0) return null;

    final sortedEntries = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final parts = <String>[];
    for (final entry in sortedEntries.take(4)) {
      final amt = await _formatAmount(entry.value);
      parts.add('${entry.key} $amt');
    }

    final formattedTotal = await _formatAmount(total);
    const title = "Today's spending summary";
    final message = 'You spent $formattedTotal today: ${parts.join(', ')}.';
    final dayKey =
        '${target.year}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';
    final dedupeKey = 'daily_summary:$dayKey';

    final insertedId = await DatabaseService.instance.insertNotificationIfAbsent(
      AppNotification(
        title: title,
        message: message,
        type: AppNotificationType.dailySummary,
        createdAt: DateTime.now(),
        relatedType: 'dashboard',
        dedupeKey: dedupeKey,
      ),
    );

    if (insertedId == null) return null;

    if (await hasNotificationPermission()) {
      await _showNotification(
        id: 60000 + (dayKey.hashCode.abs() % 10000),
        title: title,
        body: message,
        channelId: 'daily_summary',
        channelName: 'Daily Spending Summary',
        channelDescription: 'End-of-day summary of expenses by category',
        subText: 'Expense Tracker',
      );
    }

    return AppNotification(
      id: insertedId,
      title: title,
      message: message,
      type: AppNotificationType.dailySummary,
      createdAt: DateTime.now(),
      relatedType: 'dashboard',
      dedupeKey: dedupeKey,
    );
  }

  // ==================== BILL REMINDERS & GOAL MILESTONES ====================
  Future<void> scheduleBillNotification(BillReminder bill) async {
    if (bill.id == null || bill.isPaid) return;
    if (!await areBillRemindersEnabled()) return;

    final days = bill.daysUntilDue;
    if (days > bill.reminderDaysBefore) return;

    final formattedAmount = await _formatAmount(bill.amount);
    late final String title;
    late final String body;

    if (days < 0) {
      title = 'Bill overdue';
      body = 'Your ${bill.name} bill of $formattedAmount is overdue.';
    } else if (days == 0) {
      title = 'Bill due today';
      body = 'Your ${bill.name} bill of $formattedAmount is due today.';
    } else if (days == 1) {
      title = 'Bill due tomorrow';
      body = 'Your ${bill.name} bill of $formattedAmount is due tomorrow.';
    } else {
      title = 'Upcoming bill reminder';
      body = 'Your ${bill.name} bill of $formattedAmount is due in $days days.';
    }

    final dueKey = bill.dueDate.toIso8601String().substring(0, 10);
    await _recordAndDispatch(
      title: title,
      message: body,
      type: AppNotificationType.billReminder,
      channelId: 'bill_reminders',
      channelName: 'Bill Due Reminders',
      channelDescription: 'Reminders for upcoming and overdue bills',
      notificationId: 20000 + (bill.id! % 10000),
      dedupeKey: 'bill:${bill.id}:$dueKey:$days',
      relatedId: bill.id,
      relatedType: 'bill',
      relatedCategory: bill.category,
    );
  }

  Future<void> cancelBillNotification(int billId) async {
    try {
      await _notifications.cancel(id: 20000 + (billId % 10000));
    } catch (_) {}
  }

  Future<AppNotification?> evaluateGoalMilestones(FinancialGoal goal) async {
    if (goal.id == null || goal.targetAmount <= 0) return null;
    if (!await areGoalNotificationsEnabled()) return null;

    final pct = (goal.currentAmount / goal.targetAmount) * 100;
    int? reachedMilestone;
    for (final m in const [100, 75, 50, 25]) {
      if (pct >= m) {
        reachedMilestone = m;
        break;
      }
    }
    if (reachedMilestone == null) return null;

    final formattedTarget = await _formatAmount(goal.targetAmount);
    final title = reachedMilestone == 100
        ? 'Savings goal achieved'
        : 'Savings goal milestone';
    final message = reachedMilestone == 100
        ? 'Congratulations! You reached your $formattedTarget savings goal.'
        : 'You reached $reachedMilestone% of your ${goal.name} ($formattedTarget) goal.';

    final dedupeKey = 'goal:${goal.id}:$reachedMilestone';
    final insertedId = await DatabaseService.instance.insertNotificationIfAbsent(
      AppNotification(
        title: title,
        message: message,
        type: AppNotificationType.goalMilestone,
        createdAt: DateTime.now(),
        relatedId: goal.id,
        relatedType: 'goal',
        dedupeKey: dedupeKey,
      ),
    );
    if (insertedId == null) return null;

    if (await hasNotificationPermission()) {
      await _showNotification(
        id: 40000 + ((goal.id! * 10 + reachedMilestone) % 10000),
        title: title,
        body: message,
        channelId: 'goal_milestones',
        channelName: 'Savings Goals',
        channelDescription: 'Savings goal milestone and achievement notifications',
        subText: 'Expense Tracker',
      );
    }

    return AppNotification(
      id: insertedId,
      title: title,
      message: message,
      type: AppNotificationType.goalMilestone,
      createdAt: DateTime.now(),
      relatedId: goal.id,
      relatedType: 'goal',
      dedupeKey: dedupeKey,
    );
  }

  Future<void> notifyMonthlySavingsRecorded(MonthlySavings record) async {
    if (record.savedAmount <= 0) return;

    final formattedSaved = await _formatAmount(record.savedAmount);
    final monthName = DateFormat('MMMM').format(DateTime(record.year, record.month));
    const title = 'Monthly savings recorded';
    final message = 'You saved $formattedSaved in $monthName ${record.year}.';
    final dedupeKey = 'monthly_savings:${record.year}-${record.month}';

    await _recordAndDispatch(
      title: title,
      message: message,
      type: AppNotificationType.monthlySavings,
      channelId: 'monthly_savings',
      channelName: 'Monthly Savings',
      channelDescription: 'End-of-month automatic savings notifications',
      notificationId: 90000 + ((record.year * 12 + record.month) % 1000),
      dedupeKey: dedupeKey,
      relatedType: 'monthly_savings',
    );
  }

  Future<void> _showNotification({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    String? channelDescription,
    String? subText,
  }) async {
    if (testNotificationHandler != null) {
      testNotificationHandler!(
        id: id,
        title: title,
        body: body,
        channelId: channelId,
        channelName: channelName,
      );
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) return;

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      subText: subText,
      showWhen: true,
    );
    final details = NotificationDetails(android: androidDetails);

    try {
      await _notifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {}
  }
}
