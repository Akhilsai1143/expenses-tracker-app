import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/app_category.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/category_icon_badge.dart';
import '../widgets/status_view.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _selectedMonth = DateTime.now();
  late Future<_AnalyticsData> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _future = _fetchData(_selectedMonth);
    });
  }

  Future<_AnalyticsData> _fetchData(DateTime month) async {
    final results = await Future.wait<dynamic>([
      DatabaseService.instance.getMonthlySummary(month.year, month.month),
      DatabaseService.instance.getCategorySpending(month.year, month.month),
    ]);

    final summary = results[0] as Map<String, double>;
    final categorySpending = results[1] as Map<String, double>;

    final sortedCategories = categorySpending.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _AnalyticsData(
      income: summary['income'] ?? 0.0,
      expense: summary['expense'] ?? 0.0,
      balance: summary['balance'] ?? 0.0,
      categorySpending: sortedCategories,
    );
  }

  void _prevMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
      _load();
    });
  }

  void _nextMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
      _load();
    });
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
                color: Colors.black.withOpacity(0.02),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    return ValueListenableBuilder<bool>(
      valueListenable: PrivacyService.instance.hideBalancesNotifier,
      builder: (context, hideBalances, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Analytics',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: onSurface,
              ),
            ),
            actions: [
              IconButton(
                tooltip: hideBalances ? 'Show amounts' : 'Hide amounts',
                icon: Icon(
                  hideBalances ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                  size: 20,
                  color: onSurface.withOpacity(0.75),
                ),
                onPressed: () => PrivacyService.instance.toggleHideBalances(),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async => _load(),
            child: FutureBuilder<_AnalyticsData>(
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
                        height: MediaQuery.sizeOf(context).height * 0.65,
                        child: AppErrorView(
                          title: 'Unable to load analytics',
                          message: 'Could not read monthly spending insights. Please try again.',
                          onRetry: _load,
                        ),
                      ),
                    ],
                  );
                }

                final data = snapshot.data ??
                    const _AnalyticsData(
                      income: 0,
                      expense: 0,
                      balance: 0,
                      categorySpending: [],
                    );

                final validCategorySpending =
                    data.categorySpending.where((entry) => entry.value > 0).toList();
                final totalSpent = data.expense;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                  children: [
                    // Month Selector Bar (< Month Year >)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: _cardDecoration(theme, isDark, radius: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: _prevMonth,
                          ),
                          Flexible(
                            child: Text(
                              DateFormat('MMMM yyyy').format(_selectedMonth),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: onSurface,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: _selectedMonth.year == DateTime.now().year &&
                                    _selectedMonth.month >= DateTime.now().month
                                ? null
                                : _nextMonth,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Cashflow Income vs Expense Cards
                    Row(
                      children: [
                        Expanded(
                          child: _metricCard(
                            theme: theme,
                            isDark: isDark,
                            title: 'Income',
                            amount: data.income,
                            hideBalances: hideBalances,
                            color: const Color(0xFF10B981),
                            icon: Icons.arrow_downward_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _metricCard(
                            theme: theme,
                            isDark: isDark,
                            title: 'Expenses',
                            amount: data.expense,
                            hideBalances: hideBalances,
                            color: const Color(0xFFEF4444),
                            icon: Icons.arrow_upward_rounded,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Spending by Category (Pie Chart)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: _cardDecoration(theme, isDark, radius: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Spending by Category',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (validCategorySpending.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 36),
                              child: Center(
                                child: Text(
                                  'No expense transactions recorded in this month.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey.shade500),
                                ),
                              ),
                            )
                          else ...[
                            SizedBox(
                              height: 200,
                              child: PieChart(
                                PieChartData(
                                  sectionsSpace: 3,
                                  centerSpaceRadius: 40,
                                  sections: validCategorySpending.map((entry) {
                                    final cat = AppCategory.findByName(entry.key);
                                    final fraction = totalSpent <= 0 ? 0.0 : entry.value / totalSpent;

                                    return PieChartSectionData(
                                      color: cat.color,
                                      value: entry.value,
                                      title: '${(fraction * 100).round()}%',
                                      radius: 60,
                                      titleStyle: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Divider(height: 1),
                            const SizedBox(height: 14),

                            // Ranked Categories List
                            ...validCategorySpending.map((entry) {
                              final cat = AppCategory.findByName(entry.key);
                              final pct = totalSpent == 0 ? 0.0 : (entry.value / totalSpent) * 100;

                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                child: Row(
                                  children: [
                                    CategoryIconBadge(
                                      categoryName: entry.key,
                                      size: 36,
                                      iconSize: 20,
                                      borderRadius: 12,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            entry.key,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                              color: onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(4),
                                            child: LinearProgressIndicator(
                                              value: (pct / 100).clamp(0.0, 1.0),
                                              minHeight: 5,
                                              backgroundColor: isDark
                                                  ? Colors.white.withOpacity(0.08)
                                                  : Colors.grey.shade100,
                                              color: cat.color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          CurrencyHelper.formatMasked(entry.value, hide: hideBalances),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                            color: onSurface,
                                          ),
                                        ),
                                        Text(
                                          '${pct.toStringAsFixed(1)}%',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade500,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Cashflow Net Balance Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: _cardDecoration(theme, isDark, radius: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Monthly Cashflow Summary',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _summaryRow(theme, 'Total Inflow', data.income, const Color(0xFF10B981), hideBalances),
                          _summaryRow(theme, 'Total Outflow', data.expense, const Color(0xFFEF4444), hideBalances),
                          const Divider(height: 22),
                          _summaryRow(
                            theme,
                            'Net Savings',
                            data.balance,
                            data.balance >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                            hideBalances,
                            isBold: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _metricCard({
    required ThemeData theme,
    required bool isDark,
    required String title,
    required double amount,
    required bool hideBalances,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(theme, isDark, radius: 20),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withOpacity(0.14),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  CurrencyHelper.formatMasked(amount, hide: hideBalances),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(
    ThemeData theme,
    String title,
    double amount,
    Color color,
    bool hideBalances, {
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: theme.colorScheme.onSurface.withOpacity(0.85),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              CurrencyHelper.formatMasked(amount, hide: hideBalances),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalyticsData {
  final double income;
  final double expense;
  final double balance;
  final List<MapEntry<String, double>> categorySpending;

  const _AnalyticsData({
    required this.income,
    required this.expense,
    required this.balance,
    required this.categorySpending,
  });
}
