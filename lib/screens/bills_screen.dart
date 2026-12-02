import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/app_category.dart';
import '../models/bill_reminder.dart';
import '../services/alert_and_notification_service.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/category_icon_badge.dart';
import '../widgets/status_view.dart';

class BillsScreen extends StatefulWidget {
  final int refreshTrigger;
  final VoidCallback onDataChanged;

  const BillsScreen({
    super.key,
    this.refreshTrigger = 0,
    required this.onDataChanged,
  });

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  late Future<List<BillReminder>> _future;
  int _filterTab = 0; // 0: Pending / Due, 1: Paid

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BillsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _load();
    }
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _future = DatabaseService.instance.getBills(
        isPaid: _filterTab == 1 ? true : false,
      );
    });
  }

  Future<void> _showAddOrEditBillDialog([BillReminder? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _BillFormDialog(existing: existing),
    );
    if (!mounted) return;
    if (saved == true) {
      _load();
      widget.onDataChanged();
    }
  }

  Future<void> _markPaid(BillReminder bill) async {
    final recordExpense = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark Bill as Paid?'),
        content: Text(
          'Mark "${bill.name}" (${CurrencyHelper.format(bill.amount)}) as paid?\n\nWould you also like to automatically record an expense transaction for this bill?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Mark Paid Only'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Record Expense & Pay'),
          ),
        ],
      ),
    );

    if (!mounted || recordExpense == null || bill.id == null) return;

    try {
      await DatabaseService.instance.markBillPaid(bill.id!, createTransaction: recordExpense);
      await AlertAndNotificationService.instance.cancelBillNotification(bill.id!);
      if (!mounted) return;
      _load();
      widget.onDataChanged();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ "${bill.name}" marked as paid!'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update bill status. Please try again.')),
      );
    }
  }

  Future<void> _deleteBill(BillReminder bill) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Bill?'),
        content: Text('Delete reminder for "${bill.name}" permanently?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirm == true && bill.id != null) {
      try {
        await DatabaseService.instance.deleteBill(bill.id!);
        await AlertAndNotificationService.instance.cancelBillNotification(bill.id!);
        if (!mounted) return;
        _load();
        widget.onDataChanged();
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete bill. Please try again.')),
        );
      }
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
              'Bills & Reminders',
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
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            onPressed: () => _showAddOrEditBillDialog(),
            icon: const Icon(Icons.add_alert_rounded),
            label: const Text('Add Bill', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _load(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
              children: [
                // Tabs: Pending vs Paid
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? theme.colorScheme.outlineVariant.withOpacity(0.5) : Colors.grey.shade200,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _filterTab = 0);
                            _load();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _filterTab == 0
                                  ? (isDark ? const Color(0xFF059669) : const Color(0xFF0F172A))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(
                              child: Text(
                                'Due & Upcoming',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: _filterTab == 0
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
                          onTap: () {
                            setState(() => _filterTab = 1);
                            _load();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _filterTab == 1
                                  ? (isDark ? const Color(0xFF059669) : const Color(0xFF0F172A))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(
                              child: Text(
                                'Paid History',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: _filterTab == 1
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

                FutureBuilder<List<BillReminder>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }

                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: AppErrorView(
                          title: 'Unable to load bills',
                          onRetry: _load,
                        ),
                      );
                    }

                    final bills = snapshot.data ?? [];

                    if (bills.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: AppEmptyView(
                          icon: Icons.notifications_none_rounded,
                          title: _filterTab == 0 ? 'No upcoming bills due' : 'No paid bills recorded',
                          subtitle: _filterTab == 0
                              ? 'Tap "+ Add Bill" to schedule payment reminders for rent, electricity, wifi, or credit cards.'
                              : 'Bills marked as paid will show up here.',
                        ),
                      );
                    }

                    return Column(
                      children: bills.map((b) => _buildBillCard(b, hideBalances)).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBillCard(BillReminder b, bool hideBalances) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    Color statusColor = const Color(0xFF10B981);
    Color statusBg = isDark ? const Color(0xFF065F46).withOpacity(0.3) : const Color(0xFFCCFBF1);

    if (b.isPaid) {
      statusColor = const Color(0xFF10B981);
      statusBg = isDark ? const Color(0xFF065F46).withOpacity(0.3) : const Color(0xFFD1FAE5);
    } else if (b.isOverdue) {
      statusColor = const Color(0xFFEF4444);
      statusBg = isDark ? const Color(0xFF7F1D1D).withOpacity(0.3) : const Color(0xFFFEE2E2);
    } else if (b.isDueToday || b.daysUntilDue == 1) {
      statusColor = const Color(0xFFF59E0B);
      statusBg = isDark ? const Color(0xFF78350F).withOpacity(0.3) : const Color(0xFFFEF3C7);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? theme.colorScheme.outlineVariant.withOpacity(0.5) : theme.colorScheme.outlineVariant,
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryIconBadge(
                categoryName: b.category,
                size: 44,
                iconSize: 22,
                borderRadius: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${b.category} • ${DateFormat('d MMM yyyy').format(b.dueDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                          ),
                        ),
                        if (b.recurrence != 'one-time') ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withOpacity(0.08) : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              b.recurrence,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    CurrencyHelper.formatMasked(b.amount, hide: hideBalances),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      b.statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!b.isPaid)
                Flexible(
                  child: TextButton.icon(
                    onPressed: () => _markPaid(b),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 18, color: Color(0xFF059669)),
                    label: const Text(
                      'Mark as Paid',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                    ),
                  ),
                )
              else
                Flexible(
                  child: Text(
                    'Paid on ${b.paidDate != null ? DateFormat('d MMM').format(b.paidDate!) : 'Completed'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF10B981)),
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showAddOrEditBillDialog(b),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.red),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _deleteBill(b),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BillFormDialog extends StatefulWidget {
  final BillReminder? existing;

  const _BillFormDialog({this.existing});

  @override
  State<_BillFormDialog> createState() => _BillFormDialogState();
}

class _BillFormDialogState extends State<_BillFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;

  late String _category;
  late DateTime _dueDate;
  late int _reminderDays;
  late String _recurrence;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _amountController = TextEditingController(text: e != null ? e.amount.toString() : '');
    _notesController = TextEditingController(text: e?.notes ?? '');
    _category = e?.category ?? 'Bills & Utilities';
    _dueDate = e?.dueDate ?? DateTime.now().add(const Duration(days: 3));
    _reminderDays = e?.reminderDaysBefore ?? 3;
    _recurrence = e?.recurrence ?? 'monthly';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Bill Reminder' : 'Edit Bill'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Bill Name',
                hintText: 'e.g. Electricity, Rent, Internet',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (₹)',
                prefixText: '₹ ',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _category,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: AppCategory.expenseCategories.map((c) {
                return DropdownMenuItem(value: c.name, child: Text(c.name, overflow: TextOverflow.ellipsis));
              }).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 730)),
                );
                if (picked != null && mounted) {
                  setState(() => _dueDate = picked);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.06) : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Due Date', style: TextStyle(fontWeight: FontWeight.w500, color: onSurface)),
                    Flexible(
                      child: Text(
                        DateFormat('dd MMM yyyy').format(_dueDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _reminderDays,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Remind'),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('On Due Date', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 1, child: Text('1 Day Before', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 3, child: Text('3 Days Before', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 7, child: Text('7 Days Before', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _reminderDays = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _recurrence,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Repeats'),
                    items: const [
                      DropdownMenuItem(value: 'one-time', child: Text('One-time', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'monthly', child: Text('Monthly', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'weekly', child: Text('Weekly', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'yearly', child: Text('Yearly', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _recurrence = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            final name = _nameController.text.trim();
            final amount = double.tryParse(_amountController.text.trim().replaceAll(',', '')) ?? 0.0;
            if (name.isEmpty) {
              setState(() => _error = 'Please enter a bill name');
              return;
            }
            if (amount <= 0) {
              setState(() => _error = 'Please enter a valid amount greater than 0');
              return;
            }

            final existing = widget.existing;
            final navigator = Navigator.of(context);
            final bill = BillReminder(
              id: existing?.id,
              name: name,
              amount: amount,
              category: _category,
              dueDate: _dueDate,
              reminderDaysBefore: _reminderDays,
              recurrence: _recurrence,
              isPaid: existing?.isPaid ?? false,
              paidDate: existing?.paidDate,
              notes: _notesController.text.trim(),
            );

            if (existing == null) {
              final id = await DatabaseService.instance.insertBill(bill);
              await AlertAndNotificationService.instance.scheduleBillNotification(bill.copyWith(id: id));
            } else {
              await DatabaseService.instance.updateBill(bill);
              await AlertAndNotificationService.instance.scheduleBillNotification(bill);
            }

            if (mounted) navigator.pop(true);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
