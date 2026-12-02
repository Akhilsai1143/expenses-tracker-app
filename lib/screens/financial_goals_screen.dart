import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/financial_goal.dart';
import '../services/alert_and_notification_service.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../utils/currency_helper.dart';
import '../widgets/status_view.dart';

class FinancialGoalsScreen extends StatefulWidget {
  final VoidCallback onDataChanged;

  const FinancialGoalsScreen({
    super.key,
    required this.onDataChanged,
  });

  @override
  State<FinancialGoalsScreen> createState() => _FinancialGoalsScreenState();
}

class _FinancialGoalsScreenState extends State<FinancialGoalsScreen> {
  late Future<List<FinancialGoal>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _future = DatabaseService.instance.getGoals();
    });
  }

  Future<void> _showAddOrEditGoalDialog([FinancialGoal? existing]) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => _GoalFormDialog(existing: existing),
    );
    if (!mounted) return;
    if (result == true) {
      _load();
      widget.onDataChanged();
    }
  }

  Future<void> _contributeToGoal(FinancialGoal goal) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ContributeGoalDialog(goal: goal),
    );
    if (!mounted) return;
    if (result == true) {
      _load();
      widget.onDataChanged();
    }
  }

  Future<void> _deleteGoal(FinancialGoal goal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Savings Goal?'),
        content: Text('Delete "${goal.name}"? Recorded savings progress will be removed.'),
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
    if (confirm == true && goal.id != null) {
      try {
        await DatabaseService.instance.deleteGoal(goal.id!);
        if (!mounted) return;
        _load();
        widget.onDataChanged();
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete goal. Please try again.')),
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
          appBar: AppBar(
            title: Text(
              'Financial Goals',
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
            backgroundColor: const Color(0xFF0D9488),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            onPressed: () => _showAddOrEditGoalDialog(),
            icon: const Icon(Icons.flag_rounded),
            label: const Text('New Goal', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: RefreshIndicator(
            onRefresh: () async => _load(),
            child: FutureBuilder<List<FinancialGoal>>(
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
                          title: 'Unable to load goals',
                          message: 'Could not read your saved savings milestones. Please try again.',
                          onRetry: _load,
                        ),
                      ),
                    ],
                  );
                }

                final goals = snapshot.data ?? [];

                final totalTarget = goals.fold<double>(0, (s, g) => s + g.targetAmount);
                final totalSaved = goals.fold<double>(0, (s, g) => s + g.currentAmount);
                final overallRatio = totalTarget <= 0 ? 0.0 : (totalSaved / totalTarget).clamp(0.0, 1.0);

                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 110),
                  children: [
                    // Goals Summary Banner
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E293B), Color(0xFF334155)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.14),
                            blurRadius: 12,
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
                                  'TOTAL SAVINGS TARGET',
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
                              Text(
                                '${(overallRatio * 100).toStringAsFixed(0)}% Achieved',
                                style: const TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            CurrencyHelper.formatMasked(totalSaved, hide: hideBalances),
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'saved out of ${CurrencyHelper.formatMasked(totalTarget, hide: hideBalances)} target across ${goals.length} ${goals.length == 1 ? 'goal' : 'goals'}',
                            style: const TextStyle(fontSize: 12, color: Colors.white60),
                          ),
                          const SizedBox(height: 14),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: overallRatio,
                              minHeight: 10,
                              backgroundColor: Colors.white24,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      'Your Active Targets',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (goals.isEmpty)
                      const AppEmptyView(
                        icon: Icons.track_changes_rounded,
                        title: 'No financial goals set yet',
                        subtitle: 'Set savings milestones such as "Emergency Fund", "Save ₹5,000 this month", or "New Phone" to track money set aside.',
                      )
                    else
                      ...goals.map((g) => _buildGoalCard(g, theme, isDark, hideBalances)),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildGoalCard(FinancialGoal g, ThemeData theme, bool isDark, bool hideBalances) {
    final pct = (g.progressRatio * 100).round();
    final isAchieved = g.isAchieved;
    final onSurface = theme.colorScheme.onSurface;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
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
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isAchieved
                    ? (isDark ? const Color(0xFF065F46).withOpacity(0.35) : const Color(0xFFD1FAE5))
                    : (isDark ? const Color(0xFF075985).withOpacity(0.35) : const Color(0xFFE0F2FE)),
                child: Icon(
                  isAchieved ? Icons.check_circle_rounded : Icons.savings_rounded,
                  color: isAchieved
                      ? const Color(0xFF10B981)
                      : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    Text(
                      'Target Date: ${DateFormat('dd MMM yyyy').format(g.targetDate)}',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: isAchieved
                      ? const Color(0xFF10B981)
                      : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.65),
                ),
                padding: EdgeInsets.zero,
                onSelected: (v) {
                  if (v == 'edit') _showAddOrEditGoalDialog(g);
                  if (v == 'delete') _deleteGoal(g);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: g.progressRatio,
              minHeight: 10,
              backgroundColor: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF1F5F9),
              color: isAchieved ? const Color(0xFF10B981) : const Color(0xFF0D9488),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Saved: ${CurrencyHelper.formatMasked(g.currentAmount, hide: hideBalances)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: onSurface),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Goal: ${CurrencyHelper.formatMasked(g.targetAmount, hide: hideBalances)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isAchieved
                  ? (isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5))
                  : (isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  isAchieved ? Icons.verified_rounded : Icons.lightbulb_outline_rounded,
                  size: 14,
                  color: isAchieved ? const Color(0xFF10B981) : const Color(0xFF0D9488),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    g.motivationalMessage,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isAchieved
                          ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF059669))
                          : onSurface.withOpacity(0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (!isAchieved) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => _contributeToGoal(g),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('+ Add Savings to Goal', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GoalFormDialog extends StatefulWidget {
  final FinancialGoal? existing;

  const _GoalFormDialog({this.existing});

  @override
  State<_GoalFormDialog> createState() => _GoalFormDialogState();
}

class _GoalFormDialogState extends State<_GoalFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _targetController;
  late final TextEditingController _currentController;
  late final TextEditingController _notesController;
  late DateTime _targetDate;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _targetController = TextEditingController(text: e != null ? e.targetAmount.toStringAsFixed(0) : '');
    _currentController = TextEditingController(text: e != null ? e.currentAmount.toStringAsFixed(0) : '0');
    _notesController = TextEditingController(text: e?.notes ?? '');
    _targetDate = e?.targetDate ?? DateTime.now().add(const Duration(days: 90));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _currentController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;

    return AlertDialog(
      title: Text(widget.existing == null ? 'Create Savings Goal' : 'Edit Goal'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Goal Name',
                hintText: 'e.g. Emergency Fund, Vacation, New Laptop',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _targetController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Target Amount (₹)',
                prefixText: '₹ ',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _currentController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Currently Saved (₹)',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _targetDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (picked != null && mounted) {
                  setState(() => _targetDate = picked);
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
                    Text('Target Date', style: TextStyle(fontWeight: FontWeight.w500, color: onSurface)),
                    Flexible(
                      child: Text(
                        DateFormat('dd MMM yyyy').format(_targetDate),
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
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            final name = _nameController.text.trim();
            final target = double.tryParse(_targetController.text.trim().replaceAll(',', '')) ?? 0.0;
            final current = double.tryParse(_currentController.text.trim().replaceAll(',', '')) ?? 0.0;
            if (name.isEmpty) {
              setState(() => _error = 'Please enter a goal name');
              return;
            }
            if (target <= 0) {
              setState(() => _error = 'Target amount must be greater than 0');
              return;
            }

            final existing = widget.existing;
            final navigator = Navigator.of(context);
            final goal = FinancialGoal(
              id: existing?.id,
              name: name,
              targetAmount: target,
              currentAmount: current < 0 ? 0.0 : current,
              startDate: existing?.startDate ?? DateTime.now(),
              targetDate: _targetDate,
              status: current >= target ? 'completed' : 'in_progress',
              notes: _notesController.text.trim(),
            );

            if (existing == null) {
              await DatabaseService.instance.insertGoal(goal);
            } else {
              await DatabaseService.instance.updateGoal(goal);
            }

            if (mounted) navigator.pop(true);
          },
          child: const Text('Save Goal'),
        ),
      ],
    );
  }
}

class _ContributeGoalDialog extends StatefulWidget {
  final FinancialGoal goal;

  const _ContributeGoalDialog({required this.goal});

  @override
  State<_ContributeGoalDialog> createState() => _ContributeGoalDialogState();
}

class _ContributeGoalDialogState extends State<_ContributeGoalDialog> {
  final _amountController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add Savings to "${widget.goal.name}"'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Remaining: ${CurrencyHelper.format(widget.goal.remainingAmount)}',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount to Add (₹)',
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
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () async {
            final amount = double.tryParse(_amountController.text.trim().replaceAll(',', '')) ?? 0.0;
            if (amount <= 0) {
              setState(() => _error = 'Enter an amount greater than 0');
              return;
            }
            if (widget.goal.id != null) {
              final navigator = Navigator.of(context);
              await DatabaseService.instance.contributeToGoal(widget.goal.id!, amount);
              final updatedGoal = widget.goal.copyWith(
                currentAmount: widget.goal.currentAmount + amount,
              );
              await AlertAndNotificationService.instance.evaluateGoalMilestones(updatedGoal);
              if (mounted) navigator.pop(true);
            }
          },
          child: const Text('Add Savings'),
        ),
      ],
    );
  }
}
