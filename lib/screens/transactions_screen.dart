import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/app_category.dart';
import '../models/transaction.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/status_view.dart';
import '../widgets/transaction_tile.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_form_screen.dart';

class TransactionsScreen extends StatefulWidget {
  final int refreshTrigger;
  final VoidCallback onChanged;

  const TransactionsScreen({
    super.key,
    this.refreshTrigger = 0,
    required this.onChanged,
  });

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _searchQuery = '';
  String _selectedType = 'all';
  String _selectedCategory = 'all';
  String _selectedSource = 'all';
  String _datePreset = 'all'; // 'all', 'today', 'week', 'month', 'last_month', 'custom'
  DateTimeRange? _customDateRange;
  String _sortBy = 'date_desc'; // 'date_desc', 'date_asc', 'amount_desc', 'amount_asc'

  late Future<List<MoneyTransaction>> _future;
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TransactionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  ({DateTime? start, DateTime? end}) _resolveDateBounds() {
    final now = DateTime.now();
    switch (_datePreset) {
      case 'today':
        return (
          start: DateTime(now.year, now.month, now.day, 0, 0, 0),
          end: DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
        );
      case 'week':
        final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
        return (
          start: start,
          end: DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
        );
      case 'month':
        return (
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999),
        );
      case 'last_month':
        final prev = DateTime(now.year, now.month - 1, 1);
        return (
          start: prev,
          end: DateTime(prev.year, prev.month + 1, 0, 23, 59, 59, 999),
        );
      case 'custom':
        if (_customDateRange == null) return (start: null, end: null);
        return (
          start: DateTime(
            _customDateRange!.start.year,
            _customDateRange!.start.month,
            _customDateRange!.start.day,
          ),
          end: DateTime(
            _customDateRange!.end.year,
            _customDateRange!.end.month,
            _customDateRange!.end.day,
            23,
            59,
            59,
            999,
          ),
        );
      default:
        return (start: null, end: null);
    }
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _selectedType != 'all' ||
      _selectedCategory != 'all' ||
      _selectedSource != 'all' ||
      _datePreset != 'all';

  void _load() {
    final bounds = _resolveDateBounds();
    setState(() {
      _future = DatabaseService.instance.getFilteredTransactions(
        query: _searchQuery,
        type: _selectedType,
        category: _selectedCategory,
        source: _selectedSource,
        sortBy: _sortBy,
        startDate: bounds.start,
        endDate: bounds.end,
      );
    });
  }

