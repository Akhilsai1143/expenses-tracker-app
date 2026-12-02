import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/bill_reminder.dart';
import '../models/financial_goal.dart';
import '../models/month_end_forecast.dart';
import '../models/spending_alert.dart';
import '../models/transaction.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../services/sms_detector_service.dart';
import '../services/theme_service.dart';
import '../theme/app_theme.dart';
import '../utils/currency_helper.dart';
import '../widgets/category_confirmation_sheet.dart';
import '../widgets/category_icon_badge.dart';
import '../widgets/status_view.dart';
import '../widgets/theme_picker_sheet.dart';
import '../widgets/transaction_tile.dart';
import 'financial_calendar_screen.dart';
import 'notification_center_screen.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_form_screen.dart';

class DashboardTab extends StatefulWidget {
  final int refreshTrigger;
  final VoidCallback onAdd;
  final VoidCallback? onDataChanged;
  final VoidCallback onNavigateToTransactions;
  final VoidCallback onNavigateToBudgets;
  final VoidCallback onNavigateToBills;
  final VoidCallback onNavigateToGoals;

  const DashboardTab({
    super.key,
    this.refreshTrigger = 0,
    required this.onAdd,
    this.onDataChanged,
    required this.onNavigateToTransactions,
    required this.onNavigateToBudgets,
    required this.onNavigateToBills,
    required this.onNavigateToGoals,
  });

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  late Future<_DashboardData> _future;
  bool _scanningSms = false;

  @override
  void initState() {
    super.initState();
    _future = _loadData();
  }

