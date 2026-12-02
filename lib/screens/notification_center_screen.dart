import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/app_notification.dart';
import '../services/database_service.dart';
import '../widgets/status_view.dart';
import 'bills_screen.dart';
import 'budget_screen.dart';
import 'financial_goals_screen.dart';
import 'monthly_savings_screen.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_form_screen.dart';
import 'transactions_screen.dart';

class NotificationCenterScreen extends StatefulWidget {
  final VoidCallback onDataChanged;

  const NotificationCenterScreen({
    super.key,
    required this.onDataChanged,
  });

  @override
  State<NotificationCenterScreen> createState() => _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  late Future<List<AppNotification>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _future = DatabaseService.instance.getAppNotifications();
    });
  }

  Future<void> _markAllAsRead() async {
    await DatabaseService.instance.markAllNotificationsAsRead();
    if (!mounted) return;
    widget.onDataChanged();
    _load();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All notifications marked as read')),
    );
  }

  Future<void> _markOneAsRead(AppNotification notification) async {
    if (notification.id == null || notification.isRead) return;
    await DatabaseService.instance.markNotificationAsRead(notification.id!);
    if (!mounted) return;
    widget.onDataChanged();
    _load();
  }

  Future<void> _onTapNotification(AppNotification notification) async {
    await _markOneAsRead(notification);
    if (!mounted) return;

    final relatedType = notification.relatedType;
    if (relatedType == 'transaction') {
      if (notification.relatedId != null) {
        final txn = await DatabaseService.instance.getTransactionById(notification.relatedId!);
        if (!mounted) return;
        if (txn != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => TransactionDetailSheet(
              transaction: txn,
              onEdit: () async {
                final res = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => TransactionFormScreen(transaction: txn)),
                );
                if (res == true && mounted) {
                  widget.onDataChanged();
                  _load();
                }
              },
              onDelete: () async {
                if (txn.id != null) {
                  await DatabaseService.instance.deleteTransaction(txn.id!);
                  if (mounted) {
                    widget.onDataChanged();
                    _load();
                  }
                }
              },
            ),
          );
          return;
        }
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TransactionsScreen(onChanged: widget.onDataChanged),
        ),
      );
    } else if (relatedType == 'budget') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BudgetScreen()),
      );
    } else if (relatedType == 'bill') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BillsScreen(onDataChanged: widget.onDataChanged),
        ),
      );
    } else if (relatedType == 'goal') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FinancialGoalsScreen(onDataChanged: widget.onDataChanged),
        ),
      );
    } else if (relatedType == 'monthly_savings') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MonthlySavingsScreen()),
      );
    } else if (relatedType == 'dashboard') {
      Navigator.pop(context);
    }
  }

  Future<void> _clearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Notifications?'),
        content: const Text('This will delete all notification history from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirm == true) {
      try {
        await DatabaseService.instance.clearAlerts();
        if (!mounted) return;
        widget.onDataChanged();
        _load();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notifications cleared')),
        );
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not clear notifications. Please try again.')),
        );
      }
    }
  }

  Color _getTypeColor(String type) {
    switch (type) {
      case AppNotificationType.expenseRecorded:
        return const Color(0xFFEF4444);
      case AppNotificationType.incomeReceived:
        return const Color(0xFF10B981);
      case AppNotificationType.budgetWarning:
        return const Color(0xFFF59E0B);
      case AppNotificationType.budgetExceeded:
        return const Color(0xFFDC2626);
      case AppNotificationType.lowBalance:
        return const Color(0xFFEA580C);
      case AppNotificationType.billReminder:
        return const Color(0xFF3B82F6);
      case AppNotificationType.goalMilestone:
        return const Color(0xFF059669);
      case AppNotificationType.unusualSpending:
        return const Color(0xFF8B5CF6);
      case AppNotificationType.dailySummary:
        return const Color(0xFF0D9488);
      case AppNotificationType.monthlySavings:
        return const Color(0xFF0284C7);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  IconData _getTypeIcon(String type) {
    switch (type) {
      case AppNotificationType.expenseRecorded:
        return Icons.receipt_long_rounded;
      case AppNotificationType.incomeReceived:
        return Icons.south_west_rounded;
      case AppNotificationType.budgetWarning:
        return Icons.warning_amber_rounded;
      case AppNotificationType.budgetExceeded:
        return Icons.error_outline_rounded;
      case AppNotificationType.lowBalance:
        return Icons.account_balance_wallet_rounded;
      case AppNotificationType.billReminder:
        return Icons.event_note_rounded;
      case AppNotificationType.goalMilestone:
        return Icons.flag_rounded;
      case AppNotificationType.unusualSpending:
        return Icons.trending_up_rounded;
      case AppNotificationType.dailySummary:
        return Icons.summarize_rounded;
      case AppNotificationType.monthlySavings:
        return Icons.savings_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  String _getTypeTag(String type) {
    switch (type) {
      case AppNotificationType.expenseRecorded:
        return 'Expense';
      case AppNotificationType.incomeReceived:
        return 'Income';
      case AppNotificationType.budgetWarning:
        return 'Budget Warning';
      case AppNotificationType.budgetExceeded:
        return 'Budget Exceeded';
      case AppNotificationType.lowBalance:
        return 'Low Balance';
      case AppNotificationType.billReminder:
        return 'Bill Reminder';
      case AppNotificationType.goalMilestone:
        return 'Savings Goal';
      case AppNotificationType.unusualSpending:
        return 'Unusual Spending';
      case AppNotificationType.dailySummary:
        return 'Daily Summary';
      case AppNotificationType.monthlySavings:
        return 'Monthly Savings';
      default:
        return 'Notice';
    }
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday, ${DateFormat('h:mm a').format(dt)}';
    return DateFormat('MMM d, h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Notification Center',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: onSurface,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Mark all as read',
            icon: Icon(
              Icons.done_all_rounded,
              color: onSurface.withOpacity(0.8),
            ),
            onPressed: _markAllAsRead,
          ),
          IconButton(
            tooltip: 'Clear All',
            icon: Icon(
              Icons.delete_sweep_outlined,
              color: onSurface.withOpacity(0.75),
            ),
            onPressed: _clearAll,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: FutureBuilder<List<AppNotification>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return AppErrorView(
              title: 'Unable to load notifications',
              message: 'Could not retrieve your notification history right now. Please try again.',
              onRetry: _load,
            );
          }

          final items = snapshot.data ?? [];

          if (items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: AppEmptyView(
                  icon: Icons.notifications_off_rounded,
                  title: 'No Notifications Yet',
                  subtitle:
                      'Expense alerts, budget warnings, low balance notices, bill reminders, and goal milestones will appear here.',
                ),
              ),
            );
          }

          final unreadCount = items.where((n) => !n.isRead).length;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      unreadCount > 0 ? '$unreadCount unread notification${unreadCount == 1 ? '' : 's'}' : 'All caught up',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: unreadCount > 0 ? const Color(0xFF0D9488) : onSurface.withOpacity(0.6),
                      ),
                    ),
                    if (unreadCount > 0)
                      TextButton(
                        onPressed: _markAllAsRead,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Mark all read', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final n = items[index];
                    final color = _getTypeColor(n.type);
                    final icon = _getTypeIcon(n.type);
                    final tag = _getTypeTag(n.type);

                    return InkWell(
                      onTap: () => _onTapNotification(n),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: n.isRead
                                ? (isDark
                                    ? theme.colorScheme.outlineVariant.withOpacity(0.5)
                                    : const Color(0xFFE2E8F0))
                                : color.withOpacity(0.45),
                            width: n.isRead ? 1 : 1.5,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(icon, color: color, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (!n.isRead)
                                                Container(
                                                  width: 7,
                                                  height: 7,
                                                  margin: const EdgeInsets.only(right: 6),
                                                  decoration: BoxDecoration(
                                                    color: color,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                              Flexible(
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: color.withOpacity(0.12),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Text(
                                                    tag,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: color,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _formatTimestamp(n.createdAt),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: onSurface.withOpacity(0.55),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      n.title,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800,
                                        color: onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      n.message,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: onSurface.withOpacity(0.75),
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!n.isRead)
                                IconButton(
                                  tooltip: 'Mark as read',
                                  icon: Icon(
                                    Icons.mark_email_read_outlined,
                                    size: 18,
                                    color: onSurface.withOpacity(0.55),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _markOneAsRead(n),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
