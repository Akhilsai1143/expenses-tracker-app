import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/app_category.dart';
import '../models/transaction.dart';
import '../services/alert_and_notification_service.dart';
import '../services/category_classifier.dart';
import '../services/database_service.dart';
import '../services/monthly_savings_service.dart';
import '../services/sms_parser.dart';
import '../utils/currency_helper.dart';
import '../widgets/category_grid_selector.dart';

class TransactionFormScreen extends StatefulWidget {
  final MoneyTransaction? transaction;

  const TransactionFormScreen({
    super.key,
    this.transaction,
  });

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _noteController = TextEditingController();

  String _type = 'expense';
  String _category = 'Food & Dining';
  String _paymentMethod = 'UPI';
  DateTime _date = DateTime.now();
  bool _saving = false;
  bool _updateRule = true;

  final List<String> _paymentMethods = [
    'UPI',
    'Card',
    'Cash',
    'Bank transfer',
    'Auto Debit',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;

    if (t != null) {
      _titleController.text = t.title;
      _amountController.text = t.amount.toString();
      _merchantController.text = t.merchant ?? '';
      _noteController.text = t.note.replaceAll(' • Needs Review', '').trim();
      _type = t.type;
      _category = t.category;
      _paymentMethod = _paymentMethods.contains(t.paymentMethod) ? t.paymentMethod : 'Other';
      _date = t.date;
    } else {
      _category = 'Food & Dining';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _merchantController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      if (!mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_date),
      );
      if (!mounted) return;

      setState(() {
        _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          time?.hour ?? _date.hour,
          time?.minute ?? _date.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final rawTitle = _titleController.text.trim();
    final merchant = _merchantController.text.trim().isNotEmpty
        ? _merchantController.text.trim()
        : null;

    final title = MoneyTransaction.resolveTitle(rawTitle, _category, merchant);
    final amount = double.tryParse(_amountController.text.trim().replaceAll(',', '')) ?? 0.0;
    if (amount <= 0) {
      if (mounted) setState(() => _saving = false);
      return;
    }

    final budgetCheck = await MonthlySavingsService.instance.checkCategoryBudgetExceeded(
      newAmount: amount,
      newType: _type,
      category: _category,
      transactionDate: _date,
      existingTransaction: widget.transaction,
    );

    if (budgetCheck != null && budgetCheck.isExceeded) {
      final symbol = await DatabaseService.instance.getSetting('currency_symbol', '₹');
      String fmt(double v) => CurrencyHelper.formatShort(v, symbol: symbol);

      if (!mounted) return;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${budgetCheck.category} budget exceeded'),
          content: Text(
            'Your remaining ${budgetCheck.category} budget is ${fmt(budgetCheck.displayRemainingBudget)}, but this expense is ${fmt(amount)}. It will exceed your budget by ${fmt(budgetCheck.exceededBy)}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue anyway'),
            ),
          ],
        ),
      );