  @override
  void didUpdateWidget(covariant DashboardTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _refresh();
    }
  }

  Future<_DashboardData> _loadData() async {
    final now = DateTime.now();

    final results = await Future.wait<dynamic>([
      DatabaseService.instance.getTransactions(),
      DatabaseService.instance.getMonthlySummary(now.year, now.month),
      DatabaseService.instance.getCategorySpending(now.year, now.month),
      DatabaseService.instance.getCategoryBudgets(),
      DatabaseService.instance.getSalaryPlanningSummary(now.year, now.month),
      DatabaseService.instance.getBills(isPaid: false),
      DatabaseService.instance.getGoals(),
      DatabaseService.instance.getRecentAlerts(limit: 3),
      DatabaseService.instance.getUnreadAlertCount(),
      DatabaseService.instance.getAvailableBalance(),
    ]);

    final transactions = results[0] as List<MoneyTransaction>;
    final summary = results[1] as Map<String, double>;
    final categorySpending = results[2] as Map<String, double>;
    final categoryBudgets = results[3] as List<dynamic>;
    final planningSummary = results[4] as Map<String, dynamic>;
    final unpaidBills = results[5] as List<BillReminder>;
    final goals = results[6] as List<FinancialGoal>;
    final alerts = results[7] as List<SpendingAlert>;
    final unreadAlertCount = results[8] as int;
    final availableBalance = results[9] as double;

    final upcomingBills =
        unpaidBills.where((b) => !b.isOverdue && b.daysUntilDue <= 7).toList();
    final overdueBills = unpaidBills.where((b) => b.isOverdue).toList();

    final totalPlannedIncome = (planningSummary['total_income'] as num?)?.toDouble() ?? 0.0;
    final expense = summary['expense'] ?? 0.0;

    final forecast = MonthEndForecast.calculate(
      year: now.year,
      month: now.month,
      currentExpenses: expense,
      plannedIncome: totalPlannedIncome,
    );

    final insights = await DatabaseService.instance.getSmartInsights(
      now.year,
      now.month,
      overdueBillsCache: overdueBills,
      upcomingBillsCache: upcomingBills,
      currentSpendingCache: categorySpending,
      categoryBudgetsCache: categoryBudgets.cast(),
      goalsCache: goals,
      forecastCache: forecast,
    );

    final todayStart = DateTime(now.year, now.month, now.day);
    final todaySpent = transactions
        .where((t) =>
            t.type == 'expense' &&
            (t.date.isAfter(todayStart) || t.date.isAtSameMomentAs(todayStart)))
        .fold<double>(0, (s, t) => s + t.amount);

    return _DashboardData(
      transactions: transactions,
      income: summary['income'] ?? 0.0,
      expense: expense,
      balance: availableBalance,
      todaySpent: todaySpent,
      totalPlannedIncome: totalPlannedIncome,
      unallocated: (planningSummary['unallocated'] as num?)?.toDouble() ?? 0.0,
      categorySpending: categorySpending,
      upcomingBills: upcomingBills,
      overdueBills: overdueBills,
      goals: goals,
      recentAlerts: alerts,
      unreadAlertCount: unreadAlertCount,
      insights: insights,
      forecast: forecast,
    );
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _future = _loadData();
    });
  }

  Future<void> _scanSmsNow() async {
    setState(() => _scanningSms = true);
    try {
      final result = await SmsDetectorService.instance.scanAndImport();
      if (!mounted) return;
      setState(() => _scanningSms = false);

      if (result.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.errorMessage!),
            backgroundColor: Colors.orange.shade800,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        if (result.newlyImported > 0) {
          _refresh();
          widget.onDataChanged?.call();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.newlyImported > 0
                  ? '✅ Auto-imported ${result.newlyImported} new transaction${result.newlyImported == 1 ? '' : 's'}!'
                  : 'No new transactions found (${result.duplicatesSkipped} duplicate${result.duplicatesSkipped == 1 ? '' : 's'} skipped).',
            ),
            backgroundColor: const Color(0xFF166534),
            behavior: SnackBarBehavior.floating,
          ),
        );

        if (result.pendingConfirmations.isNotEmpty) {
          final confirmed = await showCategoryConfirmationSheet(
            context,
            transaction: result.pendingConfirmations.first,
          );
          if (confirmed == true && mounted) {
            _refresh();
            widget.onDataChanged?.call();
          }
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _scanningSms = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not complete SMS scan. Please try again.'),
          backgroundColor: Colors.orange.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openTransactionDetails(MoneyTransaction t) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionDetailSheet(
        transaction: t,
        onEdit: () async {
          final res = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => TransactionFormScreen(transaction: t)),
          );
          if (!mounted) return;
          if (res == true) {
            _refresh();
            widget.onDataChanged?.call();
          }
        },
        onDelete: () async {
          final confirm = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Delete Transaction?'),
              content: Text('Delete "${t.title}" permanently?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ],
            ),
          );
          if (confirm == true && t.id != null) {
            try {
              await DatabaseService.instance.deleteTransaction(t.id!);
              if (!mounted) return;
              _refresh();
              widget.onDataChanged?.call();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Transaction deleted')),
              );
            } catch (_) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Could not delete transaction. Please try again.')),
              );
            }
          }
        },
      ),
    );
  }

  String _formatCurrency(double amount, bool hideBalances) {
    return CurrencyHelper.formatMasked(amount, hide: hideBalances);
  }

  BoxDecoration _cardDecoration(ThemeData theme, bool isDark, {double radius = 20}) {
    return BoxDecoration(
      color: theme.cardColor,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: isDark
            ? theme.colorScheme.outlineVariant.withOpacity(0.5)
            : theme.colorScheme.outlineVariant,
      ),
      boxShadow: isDark
          ? null
          : [
              BoxShadow(
                color: Colors.black.withOpacity(0.025),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    return ValueListenableBuilder<bool>(
      valueListenable: PrivacyService.instance.hideBalancesNotifier,
      builder: (context, hideBalances, _) {
        return RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<_DashboardData>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: MediaQuery.sizeOf(context).height * 0.72,
                      child: AppErrorView(
                        title: 'Unable to load dashboard',
                        message: 'We ran into an issue loading your local financial data. Please try again.',
                        onRetry: _refresh,
                      ),
                    ),
                  ],
                );
              }

              final data = snapshot.data ??
                  _DashboardData(
                    transactions: const [],
                    income: 0,
                    expense: 0,
                    balance: 0,
                    todaySpent: 0,
                    totalPlannedIncome: 25000,
                    unallocated: 0,
                    categorySpending: const {},
                    upcomingBills: const [],
                    overdueBills: const [],
                    goals: const [],
                    recentAlerts: const [],
                    unreadAlertCount: 0,
                    insights: const [],
                    forecast: MonthEndForecast.calculate(
                      year: now.year,
                      month: now.month,
                      currentExpenses: 0,
                      plannedIncome: 25000,
                    ),
                  );

              final remainingBudget = data.totalPlannedIncome - data.expense;
              final budgetRatio = data.totalPlannedIncome <= 0
                  ? 0.0
                  : (data.expense / data.totalPlannedIncome).clamp(0.0, 1.0);
              final isBudgetOver = data.expense > data.totalPlannedIncome;

              final theme = Theme.of(context);
              final isDark = theme.brightness == Brightness.dark;
              final onSurface = theme.colorScheme.onSurface;

              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
                children: [
                  // 1. Header with Title & Action Controls
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat('EEEE, d MMMM').format(now),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Dashboard',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                                color: onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Header Action Buttons (Theme Switcher, Notification Bell, Scan SMS)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ValueListenableBuilder<AppThemeMode>(
                            valueListenable: ThemeService.instance.themeModeNotifier,
                            builder: (context, currentMode, _) {
                              IconData iconData;
                              switch (currentMode) {
                                case AppThemeMode.light:
                                  iconData = Icons.light_mode_rounded;
                                  break;
                                case AppThemeMode.dark:
                                  iconData = Icons.dark_mode_rounded;
                                  break;
                                case AppThemeMode.amoled:
                                  iconData = Icons.contrast_rounded;
                                  break;
                                case AppThemeMode.system:
                                  iconData = Icons.brightness_auto_rounded;
                                  break;
                              }

                              return IconButton(
                                tooltip: 'Appearance & Theme',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  iconData,
                                  size: 24,
                                  color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F172A),
                                ),
                                onPressed: () => showAppThemePicker(context),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: 'Notification Center',
                            visualDensity: VisualDensity.compact,
                            icon: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  Icons.notifications_outlined,
                                  size: 24,
                                  color: onSurface,
                                ),
                                if (data.unreadAlertCount > 0)
                                  Positioned(
                                    top: -2,
                                    right: -2,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                      ),
                                      constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                                      child: Text(
                                        '${data.unreadAlertCount > 9 ? '9+' : data.unreadAlertCount}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 8,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => NotificationCenterScreen(onDataChanged: _refresh),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: _scanningSms ? null : _scanSmsNow,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF065F46).withOpacity(0.25)
                                    : const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF059669).withOpacity(0.5)
                                      : const Color(0xFFA7F3D0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_scanningSms)
                                    const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF10B981),
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.sync_rounded,
                                      size: 15,
                                      color: Color(0xFF10B981),
                                    ),
                                  const SizedBox(width: 5),
                                  const Text(
                                    'Scan SMS',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // 2. Active Spending Alert Banner (if any recent alert)
                  if (data.recentAlerts.isNotEmpty) ...[
                    Builder(
                      builder: (context) {
                        final isHighAlert = data.recentAlerts.first.alertLevel >= 3;
                        final bg = isHighAlert
                            ? (isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2))
                            : (isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB));
                        final border = isHighAlert
                            ? (isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5))
                            : (isDark ? const Color(0xFF92400E) : const Color(0xFFFCD34D));
                        final textCol = isHighAlert
                            ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B))
                            : (isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E));
                        final iconCol = isHighAlert
                            ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
                            : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706));

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: border),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isHighAlert ? Icons.warning_rounded : Icons.notifications_active_rounded,
                                color: iconCol,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  data.recentAlerts.first.message,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: textCol,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 3. Total Balance & Remaining Budget Hero Card
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF134E4A), Color(0xFF0D9488)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0D9488).withOpacity(0.28),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Flexible(
                              child: Text(
                                'MONTHLY REMAINING BUDGET',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                DateFormat('MMMM yyyy').format(now),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _formatCurrency(remainingBudget, hideBalances),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: hideBalances ? 'Show balances' : 'Hide balances',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => PrivacyService.instance.toggleHideBalances(),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(
                                    hideBalances ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                    size: 22,
                                    color: Colors.white.withOpacity(0.95),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _incomeExpenseCard(
                                title: data.income > 0 ? 'Monthly Income' : 'Planned Income',
                                amount: data.income > 0 ? data.income : data.totalPlannedIncome,
                                isIncome: true,
                                hideBalances: hideBalances,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _incomeExpenseCard(
                                title: 'Total Spent',
                                amount: data.expense,
                                isIncome: false,
                                hideBalances: hideBalances,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'Available Balance: ${hideBalances ? '••••••' : (data.balance >= 0 ? CurrencyHelper.formatCompact(data.balance) : '-${CurrencyHelper.formatCompact(data.balance.abs())}')}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Today: ${CurrencyHelper.formatMasked(data.todaySpent, hide: hideBalances, compact: true)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 4. Quick Action Shortcuts Bar (Add, Calendar, Budgets, Bills)
                  Row(
                    children: [
                      _quickActionPill(
                        icon: Icons.add_rounded,
                        label: 'Add Expense',
                        color: const Color(0xFF059669),
                        bgColor: const Color(0xFFECFDF5),
                        onTap: widget.onAdd,
                      ),
                      const SizedBox(width: 8),
                      _quickActionPill(
                        icon: Icons.calendar_month_rounded,
                        label: 'Calendar',
                        color: const Color(0xFFD97706),
                        bgColor: const Color(0xFFFEF3C7),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FinancialCalendarScreen(onDataChanged: () {
                                _refresh();
                                widget.onDataChanged?.call();
                              }),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      _quickActionPill(
                        icon: Icons.pie_chart_rounded,
                        label: 'Budgets',
                        color: const Color(0xFF2563EB),
                        bgColor: const Color(0xFFEFF6FF),
                        onTap: widget.onNavigateToBudgets,
                      ),
                      const SizedBox(width: 8),
                      _quickActionPill(
                        icon: Icons.receipt_long_rounded,
                        label: 'Bills',
                        color: const Color(0xFF7C3AED),
                        bgColor: const Color(0xFFF5F3FF),
                        onTap: widget.onNavigateToBills,
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // 5. Monthly Budget Progress Overview
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: _cardDecoration(theme, isDark),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                'Monthly Budget Progress',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${(budgetRatio * 100).toStringAsFixed(0)}% spent',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isBudgetOver ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: budgetRatio,
                            minHeight: 10,
                            backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF1F5F9),
                            color: isBudgetOver
                                ? const Color(0xFFEF4444)
                                : (budgetRatio >= 0.9
                                    ? const Color(0xFFEF4444)
                                    : (budgetRatio >= 0.75 ? const Color(0xFFF59E0B) : const Color(0xFF10B981))),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                'Spent: ${_formatCurrency(data.expense, hideBalances)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Budget: ${_formatCurrency(data.totalPlannedIncome, hideBalances)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: onSurface.withOpacity(0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Pending Category Confirmation Section (First-Time Unknown Sources)
                  if (data.transactions.any((t) => t.source == 'sms' && t.note.contains('Needs Review'))) ...[
                    Builder(
                      builder: (context) {
                        final pending = data.transactions
                            .where((t) => t.source == 'sms' && t.note.contains('Needs Review'))
                            .toList();
                        final firstPending = pending.first;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark ? const Color(0xFF92400E) : const Color(0xFFFCD34D),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD97706).withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.help_outline_rounded,
                                  color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${pending.length} ${pending.length == 1 ? 'payment needs' : 'payments need'} category confirmation',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_formatCurrency(firstPending.amount, hideBalances)} • ${firstPending.merchant ?? 'Unknown source'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFD97706),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  minimumSize: Size.zero,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: () async {
                                  final saved = await showCategoryConfirmationSheet(
                                    context,
                                    transaction: firstPending,
                                  );
                                  if (saved == true && mounted) {
                                    _refresh();
                                    widget.onDataChanged?.call();
                                  }
                                },
                                child: const Text(
                                  'Categorize',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],

                  // 6. Recent Transactions Section (Prioritized for quick access)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Recent Transactions',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onNavigateToTransactions,
                        child: const Text('View All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  if (data.transactions.isEmpty)
                    AppEmptyView(
                      icon: Icons.receipt_long_rounded,
                      title: 'No transactions yet',
                      subtitle: 'Tap "Scan SMS" to automatically detect bank alerts, or tap "+ Add Transaction" to record one.',
                    )
                  else
                    ...data.transactions.take(5).map(
                          (t) => ModernTransactionTile(
                            transaction: t,
                            hideAmount: hideBalances,
                            onTap: () => _openTransactionDetails(t),
                          ),
                        ),

                  const SizedBox(height: 16),

                  // 7. Upcoming / Overdue Bills Section
                  if (data.overdueBills.isNotEmpty || data.upcomingBills.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Bill Reminders',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: widget.onNavigateToBills,
                          child: const Text('View All'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    if (data.overdueBills.isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(14),
                          border: isDark ? Border.all(color: const Color(0xFF991B1B)) : null,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: isDark ? const Color(0xFFF87171) : Colors.red,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${data.overdueBills.length} Overdue ${data.overdueBills.length == 1 ? 'Bill' : 'Bills'}: ${data.overdueBills.first.name} (${_formatCurrency(data.overdueBills.first.amount, hideBalances)})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? const Color(0xFFFCA5A5) : Colors.red,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    ...data.upcomingBills.take(2).map(
                          (bill) => Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: _cardDecoration(theme, isDark, radius: 16),
                            child: Row(
                              children: [
                                CategoryIconBadge(
                                  categoryName: bill.category,
                                  size: 36,
                                  iconSize: 18,
                                  borderRadius: 12,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        bill.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: onSurface,
                                        ),
                                      ),
                                      Text(
                                        bill.statusText,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF0D9488),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _formatCurrency(bill.amount, hideBalances),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    const SizedBox(height: 16),
                  ],

                  // 8. Month-End Spending Velocity & Forecast Card
                  _monthEndForecastCard(data.forecast, context, hideBalances),

                  const SizedBox(height: 16),

                  // 9. Smart Financial Insights Card
                  if (data.insights.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: _cardDecoration(theme, isDark),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.auto_awesome_rounded, color: Color(0xFF0D9488), size: 18),
                              const SizedBox(width: 8),
                              Text(
                                'Smart Insights',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: onSurface,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ...data.insights.map(
                            (insight) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '• ',
                                    style: TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.bold),
                                  ),
                                  Expanded(
                                    child: Text(
                                      insight,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: onSurface.withOpacity(0.85),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // 10. Financial Goals Progress Mini Card
                  if (data.goals.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Savings Target',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                        ),
                        TextButton(onPressed: widget.onNavigateToGoals, child: const Text('View All')),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: _cardDecoration(theme, isDark, radius: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  data.goals.first.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${(data.goals.first.progressRatio * 100).round()}%',
                                style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0D9488)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: data.goals.first.progressRatio,
                              minHeight: 8,
                              backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF1F5F9),
                              color: const Color(0xFF10B981),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Saved ${_formatCurrency(data.goals.first.currentAmount, hideBalances)} of ${_formatCurrency(data.goals.first.targetAmount, hideBalances)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _quickActionPill({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Material(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark ? color.withOpacity(0.18) : bgColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthEndForecastCard(MonthEndForecast forecast, BuildContext context, bool hideBalances) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isOverspend = forecast.isOverspendingProjected;
    final statusColor = isOverspend ? const Color(0xFFEF4444) : const Color(0xFF10B981);
    final statusBg = isOverspend
        ? (isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2))
        : (isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5));
    final statusBorder = isOverspend
        ? (isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5))
        : (isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0));

    final pacePct = (forecast.daysElapsed / forecast.totalDaysInMonth).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(theme, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D9488).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.auto_graph_rounded,
                        color: Color(0xFF0D9488),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Month-End Forecast',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            'Spending Velocity & Pace Tracker',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _showForecastDetailsModal(context, forecast, hideBalances),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Colors.grey.shade400,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PROJECTED MONTH SPEND',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey.shade500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatCurrency(forecast.projectedTotalExpense, hideBalances),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isOverspend ? const Color(0xFFEF4444) : theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isOverspend ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
                      size: 14,
                      color: statusColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isOverspend ? 'Pace Alert' : 'On Track',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pacePct,
              minHeight: 6,
              backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                isOverspend ? const Color(0xFFEF4444) : const Color(0xFF0D9488),
              ),
            ),
          ),

          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Current: ${_formatCurrency(forecast.averageDailySpend, hideBalances)}/day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Safe Pace: ${_formatCurrency(forecast.safeDailyPace, hideBalances)}/day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0D9488),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showForecastDetailsModal(BuildContext context, MonthEndForecast forecast, bool hideBalances) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D9488).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.auto_graph_rounded, color: Color(0xFF0D9488), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Spending Forecast Analysis',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          'Calculated based on daily spending velocity',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _forecastDetailRow(
                'Days in Month',
                '${forecast.daysElapsed} elapsed / ${forecast.daysRemaining} remaining',
                Icons.calendar_today_rounded,
                theme,
              ),
              const Divider(height: 20),
              _forecastDetailRow(
                'Planned Monthly Budget',
                _formatCurrency(forecast.plannedIncome, hideBalances),
                Icons.account_balance_wallet_rounded,
                theme,
              ),
              const Divider(height: 20),
              _forecastDetailRow(
                'Spent So Far',
                _formatCurrency(forecast.currentExpenses, hideBalances),
                Icons.shopping_bag_outlined,
                theme,
              ),
              const Divider(height: 20),
              _forecastDetailRow(
                'Average Daily Velocity',
                '${_formatCurrency(forecast.averageDailySpend, hideBalances)} / day',
                Icons.speed_rounded,
                theme,
              ),
              const Divider(height: 20),
              _forecastDetailRow(
                'Projected Month-End Total',
                _formatCurrency(forecast.projectedTotalExpense, hideBalances),
                Icons.trending_up_rounded,
                theme,
                highlightColor: forecast.isOverspendingProjected ? const Color(0xFFEF4444) : const Color(0xFF10B981),
              ),
              const Divider(height: 20),
              _forecastDetailRow(
                'Recommended Safe Pace',
                '${_formatCurrency(forecast.safeDailyPace, hideBalances)} / day',
                Icons.shield_outlined,
                theme,
                highlightColor: const Color(0xFF0D9488),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: forecast.isOverspendingProjected
                      ? (isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2))
                      : (isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5)),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: forecast.isOverspendingProjected
                        ? (isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5))
                        : (isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      forecast.isOverspendingProjected ? Icons.warning_rounded : Icons.tips_and_updates_rounded,
                      color: forecast.isOverspendingProjected
                          ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
                          : (isDark ? const Color(0xFF34D399) : const Color(0xFF059669)),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        forecast.isOverspendingProjected
                            ? 'To stay within budget, limit your spending to ${_formatCurrency(forecast.safeDailyPace, hideBalances)}/day for the remaining ${forecast.daysRemaining} days.'
                            : 'You are on track to save ${_formatCurrency(forecast.projectedSavingsOrOverspend, hideBalances)} by month-end at your current spending pace.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: forecast.isOverspendingProjected
                              ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B))
                              : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46)),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _forecastDetailRow(String label, String value, IconData icon, ThemeData theme, {Color? highlightColor}) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey.shade500),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: theme.colorScheme.onSurface.withOpacity(0.7)),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: highlightColor ?? theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _incomeExpenseCard({
    required String title,
    required double amount,
    required bool isIncome,
    required bool hideBalances,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: isIncome ? const Color(0xFF10B981) : const Color(0xFFEF4444),
            child: Icon(
              isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
              size: 14,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w500),
                ),
                Text(
                  CurrencyHelper.formatMasked(amount, hide: hideBalances, compact: true),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardData {
  final List<MoneyTransaction> transactions;
  final double income;
  final double expense;
  final double balance;
  final double todaySpent;
  final double totalPlannedIncome;
  final double unallocated;
  final Map<String, double> categorySpending;
  final List<BillReminder> upcomingBills;
  final List<BillReminder> overdueBills;
  final List<FinancialGoal> goals;
  final List<SpendingAlert> recentAlerts;
  final int unreadAlertCount;
  final List<String> insights;
  final MonthEndForecast forecast;

  const _DashboardData({
    required this.transactions,
    required this.income,
    required this.expense,
    required this.balance,
    required this.todaySpent,
    required this.totalPlannedIncome,
    required this.unallocated,
    required this.categorySpending,
    required this.upcomingBills,
    required this.overdueBills,
    required this.goals,
    required this.recentAlerts,
    required this.unreadAlertCount,
    required this.insights,
    required this.forecast,
  });
}
