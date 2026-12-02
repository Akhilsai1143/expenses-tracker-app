import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/bill_reminder.dart';
import '../models/transaction.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/status_view.dart';
import '../widgets/transaction_tile.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_form_screen.dart';

class FinancialCalendarScreen extends StatefulWidget {
  final VoidCallback onDataChanged;

  const FinancialCalendarScreen({
    super.key,
    required this.onDataChanged,
  });

  @override
  State<FinancialCalendarScreen> createState() => _FinancialCalendarScreenState();
}

class _FinancialCalendarScreenState extends State<FinancialCalendarScreen> {
  DateTime _currentMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _rangeStart = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  DateTime? _rangeEnd;

  late Future<_CalendarData> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _future = _fetchMonthData(_currentMonth);
    });
  }

  Future<_CalendarData> _fetchMonthData(DateTime month) async {
    final results = await Future.wait<dynamic>([
      DatabaseService.instance.getTransactions(),
      DatabaseService.instance.getDailyTransactionTotals(month.year, month.month),
      DatabaseService.instance.getBills(),
    ]);

    return _CalendarData(
      transactions: results[0] as List<MoneyTransaction>,
      dailyTotals: results[1] as Map<int, Map<String, dynamic>>,
      bills: results[2] as List<BillReminder>,
    );
  }

  void _prevMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
      _load();
    });
  }

  void _nextMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
      _load();
    });
  }

  void _goToToday() {
    final now = DateTime.now();
    setState(() {
      _currentMonth = DateTime(now.year, now.month, 1);
      _rangeStart = DateTime(now.year, now.month, now.day);
      _rangeEnd = null;
      _load();
    });
  }

  void _clearRange() {
    final now = DateTime.now();
    setState(() {
      _rangeStart = DateTime(now.year, now.month, now.day);
      _rangeEnd = null;
    });
  }

  void _onDateTapped(DateTime date) {
    setState(() {
      if (_rangeEnd != null) {
        _rangeStart = date;
        _rangeEnd = null;
      } else {
        if (date.isBefore(_rangeStart)) {
          _rangeEnd = _rangeStart;
          _rangeStart = date;
        } else if (_isSameDay(date, _rangeStart)) {
          _rangeEnd = date;
        } else {
          _rangeEnd = date;
        }
      }
    });
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _formatSelectedRange(DateTime start, DateTime? end) {
    if (end == null || _isSameDay(start, end)) {
      return DateFormat('d MMM yyyy').format(start);
    }
    if (start.year == end.year) {
      return '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
    }
    return '${DateFormat('d MMM yyyy').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
  }

  Future<void> _editTransaction(MoneyTransaction t) async {
    final res = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TransactionFormScreen(transaction: t)),
    );
    if (!mounted) return;
    if (res == true) {
      _load();
      widget.onDataChanged();
    }
  }

  Future<void> _deleteTransaction(MoneyTransaction t) async {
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
    if (!mounted) return;
    if (confirm == true && t.id != null) {
      try {
        await DatabaseService.instance.deleteTransaction(t.id!);
        if (!mounted) return;
        _load();
        widget.onDataChanged();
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
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    final daysInMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 0).day;
    final firstDayWeekday = DateTime(_currentMonth.year, _currentMonth.month, 1).weekday % 7;

    final effectiveStart = _rangeStart;
    final effectiveEnd = _rangeEnd ?? _rangeStart;

    final rangeStartBoundary = DateTime(effectiveStart.year, effectiveStart.month, effectiveStart.day, 0, 0, 0);
    final rangeEndBoundary = DateTime(effectiveEnd.year, effectiveEnd.month, effectiveEnd.day, 23, 59, 59, 999);

    final isCustomRange = _rangeEnd != null && !_isSameDay(_rangeStart, _rangeEnd!);

    return ValueListenableBuilder<bool>(
      valueListenable: PrivacyService.instance.hideBalancesNotifier,
      builder: (context, hideBalances, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Financial Calendar',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: onSurface,
              ),
            ),
            actions: [
              if (isCustomRange || !_isSameDay(_rangeStart, DateTime.now()))
                TextButton(
                  onPressed: _clearRange,
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                    ),
                  ),
                ),
              TextButton.icon(
                icon: const Icon(Icons.today_rounded, size: 18),
                label: const Text('Today', style: TextStyle(fontWeight: FontWeight.w700)),
                onPressed: _goToToday,
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: FutureBuilder<_CalendarData>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return AppErrorView(
                  title: 'Unable to load calendar data',
                  message: 'Could not read calendar transactions and bills. Please try again.',
                  onRetry: _load,
                );
              }

              final data = snapshot.data ??
                  const _CalendarData(
                    transactions: [],
                    dailyTotals: {},
                    bills: [],
                  );

              final periodTransactions = data.transactions.where((t) {
                return (t.date.isAfter(rangeStartBoundary) || t.date.isAtSameMomentAs(rangeStartBoundary)) &&
                    (t.date.isBefore(rangeEndBoundary) || t.date.isAtSameMomentAs(rangeEndBoundary));
              }).toList()
                ..sort((a, b) => b.date.compareTo(a.date));

              final periodBills = data.bills.where((b) {
                final due = DateTime(b.dueDate.year, b.dueDate.month, b.dueDate.day);
                final sDay = DateTime(effectiveStart.year, effectiveStart.month, effectiveStart.day);
                final eDay = DateTime(effectiveEnd.year, effectiveEnd.month, effectiveEnd.day);
                return (due.isAfter(sDay) || due.isAtSameMomentAs(sDay)) &&
                    (due.isBefore(eDay) || due.isAtSameMomentAs(eDay));
              }).toList()
                ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

              final periodExpense = periodTransactions
                  .where((t) => t.type == 'expense')
                  .fold<double>(0, (s, t) => s + t.amount);
              final periodIncome = periodTransactions
                  .where((t) => t.type == 'income')
                  .fold<double>(0, (s, t) => s + t.amount);

              final rangeStripColor = isDark
                  ? const Color(0xFF0D9488).withOpacity(0.28)
                  : const Color(0xFFCCFBF1);

              return Column(
                children: [
                  // Month Selector Bar (< Month Year >)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(18),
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
                              DateFormat('MMMM yyyy').format(_currentMonth),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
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
                  ),

                  // Calendar Grid Box
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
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
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
                              .map((d) => SizedBox(
                                    width: 38,
                                    child: Text(
                                      d,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 8),

                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: firstDayWeekday + daysInMonth,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 7,
                            childAspectRatio: 1.05,
                            crossAxisSpacing: 0,
                            mainAxisSpacing: 4,
                          ),
                          itemBuilder: (context, idx) {
                            if (idx < firstDayWeekday) {
                              return const SizedBox();
                            }

                            final dayNum = idx - firstDayWeekday + 1;
                            final date = DateTime(_currentMonth.year, _currentMonth.month, dayNum);
                            final col = idx % 7;
                            final isSunday = col == 0;
                            final isSaturday = col == 6;
                            final isFirstDayOfMonth = dayNum == 1;
                            final isLastDayOfMonth = dayNum == daysInMonth;

                            final d = DateTime(date.year, date.month, date.day);
                            final s = DateTime(effectiveStart.year, effectiveStart.month, effectiveStart.day);
                            final e = _rangeEnd != null
                                ? DateTime(_rangeEnd!.year, _rangeEnd!.month, _rangeEnd!.day)
                                : null;

                            final hasRange = e != null && !e.isAtSameMomentAs(s);
                            final isStart = d.isAtSameMomentAs(s);
                            final isEnd = e != null && d.isAtSameMomentAs(e);
                            final isInBetween = hasRange && d.isAfter(s) && d.isBefore(e);
                            final isSingle = isStart && (e == null || e.isAtSameMomentAs(s));
                            final isToday = _isSameDay(date, DateTime.now());

                            final dayData = data.dailyTotals[dayNum];
                            final hasExpense = dayData != null && (dayData['expense'] as double) > 0;
                            final hasIncome = dayData != null && (dayData['income'] as double) > 0;
                            final hasBill = data.bills.any((b) =>
                                b.dueDate.year == date.year &&
                                b.dueDate.month == date.month &&
                                b.dueDate.day == date.day);

                            return GestureDetector(
                              onTap: () => _onDateTapped(date),
                              behavior: HitTestBehavior.opaque,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (hasRange) ...[
                                    if (isInBetween)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        top: 2,
                                        bottom: 2,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: rangeStripColor,
                                            borderRadius: BorderRadius.horizontal(
                                              left: (isSunday || isFirstDayOfMonth)
                                                  ? const Radius.circular(18)
                                                  : Radius.zero,
                                              right: (isSaturday || isLastDayOfMonth)
                                                  ? const Radius.circular(18)
                                                  : Radius.zero,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (isStart && !isEnd)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        top: 2,
                                        bottom: 2,
                                        child: Row(
                                          children: [
                                            const Expanded(child: SizedBox()),
                                            Expanded(
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: (isSaturday || isLastDayOfMonth)
                                                      ? Colors.transparent
                                                      : rangeStripColor,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (isEnd && !isStart)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        top: 2,
                                        bottom: 2,
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: (isSunday || isFirstDayOfMonth)
                                                      ? Colors.transparent
                                                      : rangeStripColor,
                                                ),
                                              ),
                                            ),
                                            const Expanded(child: SizedBox()),
                                          ],
                                        ),
                                      ),
                                  ],
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: (isStart || isEnd || isSingle)
                                          ? const Color(0xFF0F766E)
                                          : (isToday && !isInBetween
                                              ? (isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFF1F5F9))
                                              : Colors.transparent),
                                      shape: BoxShape.circle,
                                      border: isToday && !isStart && !isEnd && !isSingle && !isInBetween
                                          ? Border.all(color: const Color(0xFF0D9488), width: 1.5)
                                          : null,
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '$dayNum',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: (isStart || isEnd || isSingle || isToday || isInBetween)
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: (isStart || isEnd || isSingle)
                                                ? Colors.white
                                                : isInBetween
                                                    ? (isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E))
                                                    : (isToday
                                                        ? (isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E))
                                                        : onSurface),
                                          ),
                                        ),
                                        if (!isStart && !isEnd && !isSingle) ...[
                                          const SizedBox(height: 2),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              if (hasIncome) _indicatorDot(const Color(0xFF10B981)),
                                              if (hasExpense) _indicatorDot(const Color(0xFFEF4444)),
                                              if (hasBill) _indicatorDot(const Color(0xFF3B82F6)),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Selected Range Summary Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.date_range_rounded, size: 16, color: Color(0xFF0D9488)),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      _formatSelectedRange(effectiveStart, _rangeEnd),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_rangeEnd == null)
                                Text(
                                  'Tap another date to complete range',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (periodIncome > 0)
                              Text(
                                '+${CurrencyHelper.formatMasked(periodIncome, hide: hideBalances)} ',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            if (periodExpense > 0)
                              Text(
                                '-${CurrencyHelper.formatMasked(periodExpense, hide: hideBalances)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFEF4444),
                                ),
                              ),
                            if (periodIncome == 0 && periodExpense == 0)
                              Text(
                                hideBalances ? '••••••' : '₹ 0.00',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Selected Period Transactions & Bills List
                  Expanded(
                    child: periodTransactions.isEmpty && periodBills.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.event_available_rounded, size: 40, color: Colors.grey.shade400),
                                const SizedBox(height: 8),
                                Text(
                                  'No transactions or bills in this period',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                            children: [
                              if (periodBills.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(left: 4, bottom: 6),
                                  child: Text(
                                    'Bills Due in Range (${periodBills.length})',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: onSurface.withOpacity(0.75),
                                    ),
                                  ),
                                ),
                                ...periodBills.map(
                                  (b) => Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF1E3A8A).withOpacity(0.25)
                                          : const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0xFF3B82F6).withOpacity(0.4)
                                            : const Color(0xFFBFDBFE),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.receipt_long_rounded,
                                          color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
                                          size: 22,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${b.name} (${DateFormat('d MMM').format(b.dueDate)})',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                  color: isDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E3A8A),
                                                ),
                                              ),
                                              Text(
                                                b.isPaid ? 'Status: Paid' : 'Status: Unpaid',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: b.isPaid
                                                      ? const Color(0xFF10B981)
                                                      : const Color(0xFFEF4444),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          CurrencyHelper.formatMasked(b.amount, hide: hideBalances),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                            color: isDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E3A8A),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],

                              if (periodTransactions.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(left: 4, bottom: 6),
                                  child: Text(
                                    'Transactions (${periodTransactions.length})',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: onSurface.withOpacity(0.75),
                                    ),
                                  ),
                                ),
                                ...periodTransactions.map(
                                  (t) => ModernTransactionTile(
                                    transaction: t,
                                    hideAmount: hideBalances,
                                    onTap: () {
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: Colors.transparent,
                                        builder: (_) => TransactionDetailSheet(
                                          transaction: t,
                                          onEdit: () => _editTransaction(t),
                                          onDelete: () => _deleteTransaction(t),
                                        ),
                                      );
                                    },
                                    onEdit: () => _editTransaction(t),
                                    onDelete: () => _deleteTransaction(t),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _indicatorDot(Color color) {
    return Container(
      width: 4,
      height: 4,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _CalendarData {
  final List<MoneyTransaction> transactions;
  final Map<int, Map<String, dynamic>> dailyTotals;
  final List<BillReminder> bills;

  const _CalendarData({
    required this.transactions,
    required this.dailyTotals,
    required this.bills,
  });
}
