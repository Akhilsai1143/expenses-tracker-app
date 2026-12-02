import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/app_category.dart';
import '../models/category_budget.dart';
import '../models/month_end_forecast.dart';
import '../models/salary_plan.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/category_icon_badge.dart';
import '../widgets/status_view.dart';

class BudgetScreen extends StatefulWidget {
  final int refreshTrigger;

  const BudgetScreen({
    super.key,
    this.refreshTrigger = 0,
  });

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  DateTime _selectedMonth = DateTime.now();
  int _tabIndex = 0; // 0: Category Budgets, 1: Salary & Income Planning
  late Future<_BudgetScreenData> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BudgetScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _load();
    }
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _future = _fetchData(_selectedMonth);
    });
  }

  Future<_BudgetScreenData> _fetchData(DateTime month) async {
    final results = await Future.wait<dynamic>([
      DatabaseService.instance.getSalaryPlanningSummary(month.year, month.month),
      DatabaseService.instance.getCategorySpending(month.year, month.month),
      DatabaseService.instance.getCategoryBudgets(),
    ]);

    final summary = results[0] as Map<String, dynamic>;
    final categorySpending = results[1] as Map<String, double>;
    final categoryBudgets = results[2] as List<CategoryBudget>;

    final totalIncome = (summary['total_income'] as num?)?.toDouble() ?? 0.0;
    final totalSpent = (summary['total_spent'] as num?)?.toDouble() ?? 0.0;

    final forecast = MonthEndForecast.calculate(
      year: month.year,
      month: month.month,
      currentExpenses: totalSpent,
      plannedIncome: totalIncome,
    );

    return _BudgetScreenData(
      salaryPlan: summary['salary_plan'] as SalaryPlan,
      totalIncome: totalIncome,
      totalAllocated: (summary['total_allocated'] as num?)?.toDouble() ?? 0.0,
      unallocated: (summary['unallocated'] as num?)?.toDouble() ?? 0.0,
      totalSpent: totalSpent,
      categorySpending: categorySpending,
      categoryBudgets: categoryBudgets,
      forecast: forecast,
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

  Future<void> _showEditSalaryPlanDialog(SalaryPlan currentPlan) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _SalaryPlanDialog(
        month: _selectedMonth,
        currentPlan: currentPlan,
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      _load();
    }
  }

  Future<void> _showSetCategoryBudgetDialog({String? category, double? existingLimit}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _CategoryBudgetDialog(
        category: category,
        existingLimit: existingLimit,
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      _load();
    }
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
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Text(
              'Budgets & Planning',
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
            child: FutureBuilder<_BudgetScreenData>(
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
                          title: 'Unable to load budgets',
                          onRetry: _load,
                        ),
                      ),
                    ],
                  );
                }

                final data = snapshot.data ??
                    _BudgetScreenData(
                      salaryPlan: SalaryPlan(month: _selectedMonth.month, year: _selectedMonth.year, monthlySalary: 25000),
                      totalIncome: 25000,
                      totalAllocated: 0,
                      unallocated: 25000,
                      totalSpent: 0,
                      categorySpending: const {},
                      categoryBudgets: const [],
                    );

                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                  children: [
                    // Month Selector Bar
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(20),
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
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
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
                            onPressed: _nextMonth,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Top Segmented Switcher
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark
                              ? theme.colorScheme.outlineVariant.withOpacity(0.5)
                              : Colors.grey.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _tabIndex = 0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: _tabIndex == 0
                                      ? (isDark ? const Color(0xFF059669) : const Color(0xFF0F172A))
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  child: Text(
                                    'Category Budgets',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: _tabIndex == 0
                                          ? Colors.white
                                          : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _tabIndex = 1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: _tabIndex == 1
                                      ? (isDark ? const Color(0xFF059669) : const Color(0xFF0F172A))
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  child: Text(
                                    'Salary & Planning',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: _tabIndex == 1
                                          ? Colors.white
                                          : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    if (_tabIndex == 0)
                      _buildCategoryBudgetsTab(data, hideBalances)
                    else
                      _buildSalaryPlanningTab(data, hideBalances),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategoryBudgetsTab(_BudgetScreenData data, bool hideBalances) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    final overallRatio = data.totalIncome <= 0
        ? 0.0
        : (data.totalSpent / data.totalIncome).clamp(0.0, 1.0);
    final overallOver = data.totalSpent > data.totalIncome;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Overall Budget Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(22),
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
                      blurRadius: 10,
                      offset: const Offset(0, 4),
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
                      'TOTAL SPENDING VS INCOME',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${(overallRatio * 100).toStringAsFixed(0)}% used',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: overallOver ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                CurrencyHelper.formatMasked(data.totalSpent, hide: hideBalances),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
              Text(
                'spent of ${CurrencyHelper.formatMasked(data.totalIncome, hide: hideBalances)} planned income',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: overallRatio,
                  minHeight: 10,
                  backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF1F5F9),
                  color: overallOver
                      ? const Color(0xFFEF4444)
                      : (overallRatio >= 0.9
                          ? const Color(0xFFEF4444)
                          : (overallRatio >= 0.75 ? const Color(0xFFF59E0B) : const Color(0xFF10B981))),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                overallOver
                    ? '⚠️ Over spending limit by ${CurrencyHelper.formatMasked(data.totalSpent - data.totalIncome, hide: hideBalances)}'
                    : 'Remaining to spend: ${CurrencyHelper.formatMasked(data.totalIncome - data.totalSpent, hide: hideBalances)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: overallOver ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                ),
              ),
              if (data.forecast != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? (data.forecast!.isOverspendingProjected
                            ? Colors.red.shade900.withOpacity(0.2)
                            : const Color(0xFF065F46).withOpacity(0.25))
                        : (data.forecast!.isOverspendingProjected
                            ? const Color(0xFFFEF2F2)
                            : const Color(0xFFECFDF5)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? (data.forecast!.isOverspendingProjected
                              ? Colors.red.shade800.withOpacity(0.5)
                              : const Color(0xFF059669).withOpacity(0.4))
                          : (data.forecast!.isOverspendingProjected
                              ? const Color(0xFFFECACA)
                              : const Color(0xFFA7F3D0)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        data.forecast!.isOverspendingProjected
                            ? Icons.trending_up_rounded
                            : Icons.speed_rounded,
                        size: 18,
                        color: data.forecast!.isOverspendingProjected
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Forecast: ${CurrencyHelper.formatMasked(data.forecast!.projectedTotalExpense, hide: hideBalances)} month-end • Safe pace: ${CurrencyHelper.formatMasked(data.forecast!.safeDailyPace, hide: hideBalances)}/day',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: data.forecast!.isOverspendingProjected
                                ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626))
                                : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Category Spending Limits',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
              onPressed: () => _showSetCategoryBudgetDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Limit', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ],
        ),

        const SizedBox(height: 12),

        if (data.categoryBudgets.isEmpty)
          const AppEmptyView(
            icon: Icons.tune_rounded,
            title: 'No category limits configured',
            subtitle: 'Set monthly limits for Food, Shopping, Bills, etc. to activate the 75%, 90% and 100% smart spending warnings.',
          )
        else
          ...data.categoryBudgets.map((b) {
            final spent = data.categorySpending[b.category] ?? 0.0;
            final ratio = b.budgetAmount <= 0 ? 0.0 : (spent / b.budgetAmount);
            final clampedRatio = ratio.clamp(0.0, 1.0);
            final isOver = spent > b.budgetAmount;
            final rem = (b.budgetAmount - spent).clamp(0.0, double.infinity);

            Color progressColor = const Color(0xFF10B981);
            String warningText = '';
            if (isOver) {
              progressColor = const Color(0xFFEF4444);
              warningText = '🚨 Exceeded by ${CurrencyHelper.formatMasked(spent - b.budgetAmount, hide: hideBalances)}';
            } else if (ratio >= 0.90) {
              progressColor = const Color(0xFFEF4444);
              warningText = '⚠️ 90% limit reached! Only ${CurrencyHelper.formatMasked(rem, hide: hideBalances)} remains';
            } else if (ratio >= 0.75) {
              progressColor = const Color(0xFFF59E0B);
              warningText = '⚡ 75% limit reached';
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(20),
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
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CategoryIconBadge(
                        categoryName: b.category,
                        size: 42,
                        iconSize: 22,
                        borderRadius: 14,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: onSurface,
                              ),
                            ),
                            Text(
                              '${CurrencyHelper.formatMasked(spent, hide: hideBalances)} spent of ${CurrencyHelper.formatMasked(b.budgetAmount, hide: hideBalances)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${(ratio * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: progressColor,
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                        ),
                        padding: EdgeInsets.zero,
                        onSelected: (v) async {
                          if (v == 'edit') {
                            _showSetCategoryBudgetDialog(category: b.category, existingLimit: b.budgetAmount);
                          } else if (v == 'delete') {
                            await DatabaseService.instance.deleteCategoryBudget(b.category);
                            if (!mounted) return;
                            _load();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit Limit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: clampedRatio,
                      minHeight: 8,
                      backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF1F5F9),
                      color: progressColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    warningText.isNotEmpty
                        ? warningText
                        : 'Remaining: ${CurrencyHelper.formatMasked(b.budgetAmount - spent, hide: hideBalances)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: warningText.isNotEmpty ? progressColor : Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSalaryPlanningTab(_BudgetScreenData data, bool hideBalances) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    final plan = data.salaryPlan;
    final totalIncome = data.totalIncome;
    final allocated = data.totalAllocated;
    final unallocated = data.unallocated;
    final allocRatio = totalIncome <= 0 ? 0.0 : (allocated / totalIncome).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Income Plan Hero Card
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF047857)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF047857).withOpacity(0.3),
                blurRadius: 14,
                offset: const Offset(0, 6),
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
                      'TOTAL MONTHLY INCOME',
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
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _showEditSalaryPlanDialog(plan),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_rounded, color: Colors.white, size: 14),
                          SizedBox(width: 4),
                          Text('Edit Income', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                CurrencyHelper.formatMasked(totalIncome, hide: hideBalances),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Monthly Salary', style: TextStyle(color: Colors.white70, fontSize: 11)),
                        Text(
                          CurrencyHelper.formatMasked(plan.monthlySalary, hide: hideBalances, compact: true),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Other Income', style: TextStyle(color: Colors.white70, fontSize: 11)),
                        Text(
                          CurrencyHelper.formatMasked(plan.additionalIncome, hide: hideBalances, compact: true),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Allocation & Savings Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(22),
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
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Budget Allocation',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: onSurface),
                    ),
                  ),
                  Text(
                    '${(allocRatio * 100).toStringAsFixed(0)}% Allocated',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF10B981)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: allocRatio,
                  minHeight: 12,
                  backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF1F5F9),
                  color: const Color(0xFF10B981),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: _statItem(
                      'Total Allocated',
                      CurrencyHelper.formatMasked(allocated, hide: hideBalances),
                      onSurface,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: _statItem(
                      'Unallocated / Savings',
                      CurrencyHelper.formatMasked(unallocated, hide: hideBalances),
                      const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Allocations by Category',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: onSurface),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF10B981)),
              onPressed: () => _showSetCategoryBudgetDialog(),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (data.categoryBudgets.isEmpty)
          const AppEmptyView(
            icon: Icons.pie_chart_outline_rounded,
            title: 'No categories allocated yet',
            subtitle: 'Tap "+" above to assign monthly spending caps to Food, Rent, or Shopping.',
          )
        else
          Container(
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? theme.colorScheme.outlineVariant.withOpacity(0.5)
                    : theme.colorScheme.outlineVariant,
              ),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: data.categoryBudgets.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final b = data.categoryBudgets[i];
                final pctOfIncome = totalIncome <= 0 ? 0.0 : (b.budgetAmount / totalIncome) * 100;

                return ListTile(
                  leading: CategoryIconBadge(categoryName: b.category, size: 36, iconSize: 20, borderRadius: 12),
                  title: Text(
                    b.category,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: onSurface),
                  ),
                  subtitle: Text(
                    '${pctOfIncome.toStringAsFixed(1)}% of total income',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
                  trailing: Text(
                    CurrencyHelper.formatMasked(b.budgetAmount, hide: hideBalances),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: onSurface),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _statItem(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
      ],
    );
  }
}

class _SalaryPlanDialog extends StatefulWidget {
  final DateTime month;
  final SalaryPlan currentPlan;

  const _SalaryPlanDialog({
    required this.month,
    required this.currentPlan,
  });

  @override
  State<_SalaryPlanDialog> createState() => _SalaryPlanDialogState();
}

class _SalaryPlanDialogState extends State<_SalaryPlanDialog> {
  late final TextEditingController _salaryController;
  late final TextEditingController _addIncomeController;
  late final TextEditingController _notesController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _salaryController = TextEditingController(text: widget.currentPlan.monthlySalary.toStringAsFixed(0));
    _addIncomeController = TextEditingController(text: widget.currentPlan.additionalIncome.toStringAsFixed(0));
    _notesController = TextEditingController(text: widget.currentPlan.notes);
  }

  @override
  void dispose() {
    _salaryController.dispose();
    _addIncomeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Monthly Income Plan (${DateFormat('MMM yyyy').format(widget.month)})'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _salaryController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Primary Monthly Salary (₹)',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _addIncomeController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Other Income Sources (₹)',
                prefixText: '₹ ',
                hintText: 'Freelance, bonuses, interest...',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final navigator = Navigator.of(context);
                  setState(() => _saving = true);
                  try {
                    final sal = double.tryParse(_salaryController.text.trim().replaceAll(',', '')) ?? 0.0;
                    final add = double.tryParse(_addIncomeController.text.trim().replaceAll(',', '')) ?? 0.0;

                    final newPlan = widget.currentPlan.copyWith(
                      monthlySalary: sal < 0 ? 0.0 : sal,
                      additionalIncome: add < 0 ? 0.0 : add,
                      notes: _notesController.text.trim(),
                    );

                    await DatabaseService.instance.setSalaryPlan(newPlan);
                    await DatabaseService.instance.setMonthlyBudget(newPlan.totalIncome);
                    if (mounted) navigator.pop(true);
                  } catch (_) {
                    if (mounted) {
                      setState(() => _saving = false);
                    }
                  }
                },
          child: const Text('Save Plan'),
        ),
      ],
    );
  }
}