  void _clearAllFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedType = 'all';
      _selectedCategory = 'all';
      _selectedSource = 'all';
      _datePreset = 'all';
      _customDateRange = null;
    });
    _load();
  }

  Future<void> _selectDateFilter(String value) async {
    if (value == 'custom') {
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: now.add(const Duration(days: 365)),
        initialDateRange: _customDateRange ??
            DateTimeRange(
              start: now.subtract(const Duration(days: 7)),
              end: now,
            ),
      );
      if (!mounted) return;
      if (picked != null) {
        setState(() {
          _datePreset = 'custom';
          _customDateRange = picked;
        });
        _load();
      }
      return;
    }

    setState(() {
      _datePreset = value;
      if (value != 'custom') _customDateRange = null;
    });
    _load();
  }

  Future<void> _edit(MoneyTransaction t) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TransactionFormScreen(transaction: t),
      ),
    );

    if (!mounted) return;
    if (result == true) {
      _load();
      widget.onChanged();
    }
  }

  Future<void> _delete(MoneyTransaction t) async {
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
        widget.onChanged();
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

  void _showDetails(MoneyTransaction t) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionDetailSheet(
        transaction: t,
        onEdit: () => _edit(t),
        onDelete: () => _delete(t),
      ),
    );
  }

  // Groups list of transactions by "Month Year" (e.g. November 2026)
  Map<String, List<MoneyTransaction>> _groupByMonth(List<MoneyTransaction> items) {
    final map = <String, List<MoneyTransaction>>{};
    for (final item in items) {
      final key = DateFormat('MMMM yyyy').format(item.date);
      map.putIfAbsent(key, () => []).add(item);
    }
    return map;
  }

  String _datePresetLabel() {
    switch (_datePreset) {
      case 'today':
        return 'Today';
      case 'week':
        return 'Last 7 Days';
      case 'month':
        return 'This Month';
      case 'last_month':
        return 'Last Month';
      case 'custom':
        if (_customDateRange != null) {
          return '${DateFormat('d MMM').format(_customDateRange!.start)}–${DateFormat('d MMM').format(_customDateRange!.end)}';
        }
        return 'Custom Range';
      default:
        return 'All Dates';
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
              'Transactions',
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
              PopupMenuButton<String>(
                tooltip: 'Sort Transactions',
                icon: Icon(Icons.sort_rounded, color: onSurface.withOpacity(0.8)),
                onSelected: (v) {
                  setState(() => _sortBy = v);
                  _load();
                },
                itemBuilder: (_) => [
                  _sortMenuItem('date_desc', 'Newest First'),
                  _sortMenuItem('date_asc', 'Oldest First'),
                  _sortMenuItem('amount_desc', 'Highest Amount'),
                  _sortMenuItem('amount_asc', 'Lowest Amount'),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: Column(
            children: [
              // Search Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(color: onSurface),
                  decoration: InputDecoration(
                    hintText: 'Search merchant, category, amount, or bank...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchDebounce?.cancel();
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                              _load();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: theme.cardColor,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: isDark
                            ? theme.colorScheme.outlineVariant.withOpacity(0.4)
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: isDark
                            ? theme.colorScheme.outlineVariant.withOpacity(0.4)
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    _searchDebounce?.cancel();
                    setState(() => _searchQuery = v);
                    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
                      if (mounted) _load();
                    });
                  },
                ),
              ),

              // Filters Row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    _filterChip(
                      label: 'All',
                      isSelected: !_hasActiveFilters,
                      onTap: _clearAllFilters,
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: 'Expenses',
                      isSelected: _selectedType == 'expense',
                      onTap: () {
                        setState(() => _selectedType = _selectedType == 'expense' ? 'all' : 'expense');
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: 'Income',
                      isSelected: _selectedType == 'income',
                      onTap: () {
                        setState(() => _selectedType = _selectedType == 'income' ? 'all' : 'income');
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: '⚡ Auto SMS',
                      isSelected: _selectedSource == 'auto',
                      onTap: () {
                        setState(() => _selectedSource = _selectedSource == 'auto' ? 'all' : 'auto');
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                    _dateFilterMenu(theme, isDark),
                    const SizedBox(width: 8),
                    _categoryFilterDropdown(),
                  ],
                ),
              ),

              const SizedBox(height: 6),

              // Transactions List Grouped by Month
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => _load(),
                  child: FutureBuilder<List<MoneyTransaction>>(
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
                              height: 320,
                              child: AppErrorView(
                                title: 'Unable to load transactions',
                                onRetry: _load,
                              ),
                            ),
                          ],
                        );
                      }

                      final items = snapshot.data ?? [];

                      if (items.isEmpty) {
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(20, 40, 20, 40),
                          children: [
                            AppEmptyView(
                              icon: _hasActiveFilters ? Icons.search_off_rounded : Icons.receipt_long_rounded,
                              title: 'No transactions found',
                              subtitle: _hasActiveFilters
                                  ? 'Try adjusting your search query, category, or date filters.'
                                  : 'Tap "Add Transaction" below or "Scan SMS" on the Dashboard to get started.',
                              action: _hasActiveFilters
                                  ? OutlinedButton.icon(
                                      onPressed: _clearAllFilters,
                                      icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                                      label: const Text('Clear All Filters'),
                                    )
                                  : null,
                            ),
                          ],
                        );
                      }

                      // When sorting by amount, render a flat list so order isn't scrambled across month groups
                      if (_sortBy == 'amount_desc' || _sortBy == 'amount_asc') {
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                          itemCount: items.length,
                          itemBuilder: (context, i) {
                            final t = items[i];
                            return ModernTransactionTile(
                              transaction: t,
                              hideAmount: hideBalances,
                              onTap: () => _showDetails(t),
                              onEdit: () => _edit(t),
                              onDelete: () => _delete(t),
                            );
                          },
                        );
                      }

                      final grouped = _groupByMonth(items);

                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                        itemCount: grouped.keys.length,
                        itemBuilder: (context, index) {
                          final monthKey = grouped.keys.elementAt(index);
                          final monthTxns = grouped[monthKey]!;

                          final monthExpense = monthTxns
                              .where((t) => t.type == 'expense')
                              .fold<double>(0, (s, t) => s + t.amount);
                          final monthIncome = monthTxns
                              .where((t) => t.type == 'income')
                              .fold<double>(0, (s, t) => s + t.amount);

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        monthKey,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: onSurface.withOpacity(0.75),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        monthIncome > 0
                                            ? 'In: ${CurrencyHelper.formatMasked(monthIncome, hide: hideBalances, compact: true)} • Out: ${CurrencyHelper.formatMasked(monthExpense, hide: hideBalances, compact: true)}'
                                            : 'Spent: ${CurrencyHelper.formatMasked(monthExpense, hide: hideBalances, compact: true)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ...monthTxns.map(
                                (t) => ModernTransactionTile(
                                  transaction: t,
                                  hideAmount: hideBalances,
                                  onTap: () => _showDetails(t),
                                  onEdit: () => _edit(t),
                                  onDelete: () => _delete(t),
                                ),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  PopupMenuItem<String> _sortMenuItem(String value, String label) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(
            _sortBy == value ? Icons.check_rounded : Icons.circle_outlined,
            size: 16,
            color: _sortBy == value ? const Color(0xFF0D9488) : Colors.grey,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

  Widget _dateFilterMenu(ThemeData theme, bool isDark) {
    final isSelected = _datePreset != 'all';
    final selectedBg = isDark ? const Color(0xFF059669) : const Color(0xFF0F172A);
    final unselectedBg = theme.cardColor;

    return PopupMenuButton<String>(
      onSelected: _selectDateFilter,
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'all', child: Text('All Dates')),
        PopupMenuItem(value: 'today', child: Text('Today')),
        PopupMenuItem(value: 'week', child: Text('Last 7 Days')),
        PopupMenuItem(value: 'month', child: Text('This Month')),
        PopupMenuItem(value: 'last_month', child: Text('Last Month')),
        PopupMenuItem(value: 'custom', child: Text('Custom Date Range...')),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : unselectedBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? selectedBg
                : (isDark ? theme.colorScheme.outlineVariant.withOpacity(0.4) : Colors.grey.shade200),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 13,
              color: isSelected ? Colors.white : (isDark ? Colors.grey.shade300 : const Color(0xFF334155)),
            ),
            const SizedBox(width: 5),
            Text(
              _datePresetLabel(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : (isDark ? Colors.grey.shade300 : const Color(0xFF334155)),
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              size: 16,
              color: isSelected ? Colors.white : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final selectedBg = isDark ? const Color(0xFF059669) : const Color(0xFF0F172A);
    final unselectedBg = theme.cardColor;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : unselectedBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? selectedBg
                : (isDark ? theme.colorScheme.outlineVariant.withOpacity(0.4) : Colors.grey.shade200),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : (isDark ? Colors.grey.shade300 : const Color(0xFF334155)),
          ),
        ),
      ),
    );
  }

  Widget _categoryFilterDropdown() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final isSelected = _selectedCategory != 'all';
    final selectedBg = isDark ? const Color(0xFF059669) : const Color(0xFF0F172A);
    final unselectedBg = theme.cardColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected ? selectedBg : unselectedBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? selectedBg
              : (isDark ? theme.colorScheme.outlineVariant.withOpacity(0.4) : Colors.grey.shade200),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedCategory,
          isDense: true,
          icon: Icon(
            Icons.arrow_drop_down,
            color: isSelected ? Colors.white : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
            size: 18,
          ),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : (isDark ? Colors.grey.shade200 : const Color(0xFF334155)),
          ),
          selectedItemBuilder: (context) {
            return [
              Center(
                child: Text(
                  'All Categories',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : (isDark ? Colors.grey.shade200 : const Color(0xFF334155)),
                  ),
                ),
              ),
              ...AppCategory.all.map(
                (c) => Center(
                  child: Text(
                    c.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : (isDark ? Colors.grey.shade200 : const Color(0xFF334155)),
                    ),
                  ),
                ),
              ),
            ];
          },
          dropdownColor: theme.cardColor,
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(
                'All Categories',
                style: TextStyle(color: isDark ? Colors.white : const Color(0xFF334155)),
              ),
            ),
            ...AppCategory.all.map(
              (c) => DropdownMenuItem(
                value: c.name,
                child: Text(
                  c.name,
                  style: TextStyle(color: isDark ? Colors.white : const Color(0xFF334155)),
                ),
              ),
            ),
          ],
          onChanged: (v) {
            if (v != null) {
              setState(() => _selectedCategory = v);
              _load();
            }
          },
        ),
      ),
    );
  }
}
