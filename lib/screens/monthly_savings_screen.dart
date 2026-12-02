import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/database_service.dart';
import '../services/monthly_savings_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/category_icon_badge.dart';
import '../widgets/status_view.dart';

class MonthlySavingsScreen extends StatefulWidget {
  const MonthlySavingsScreen({super.key});

  @override
  State<MonthlySavingsScreen> createState() => _MonthlySavingsScreenState();
}

class _MonthlySavingsScreenState extends State<MonthlySavingsScreen> {
  late DateTime _selectedMonth;
  late Future<_SavingsViewData> _future;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _future = _load();
  }

  Future<_SavingsViewData> _load() async {
    await MonthlySavingsService.instance.processPendingMonths();
    final report = await MonthlySavingsService.instance.getMonthReport(
      year: _selectedMonth.year,
      month: _selectedMonth.month,
    );
    final totalAccumulated = await DatabaseService.instance.getTotalAccumulatedSavings();
    final availableBalance = await DatabaseService.instance.getAvailableBalance();

    return _SavingsViewData(
      report: report,
      totalAccumulatedSavings: totalAccumulated,
      availableBalance: availableBalance,
    );
  }

  void _changeMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta, 1);
    final now = DateTime.now();
    final currentMonthStart = DateTime(now.year, now.month, 1);
    if (next.isAfter(currentMonthStart)) return;

    setState(() {
      _selectedMonth = next;
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Monthly Savings',
          style: TextStyle(fontWeight: FontWeight.w800, color: onSurface),
        ),
      ),
      body: Column(
        children: [
          // Month & Year Selector
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? theme.colorScheme.outlineVariant.withOpacity(0.5)
                      : theme.colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Previous Month',
                    icon: const Icon(Icons.chevron_left_rounded, size: 24),
                    onPressed: () => _changeMonth(-1),
                  ),
                  Column(
                    children: [
                      Text(
                        DateFormat('MMMM yyyy').format(_selectedMonth),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      Text(
                        isCurrentMonth ? 'Current Month (In Progress)' : 'Completed Month',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: onSurface.withOpacity(0.6),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Next Month',
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: isCurrentMonth
                          ? onSurface.withOpacity(0.25)
                          : onSurface,
                    ),
                    onPressed: isCurrentMonth ? null : () => _changeMonth(1),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                setState(() {
                  _future = _load();
                });
                await _future;
              },
              child: FutureBuilder<_SavingsViewData>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.6,
                          child: AppErrorView(
                            title: 'Unable to load savings',
                            message: 'Could not load monthly savings report.',
                            onRetry: () {
                              setState(() {
                                _future = _load();
                              });
                            },
                          ),
                        ),
                      ],
                    );
                  }

                  final data = snapshot.data!;
                  final report = data.report;

                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                    children: [
                      _summaryHeroCard(theme, isDark, report, data),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Icon(
                            Icons.category_rounded,
                            size: 20,
                            color: onSurface.withOpacity(0.8),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Category-wise Report',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F766E).withOpacity(0.18)
                              : const Color(0xFFF0FDFA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF0D9488).withOpacity(0.28),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: Color(0xFF0D9488),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Category budget savings show underspending against your category budgets and are not added on top of your actual monthly savings (Income − Expenses).',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.35,
                                  color: onSurface.withOpacity(0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (report.categoryBreakdowns.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: _cardDecoration(theme, isDark),
                          child: Column(
                            children: [
                              Icon(
                                Icons.savings_outlined,
                                size: 36,
                                color: onSurface.withOpacity(0.45),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'No category expenses or budgets for ${DateFormat('MMMM yyyy').format(_selectedMonth)}.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: onSurface.withOpacity(0.65),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...report.categoryBreakdowns.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _categoryCard(theme, isDark, item),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryHeroCard(
    ThemeData theme,
    bool isDark,
    MonthlySavingsReport report,
    _SavingsViewData data,
  ) {
    final isOverspent = report.isDisplayOverspent;
    final isProjected = report.isUsingProjectedPreview;
    final gradientColors = isOverspent
        ? [const Color(0xFF991B1B), const Color(0xFFDC2626)]
        : [const Color(0xFF065F46), const Color(0xFF059669)];

    final String heroTitle;
    if (isOverspent) {
      heroTitle = 'Overspent This Month';
    } else if (isProjected) {
      heroTitle = 'Projected Remaining';
    } else if (report.isClosed) {
      heroTitle = 'Monthly Savings';
    } else {
      heroTitle = 'Remaining This Month';
    }

    final String badgeText = report.isClosed
        ? 'Recorded'
        : (isProjected ? 'Projected Preview' : 'Live Preview');

    final double heroAmount = isOverspent
        ? report.effectiveRemaining.abs()
        : report.effectiveRemaining;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                heroTitle,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isOverspent
                ? '-${CurrencyHelper.format(heroAmount)}'
                : CurrencyHelper.format(heroAmount),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),
          if (isOverspent)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                isProjected
                    ? 'Expenses exceeded planned income by ${CurrencyHelper.format(heroAmount)} (₹0 saved).'
                    : 'Expenses exceeded income by ${CurrencyHelper.format(heroAmount)} (₹0 saved).',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            )
          else if (isProjected)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Based on ${CurrencyHelper.format(report.plannedIncome)} planned income (Actual income: ${CurrencyHelper.format(report.totalIncome)})',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _metricTile(
                  'Actual Income',
                  CurrencyHelper.format(report.totalIncome),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _metricTile(
                  'Monthly Expenses',
                  CurrencyHelper.format(report.totalExpense),
                ),
              ),
            ],
          ),
          if (!report.isClosed && report.plannedIncome > 0) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Planned Income',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    CurrencyHelper.format(report.plannedIncome),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    isProjected
                        ? 'Projected: ${report.projectedRemaining >= 0 ? CurrencyHelper.format(report.projectedRemaining) : '-${CurrencyHelper.format(report.projectedRemaining.abs())}'}'
                        : 'Remaining: ${report.netRemaining >= 0 ? CurrencyHelper.format(report.netRemaining) : '-${CurrencyHelper.format(report.netRemaining.abs())}'}',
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
                    report.isClosed
                        ? 'Total Saved: ${CurrencyHelper.formatCompact(data.totalAccumulatedSavings)}'
                        : 'Not finalized yet',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryCard(
    ThemeData theme,
    bool isDark,
    CategorySavingsBreakdown item,
  ) {
    final onSurface = theme.colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(theme, isDark, radius: 18),
      child: Row(
        children: [
          CategoryIconBadge(
            categoryName: item.category,
            size: 44,
            iconSize: 22,
            borderRadius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.category,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                if (item.hasBudget)
                  Text(
                    'Budget: ${CurrencyHelper.format(item.budgetAmount!)}  •  Spent: ${CurrencyHelper.format(item.spentAmount)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: onSurface.withOpacity(0.65),
                    ),
                  )
                else
                  Text(
                    'Spent: ${CurrencyHelper.format(item.spentAmount)}  •  No budget set',
                    style: TextStyle(
                      fontSize: 12,
                      color: onSurface.withOpacity(0.65),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (item.hasBudget)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  item.isOverspent ? 'Overspent' : 'Saved',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: item.isOverspent
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF10B981),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.isOverspent
                      ? CurrencyHelper.format(item.overspentBy)
                      : CurrencyHelper.format(item.budgetRemaining),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: item.isOverspent
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF10B981),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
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
    );
  }
}

class _SavingsViewData {
  final MonthlySavingsReport report;
  final double totalAccumulatedSavings;
  final double availableBalance;

  const _SavingsViewData({
    required this.report,
    required this.totalAccumulatedSavings,
    required this.availableBalance,
  });
}
