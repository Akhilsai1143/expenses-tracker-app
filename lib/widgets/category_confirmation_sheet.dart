import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/transaction.dart';
import '../services/privacy_service.dart';
import '../services/sms_detector_service.dart';
import '../services/sms_parser.dart';
import '../utils/currency_helper.dart';
import 'category_grid_selector.dart';

/// Opens the "What was this payment for?" confirmation bottom sheet.
/// Returns `true` if the user saved a category, `false`/`null` if skipped.
Future<bool?> showCategoryConfirmationSheet(
  BuildContext context, {
  required MoneyTransaction transaction,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => CategoryConfirmationSheet(transaction: transaction),
  );
}

class CategoryConfirmationSheet extends StatefulWidget {
  final MoneyTransaction transaction;

  const CategoryConfirmationSheet({
    super.key,
    required this.transaction,
  });

  @override
  State<CategoryConfirmationSheet> createState() => _CategoryConfirmationSheetState();
}

class _CategoryConfirmationSheetState extends State<CategoryConfirmationSheet> {
  late String _selectedCategory;
  late final TextEditingController _nameController;
  late final String? _stableSourceId;
  bool _rememberRule = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.transaction;
    _selectedCategory = t.category;
    _stableSourceId = SmsParser.extractStablePaymentSource(
      body: t.rawSms,
      merchant: t.merchant,
    );

    // Pre-fill friendly name only if merchant is a readable name (not raw VPA)
    final initialMerchant = t.merchant?.trim() ?? '';
    final isVpa = initialMerchant.contains('@');
    _nameController = TextEditingController(
      text: (initialMerchant.isNotEmpty && !isVpa && SmsParser.isSafePaymentSourceIdentifier(initialMerchant))
          ? initialMerchant
          : '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _displayPaymentSource() {
    final t = widget.transaction;
    if (_stableSourceId != null && _stableSourceId.isNotEmpty) {
      if (_stableSourceId.startsWith('acct:')) {
        return 'Account ending ${_stableSourceId.substring(5)}';
      }
      return _stableSourceId;
    }
    if (t.merchant != null && t.merchant!.trim().isNotEmpty) {
      return t.merchant!.trim();
    }
    return t.paymentMethod == 'UPI' ? 'Unknown UPI merchant' : 'Unknown payment source';
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      await SmsDetectorService.instance.confirmTransactionCategory(
        transaction: widget.transaction,
        selectedCategory: _selectedCategory,
        customSourceName: _nameController.text.trim(),
        rememberRule: _rememberRule && _stableSourceId != null,
      );
      if (mounted) navigator.pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save category. Please try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final hideBalances = PrivacyService.instance.isHidden;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: isDark
            ? Border(top: BorderSide(color: theme.colorScheme.outlineVariant.withOpacity(0.5)))
            : null,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 22,
            right: 22,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.help_outline_rounded,
                      color: Color(0xFFD97706),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'What was this payment for?',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        Text(
                          'Select a category to organize this SMS expense',
                          style: TextStyle(
                            fontSize: 12,
                            color: onSurface.withOpacity(0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Payment details summary card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? theme.colorScheme.outlineVariant.withOpacity(0.5)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          CurrencyHelper.formatMasked(t.amount, hide: hideBalances),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: t.isIncome ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                          ),
                        ),
                        if (t.paymentMethod.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D9488).withOpacity(0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              t.paymentMethod,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0D9488),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Payment source',
                          style: TextStyle(fontSize: 12, color: onSurface.withOpacity(0.6)),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _displayPaymentSource(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Date',
                          style: TextStyle(fontSize: 12, color: onSurface.withOpacity(0.6)),
                        ),
                        Text(
                          DateFormat('d MMM yyyy, h:mm a').format(t.date),
                          style: TextStyle(
                            fontSize: 12,
                            color: onSurface.withOpacity(0.75),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Optional recognizable name field
              TextField(
                controller: _nameController,
                style: TextStyle(color: onSurface, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Name this payment source (optional)',
                  hintText: 'e.g. Raju Tea Stall, Local Kirana',
                  prefixIcon: const Icon(Icons.storefront_rounded, size: 20),
                  fillColor: isDark ? Colors.white.withOpacity(0.04) : Colors.grey.shade50,
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Select Category',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: onSurface,
                    ),
                  ),
                  Text(
                    _selectedCategory,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF059669),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              CategoryGridSelector(
                selectedCategory: _selectedCategory,
                isIncome: t.isIncome,
                onSelected: (cat) => setState(() => _selectedCategory = cat),
              ),

              const SizedBox(height: 14),

              if (_stableSourceId != null)
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF0D9488).withOpacity(0.25)),
                  ),
                  child: SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    activeColor: const Color(0xFF059669),
                    value: _rememberRule,
                    title: Text(
                      'Remember for future payments',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: onSurface),
                    ),
                    subtitle: Text(
                      'Automatically apply "$_selectedCategory" for $_stableSourceId',
                      style: TextStyle(fontSize: 11.5, color: onSurface.withOpacity(0.65)),
                    ),
                    onChanged: (v) => setState(() => _rememberRule = v),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withOpacity(0.04) : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: onSurface.withOpacity(0.6)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'No unique merchant ID found in this SMS. Your selection applies to this transaction only.',
                          style: TextStyle(fontSize: 11.5, color: onSurface.withOpacity(0.7)),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _saving ? null : () => Navigator.pop(context, false),
                      child: const Text('Skip'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Save Category', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