class _CategoryBudgetDialog extends StatefulWidget {
  final String? category;
  final double? existingLimit;

  const _CategoryBudgetDialog({
    this.category,
    this.existingLimit,
  });

  @override
  State<_CategoryBudgetDialog> createState() => _CategoryBudgetDialogState();
}

class _CategoryBudgetDialogState extends State<_CategoryBudgetDialog> {
  late String _selectedCat;
  late final TextEditingController _limitController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedCat = widget.category ?? AppCategory.expenseCategories.first.name;
    _limitController = TextEditingController(text: widget.existingLimit?.toStringAsFixed(0) ?? '');
  }

  @override
  void dispose() {
    _limitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existingLimit != null ? 'Edit Category Budget' : 'Add Category Limit'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.existingLimit == null)
            DropdownButtonFormField<String>(
              value: _selectedCat,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: AppCategory.expenseCategories.map((c) {
                return DropdownMenuItem(value: c.name, child: Text(c.name, overflow: TextOverflow.ellipsis));
              }).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedCat = v);
              },
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _limitController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Monthly Spending Limit (₹)',
              prefixText: '₹ ',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            final limit = double.tryParse(_limitController.text.trim().replaceAll(',', ''));
            if (limit == null || limit <= 0) {
              setState(() => _error = 'Enter an amount greater than 0');
              return;
            }
            final navigator = Navigator.of(context);
            await DatabaseService.instance.setCategoryBudget(_selectedCat, limit);
            if (mounted) navigator.pop(true);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _BudgetScreenData {
  final SalaryPlan salaryPlan;
  final double totalIncome;
  final double totalAllocated;
  final double unallocated;
  final double totalSpent;
  final Map<String, double> categorySpending;
  final List<CategoryBudget> categoryBudgets;
  final MonthEndForecast? forecast;

  const _BudgetScreenData({
    required this.salaryPlan,
    required this.totalIncome,
    required this.totalAllocated,
    required this.unallocated,
    required this.totalSpent,
    required this.categorySpending,
    required this.categoryBudgets,
    this.forecast,
  });
}
