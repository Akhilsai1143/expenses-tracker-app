import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/financial_health_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/status_view.dart';

class FinancialHealthScreen extends StatefulWidget {
  final VoidCallback? onDataChanged;

  const FinancialHealthScreen({
    super.key,
    this.onDataChanged,
  });

  @override
  State<FinancialHealthScreen> createState() => _FinancialHealthScreenState();
}

class _FinancialHealthScreenState extends State<FinancialHealthScreen> {
  bool _showPreviousMonth = false;
  late Future<FinancialHealthReport> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  DateTime get _targetMonth {
    final now = DateTime.now();
    return _showPreviousMonth
        ? DateTime(now.year, now.month - 1, 1)
        : DateTime(now.year, now.month, 1);
  }

  Future<FinancialHealthReport> _load() {
    final m = _targetMonth;
    return FinancialHealthService.instance.generateReport(
      year: m.year,
      month: m.month,
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final monthLabel = DateFormat('MMMM yyyy').format(_targetMonth);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Financial Health',
          style: TextStyle(fontWeight: FontWeight.w800, color: onSurface),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? theme.colorScheme.outlineVariant.withOpacity(0.5)
                      : theme.colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _monthToggleButton(
                      label: 'Current Month',
                      selected: !_showPreviousMonth,
                      onTap: () {
                        if (_showPreviousMonth) {
                          setState(() {
                            _showPreviousMonth = false;
                            _future = _load();
                          });
                        }
                      },
                    ),
                  ),
                  Expanded(
                    child: _monthToggleButton(
                      label: 'Previous Month',
                      selected: _showPreviousMonth,
                      onTap: () {
                        if (!_showPreviousMonth) {
                          setState(() {
                            _showPreviousMonth = true;
                            _future = _load();
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                _refresh();
                await _future;
              },
              child: FutureBuilder<FinancialHealthReport>(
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
                          height: MediaQuery.sizeOf(context).height * 0.65,
                          child: AppErrorView(
                            title: 'Unable to load Financial Health',
                            message: 'Could not calculate your financial wellness report right now.',
                            onRetry: _refresh,
                          ),
                        ),
                      ],
                    );
                  }

                  final report = snapshot.data!;

                  if (!report.hasAnyData &&
                      report.previousSnapshot.income == 0 &&
                      report.previousSnapshot.expense == 0) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.65,
                          child: const AppEmptyView(
                            icon: Icons.monitor_heart_outlined,
                            title: 'No Financial Data Yet',
                            subtitle:
                                'Add income, expenses, budgets, or bills to see your Financial Health score and personalized insights.',
                          ),
                        ),
                      ],
                    );
                  }

                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                    children: [
                      _scoreHeroCard(theme, isDark, report, monthLabel),
                      const SizedBox(height: 16),
                      _componentMetricsGrid(theme, isDark, report),
                      const SizedBox(height: 16),
                      _monthlyComparisonCard(theme, isDark, report),
                      const SizedBox(height: 16),
                      _sectionCard(
                        theme: theme,
                        isDark: isDark,
                        title: 'Financial Strengths',
                        icon: Icons.verified_rounded,
                        accentColor: const Color(0xFF10B981),
                        items: report.strengths.isNotEmpty
                            ? report.strengths
                            : const [
                                'Keep recording your transactions to discover your financial strengths.',
                              ],
                      ),
                      if (report.areasToImprove.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _sectionCard(
                          theme: theme,
                          isDark: isDark,
                          title: 'Areas to Improve',
                          icon: Icons.tips_and_updates_rounded,
                          accentColor: const Color(0xFFF59E0B),
                          items: report.areasToImprove,
                        ),
                      ],
                      if (report.moneySavingSuggestions.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _sectionCard(
                          theme: theme,
                          isDark: isDark,
                          title: 'Money-Saving Suggestions',
                          icon: Icons.savings_rounded,
                          accentColor: const Color(0xFF0D9488),
                          items: report.moneySavingSuggestions,
                        ),
                      ],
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

  Widget _monthToggleButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0D9488) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? Colors.white
                : theme.colorScheme.onSurface.withOpacity(0.65),
          ),
        ),
      ),
    );
  }

  Widget _scoreHeroCard(
    ThemeData theme,
    bool isDark,
    FinancialHealthReport report,
    String monthLabel,
  ) {
    final score = report.overallScore;
    final Color scoreColor;
    if (score == null) {
      scoreColor = const Color(0xFF64748B);
    } else if (score >= 80) {
      scoreColor = const Color(0xFF10B981);
    } else if (score >= 65) {
      scoreColor = const Color(0xFF0D9488);
    } else if (score >= 45) {
      scoreColor = const Color(0xFFF59E0B);
    } else {
      scoreColor = const Color(0xFFEF4444);
    }

    final onSurface = theme.colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(theme, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Financial Health Score',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scoreColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  monthLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scoreColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 88,
                height: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 88,
                      height: 88,
                      child: CircularProgressIndicator(
                        value: score == null ? 0.0 : (score / 100.0),
                        strokeWidth: 9,
                        backgroundColor: scoreColor.withOpacity(0.16),
                        valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          score == null ? '—' : '$score',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: onSurface,
                          ),
                        ),
                        if (score != null)
                          Text(
                            '/ 100',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: onSurface.withOpacity(0.55),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.scoreStatus,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: scoreColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      score == null
                          ? 'Record actual income for $monthLabel to calculate your Financial Health Score.'
                          : 'Based on your savings rate, budget adherence, spending consistency, and bill payments.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: onSurface.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: onSurface.withOpacity(0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 15, color: onSurface.withOpacity(0.6)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'App-generated financial wellness indicator, not a credit score.',
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurface.withOpacity(0.65),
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

  Widget _componentMetricsGrid(
    ThemeData theme,
    bool isDark,
    FinancialHealthReport report,
  ) {
    final savingsValue = report.savingsAvailable && report.savingsRate != null
        ? '${report.savingsRate!.toStringAsFixed(0)}%'
        : 'Insufficient data';

    final budgetSubtitle = report.budgetAvailable
        ? '${report.categoriesWithinBudget} within • ${report.categoriesExceededBudget} exceeded'
        : 'Configure category or monthly budgets';

    final consistencySub = report.consistencyAvailable && report.spendingChangePercent != null
        ? '${report.spendingChangePercent! >= 0 ? '+' : ''}${report.spendingChangePercent!.toStringAsFixed(0)}% vs prior months'
        : 'Needs prior month history';

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _metricCard(
                theme: theme,
                isDark: isDark,
                icon: Icons.savings_rounded,
                color: const Color(0xFF10B981),
                title: 'Monthly Savings Rate',
                value: savingsValue,
                subtitle: '35 pts weight',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                theme: theme,
                isDark: isDark,
                icon: Icons.pie_chart_rounded,
                color: const Color(0xFF0284C7),
                title: 'Budget Management',
                value: report.budgetStatus,
                subtitle: budgetSubtitle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                theme: theme,
                isDark: isDark,
                icon: Icons.show_chart_rounded,
                color: const Color(0xFF8B5CF6),
                title: 'Spending Consistency',
                value: report.consistencyStatus,
                subtitle: consistencySub,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                theme: theme,
                isDark: isDark,
                icon: Icons.receipt_long_rounded,
                color: const Color(0xFFF59E0B),
                title: 'Bill Management',
                value: report.billsStatus,
                subtitle: report.billsAvailable
                    ? '${report.paidBillsCount} paid • ${report.overdueBillsCount} overdue'
                    : 'No bills added yet',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _metricCard({
    required ThemeData theme,
    required bool isDark,
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    required String subtitle,
  }) {
    final onSurface = theme.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(theme, isDark, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: onSurface.withOpacity(0.7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: onSurface.withOpacity(0.55),
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthlyComparisonCard(
    ThemeData theme,
    bool isDark,
    FinancialHealthReport report,
  ) {
    final onSurface = theme.colorScheme.onSurface;
    final curr = report.currentSnapshot;
    final prev = report.previousSnapshot;
    final currLabel = DateFormat('MMM yyyy').format(DateTime(curr.year, curr.month));
    final prevLabel = DateFormat('MMM yyyy').format(DateTime(prev.year, prev.month));
    final sym = report.currencySymbol;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(theme, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly Comparison',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(flex: 2, child: SizedBox.shrink()),
              Expanded(
                flex: 2,
                child: Text(
                  currLabel,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0D9488),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  prevLabel,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: onSurface.withOpacity(0.6),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          _compareRow(
            'Income',
            CurrencyHelper.formatShort(curr.income, symbol: sym),
            CurrencyHelper.formatShort(prev.income, symbol: sym),
            onSurface,
          ),
          _compareRow(
            'Expenses',
            CurrencyHelper.formatShort(curr.expense, symbol: sym),
            CurrencyHelper.formatShort(prev.expense, symbol: sym),
            onSurface,
          ),
          _compareRow(
            'Savings',
            CurrencyHelper.formatShort(curr.savings, symbol: sym),
            CurrencyHelper.formatShort(prev.savings, symbol: sym),
            onSurface,
          ),
          _compareRow(
            'Savings Rate',
            curr.savingsRate != null ? '${curr.savingsRate!.toStringAsFixed(0)}%' : '—',
            prev.savingsRate != null ? '${prev.savingsRate!.toStringAsFixed(0)}%' : '—',
            onSurface,
          ),
        ],
      ),
    );
  }

  Widget _compareRow(String label, String currVal, String prevVal, Color onSurface) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: onSurface.withOpacity(0.75),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              currVal,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: onSurface,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              prevVal,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: onSurface.withOpacity(0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required ThemeData theme,
    required bool isDark,
    required String title,
    required IconData icon,
    required Color accentColor,
    required List<String> items,
  }) {
    final onSurface = theme.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(theme, isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: accentColor),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...items.map(
            (text) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(top: 6, right: 10),
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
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