      if (proceed != true) {
        if (mounted) setState(() => _saving = false);
        return;
      }
    }

    final cleanedNote = _noteController.text.replaceAll(' • Needs Review', '').trim();

    final transactionToSave = MoneyTransaction(
      id: widget.transaction?.id,
      title: title,
      category: _category,
      amount: amount,
      type: _type,
      date: _date,
      paymentMethod: _paymentMethod,
      note: cleanedNote,
      source: widget.transaction?.source ?? 'manual',
      merchant: merchant ?? widget.transaction?.merchant,
      bankName: widget.transaction?.bankName,
      referenceId: widget.transaction?.referenceId,
      rawSms: widget.transaction?.rawSms,
    );

    try {
      int? insertedId;
      if (widget.transaction == null) {
        insertedId = await DatabaseService.instance.insertTransaction(transactionToSave);
      } else {
        await DatabaseService.instance.updateTransaction(transactionToSave);

        if (_updateRule) {
          final candidateSource = SmsParser.extractStablePaymentSource(
            body: widget.transaction?.rawSms,
            merchant: merchant ?? widget.transaction?.merchant,
          );
          if (candidateSource != null) {
            final savedRule = await CategoryClassifier.learnCorrection(
              merchantOrTitle: candidateSource,
              category: _category,
            );
            final categoryChanged = widget.transaction!.category != _category ||
                widget.transaction!.note.contains('Needs Review');
            if (savedRule && categoryChanged && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Merchant category saved. Future transactions from this merchant will be categorized as $_category.',
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          }
        }
      }

      if (_type == 'expense' && widget.transaction == null && insertedId != null) {
        final saved = transactionToSave.copyWith(id: insertedId);
        await AlertAndNotificationService.instance.requestNotificationPermissionIfNeeded();
        await AlertAndNotificationService.instance.notifyExpenseSaved(saved);
        await AlertAndNotificationService.instance.evaluateUnusualSpending(saved);
      } else if (_type == 'income' && widget.transaction == null && insertedId != null) {
        await AlertAndNotificationService.instance.notifyIncomeReceived(
          transactionToSave.copyWith(id: insertedId),
        );
      }

      if (_type == 'expense') {
        final alert = await AlertAndNotificationService.instance.evaluateSpendingWarnings(
          category: _category,
          transactionDate: _date,
        );

        if (alert != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(alert.message),
              backgroundColor: alert.alertLevel >= 3 ? Colors.red.shade800 : Colors.amber.shade900,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }

      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save transaction. Please check your entries and try again.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final borderSide = BorderSide(
      color: isDark
          ? theme.colorScheme.outlineVariant.withOpacity(0.5)
          : theme.colorScheme.outlineVariant,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.transaction == null ? 'Add Transaction' : 'Edit Transaction',
          style: TextStyle(fontWeight: FontWeight.w700, color: onSurface),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
          children: [
            // Income / Expense Switcher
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
                        setState(() {
                          _type = 'expense';
                          _category = AppCategory.expenseCategories.first.name;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !_isIncome ? const Color(0xFFEF4444) : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.arrow_upward_rounded,
                              size: 16,
                              color: !_isIncome ? Colors.white : onSurface.withOpacity(0.6),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Expense',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: !_isIncome ? Colors.white : onSurface.withOpacity(0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _type = 'income';
                          _category = AppCategory.incomeCategories.first.name;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _isIncome ? const Color(0xFF10B981) : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.arrow_downward_rounded,
                              size: 16,
                              color: _isIncome ? Colors.white : onSurface.withOpacity(0.6),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Income',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _isIncome ? Colors.white : onSurface.withOpacity(0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Amount Input Card
            Container(
              padding: const EdgeInsets.all(18),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Amount',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withOpacity(0.6),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                    decoration: InputDecoration(
                      prefixText: '₹ ',
                      prefixStyle: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                      hintText: '0.00',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                    validator: (v) {
                      final val = double.tryParse((v ?? '').trim().replaceAll(',', ''));
                      if (val == null || val <= 0) {
                        return 'Please enter an amount greater than 0';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Title (Optional)
            TextFormField(
              controller: _titleController,
              style: TextStyle(color: onSurface),
              decoration: InputDecoration(
                labelText: 'Title / Description (Optional)',
                hintText: 'e.g. Swiggy, Uber (defaults to $_category)',
                prefixIcon: const Icon(Icons.edit_note_rounded),
                fillColor: theme.cardColor,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
              ),
            ),

            const SizedBox(height: 12),

            TextFormField(
              controller: _merchantController,
              style: TextStyle(color: onSurface),
              decoration: InputDecoration(
                labelText: 'Merchant / Payee (Optional)',
                hintText: 'e.g. Amazon, Shell, Starbucks',
                prefixIcon: const Icon(Icons.storefront_rounded),
                fillColor: theme.cardColor,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
              ),
            ),

            const SizedBox(height: 20),

            // Category Selector Grid
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Select Category',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                Flexible(
                  child: Text(
                    _category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF059669),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            CategoryGridSelector(
              selectedCategory: _category,
              isIncome: _isIncome,
              onSelected: (cat) => setState(() => _category = cat),
            ),

            const SizedBox(height: 20),

            // Payment Method & Date
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _paymentMethod,
                    isExpanded: true,
                    dropdownColor: theme.cardColor,
                    style: TextStyle(color: onSurface, fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Payment Method',
                      fillColor: theme.cardColor,
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
                    ),
                    items: _paymentMethods.map((p) {
                      return DropdownMenuItem(value: p, child: Text(p, overflow: TextOverflow.ellipsis));
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _paymentMethod = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _pickDate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
                        children: [
                          const Icon(Icons.calendar_month_rounded, size: 20, color: Color(0xFF059669)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Date',
                                  style: TextStyle(fontSize: 10, color: onSurface.withOpacity(0.55)),
                                ),
                                Text(
                                  DateFormat('dd MMM, yy').format(_date),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Notes
            TextFormField(
              controller: _noteController,
              maxLines: 2,
              style: TextStyle(color: onSurface),
              decoration: InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Add extra details...',
                prefixIcon: const Icon(Icons.notes_rounded),
                fillColor: theme.cardColor,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: borderSide),
              ),
            ),

            if (widget.transaction != null) ...[
              Builder(
                builder: (context) {
                  final candidateSource = SmsParser.extractStablePaymentSource(
                    body: widget.transaction?.rawSms,
                    merchant: _merchantController.text.trim().isNotEmpty
                        ? _merchantController.text.trim()
                        : widget.transaction?.merchant,
                  );
                  if (candidateSource == null) return const SizedBox.shrink();

                  return Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D9488).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF0D9488).withOpacity(0.25)),
                      ),
                      child: SwitchListTile.adaptive(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                        activeColor: const Color(0xFF059669),
                        value: _updateRule,
                        title: Text(
                          'Update remembered category rule',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: onSurface),
                        ),
                        subtitle: Text(
                          'Apply "$_category" to future payments from $candidateSource (existing unrelated transactions are unchanged)',
                          style: TextStyle(fontSize: 11.5, color: onSurface.withOpacity(0.65)),
                        ),
                        onChanged: (v) => setState(() => _updateRule = v),
                      ),
                    ),
                  );
                },
              ),
            ],

            const SizedBox(height: 28),

            // Save Button
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      widget.transaction == null ? 'Save Transaction' : 'Update Transaction',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _isIncome => _type == 'income';
}
