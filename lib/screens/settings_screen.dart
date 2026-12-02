import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/alert_and_notification_service.dart';
import '../services/backup_service.dart';
import '../services/database_service.dart';
import '../services/privacy_service.dart';
import '../services/sms_detector_service.dart';
import '../services/theme_service.dart';
import '../theme/app_theme.dart';
import '../widgets/theme_picker_sheet.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback onDataChanged;

  const SettingsScreen({
    super.key,
    required this.onDataChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _autoTrackingEnabled = true;
  PermissionStatus _smsStatus = PermissionStatus.denied;
  bool _notifPermissionGranted = false;
  bool _expenseNotif = true;
  bool _incomeNotif = true;
  bool _budgetWarnNotif = true;
  bool _lowBalanceNotif = true;
  bool _dailySummaryNotif = true;
  bool _unusualSpendNotif = true;
  bool _billNotif = true;
  bool _goalNotif = true;
  double _lowBalanceThreshold = 1000.0;
  String _currency = '₹';
  AppThemeMode _currentThemeMode = AppThemeMode.system;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final notif = AlertAndNotificationService.instance;
      final enabled = await SmsDetectorService.instance.isAutoTrackingEnabled();
      final status = await SmsDetectorService.instance.getPermissionStatus();
      final notifGranted = await notif.hasNotificationPermission();
      final expN = await notif.areExpenseNotificationsEnabled();
      final incN = await notif.areIncomeNotificationsEnabled();
      final budN = await notif.areBudgetWarningsEnabled();
      final lowN = await notif.areLowBalanceAlertsEnabled();
      final dayN = await notif.areDailySummaryEnabled();
      final unuN = await notif.areUnusualSpendingEnabled();
      final billN = await notif.areBillRemindersEnabled();
      final goalN = await notif.areGoalNotificationsEnabled();
      final threshold = await notif.getLowBalanceThreshold();
      final curr = await DatabaseService.instance.getSetting('currency_symbol', '₹');
      final theme = ThemeService.instance.currentThemeMode;

      if (mounted) {
        setState(() {
          _autoTrackingEnabled = enabled;
          _smsStatus = status;
          _notifPermissionGranted = notifGranted;
          _expenseNotif = expN;
          _incomeNotif = incN;
          _budgetWarnNotif = budN;
          _lowBalanceNotif = lowN;
          _dailySummaryNotif = dayN;
          _unusualSpendNotif = unuN;
          _billNotif = billN;
          _goalNotif = goalN;
          _lowBalanceThreshold = threshold;
          _currency = curr;
          _currentThemeMode = theme;
        });
      }
    } catch (_) {
      // Preserve safe defaults rather than getting stuck loading
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _setNotifPref(String key, bool val, VoidCallback updateState) async {
    await AlertAndNotificationService.instance.setPreference(key, val);
    if (!mounted) return;
    setState(updateState);
  }

  Future<void> _editLowBalanceThreshold() async {
    final controller = TextEditingController(text: _lowBalanceThreshold.toStringAsFixed(0));
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Minimum Balance Threshold'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Alert when available balance drops below ($_currency)',
            prefixText: '$_currency ',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(controller.text.trim().replaceAll(',', ''));
              if (val != null && val.isFinite && val >= 0) {
                Navigator.pop(ctx, val);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result != null && mounted) {
      await AlertAndNotificationService.instance.setLowBalanceThreshold(result);
      setState(() => _lowBalanceThreshold = result);
    }
  }

  Future<void> _toggleAutoTracking(bool val) async {
    try {
      await SmsDetectorService.instance.setAutoTrackingEnabled(val);
      if (!mounted) return;
      setState(() => _autoTrackingEnabled = val);

      if (val && !_smsStatus.isGranted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Auto SMS enabled. Tap "Grant" below to allow local bank SMS detection.'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update auto tracking preference.')),
      );
    }
  }

  Future<void> _requestSmsPermission() async {
    // Explain transparently why SMS access is needed before triggering the system dialog
    if (!_smsStatus.isGranted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Allow SMS Transaction Detection?'),
          content: const Text(
            'Expense Tracker reads only incoming bank transaction SMS alerts locally on your device to pre-fill amounts and merchants.\n\nOTPs, promotional texts, and personal chats are ignored, and no SMS data ever leaves your phone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not Now'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    final status = await SmsDetectorService.instance.requestPermission();
    if (!mounted) return;
    setState(() => _smsStatus = status);

    if (!status.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('SMS permission denied. You can enable it in Android system settings.'),
          action: SnackBarAction(
            label: 'Open Settings',
            onPressed: () => openAppSettings(),
          ),
        ),
      );
    }
  }

  String _getThemeName(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.system:
        return 'System Default';
      case AppThemeMode.light:
        return 'Light Theme';
      case AppThemeMode.dark:
        return 'Dark Slate (Tappy)';
      case AppThemeMode.amoled:
        return 'True AMOLED (Pitch Black)';
    }
  }

  void _showThemePickerModal() {
    showAppThemePicker(context, onThemeChanged: () {
      if (mounted) {
        setState(() => _currentThemeMode = ThemeService.instance.currentThemeMode);
      }
    });
  }

  void _showPrivacyInfo() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Icon(Icons.shield_rounded, color: Color(0xFF059669), size: 28),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Privacy & Security',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: textColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _privacyPoint(
                '🔒 100% On-Device Processing',
                'Bank SMS messages and transactions are analyzed purely locally on your device. Zero bytes of your financial data ever leave your phone.',
                textColor,
              ),
              const SizedBox(height: 12),
              _privacyPoint(
                '🚫 No External Servers or Clouds',
                'We have no tracking, no analytics SDKs, and no external backends. Your SQLite database is stored locally in your app storage.',
                textColor,
              ),
              const SizedBox(height: 12),
              _privacyPoint(
                '🛡️ Selective Filtering',
                'The SMS parser strictly filters out OTPs, passwords, personal chats, and promotions. Only debit/credit alerts with amounts are processed.',
                textColor,
              ),
              const SizedBox(height: 12),
              _privacyPoint(
                '🔐 No Payment App Scraping',
                'We never access the private internal database of Google Pay, PhonePe, Paytm, or any banking apps. Detection is consent-driven via system messages only.',
                textColor,
              ),
              const SizedBox(height: 12),
              _privacyPoint(
                '✨ Reliable Manual Fallback',
                'If permissions are declined or messages cannot be detected, the app remains a fast, reliable manual expense tracker.',
                textColor,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Understood'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _privacyPoint(String title, String desc, Color titleColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: titleColor)),
        const SizedBox(height: 3),
        Text(desc, style: TextStyle(fontSize: 13, color: Colors.grey.shade500, height: 1.4)),
      ],
    );
  }

  void _showSmsSimulatorDialog() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => _SmsSimulatorSheet(textColor: textColor),
    );
  }

  Future<void> _exportCsv() async {
    try {
      final success = await BackupService.instance.exportToCsv();
      if (!mounted) return;
      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No transactions to export yet.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not export CSV right now. Please try again.')),
      );
    }
  }

  Future<void> _exportJsonBackup() async {
    try {
      final file = await BackupService.instance.exportJsonBackup();
      if (file != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup file created and ready to save or share.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create backup file. Please try again.')),
      );
    }
  }

  Future<void> _restoreBackup() async {
    // Step 1: Pick and validate the backup file BEFORE modifying any data
    final picked = await BackupService.instance.pickAndValidateBackup();
    if (!mounted || picked == null) return;

    final validation = picked.validation;
    if (!validation.isValid) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.error_outline_rounded, color: Colors.red, size: 48),
          title: const Text('Invalid Backup File'),
          content: Text(validation.errorMessage ?? 'The selected file is not a valid Expense Tracker backup.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }

    // Step 2: Show preview of what will be restored and ask explicit confirmation before replacing
    final exportDateStr = validation.exportDate != null
        ? DateFormat('dd MMM yyyy, h:mm a').format(validation.exportDate!)
        : 'Unknown date';
    final txCount = validation.counts['transactions'] ?? 0;
    final budCount = validation.counts['category_budgets'] ?? 0;
    final billCount = validation.counts['bills'] ?? 0;
    final goalCount = validation.counts['financial_goals'] ?? 0;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Data Restore'),
        content: Text(
          'Backup from $exportDateStr contains:\n'
          '• $txCount transactions\n'
          '• $budCount category budgets\n'
          '• $billCount bill reminders\n'
          '• $goalCount financial goals\n\n'
          'Restoring will replace your current local data. A safety backup of your current database will be saved first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore Now'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final result = await BackupService.instance.restoreFromContent(
      picked.rawJson,
      replaceExisting: true,
    );
    if (!mounted) return;

    if (result.success) {
      widget.onDataChanged();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 48),
          title: const Text('Restore Successful'),
          content: Text(
            '${result.message}\n\nA safety backup of your previous database was saved locally.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } else {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.error_outline_rounded, color: Colors.red, size: 48),
          title: const Text('Restore Failed'),
          content: Text(result.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _clearAllData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Local Data?'),
        content: const Text(
          'This will permanently delete all transactions, category budgets, and learned rules from this device. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      try {
        await DatabaseService.instance.clearAllData();
        if (!mounted) return;
        widget.onDataChanged();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All local data cleared.')),
        );
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not clear data. Please try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Settings',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: onSurface,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 110),
        children: [
          // Section: Automatic Tracking
          _sectionHeader('AUTOMATIC TRACKING'),
          Container(
            decoration: _cardBoxDecoration(),
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  value: _autoTrackingEnabled,
                  activeColor: const Color(0xFF059669),
                  title: const Text(
                    'Auto SMS Detection',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    'Automatically detect bank debit/credit messages offline on Android',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                  onChanged: _toggleAutoTracking,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    _smsStatus.isGranted ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    color: _smsStatus.isGranted ? const Color(0xFF10B981) : Colors.amber.shade700,
                  ),
                  title: const Text('SMS Permission', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(
                    _smsStatus.isGranted
                        ? 'Permission granted for local bank alert parsing'
                        : 'Needed only to read bank debit/credit SMS locally',
                    style: TextStyle(
                      fontSize: 12,
                      color: _smsStatus.isGranted ? const Color(0xFF10B981) : Colors.amber.shade700,
                    ),
                  ),
                  trailing: _smsStatus.isGranted
                      ? null
                      : OutlinedButton(
                          onPressed: _requestSmsPermission,
                          child: const Text('Grant'),
                        ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.science_rounded, color: Color(0xFF0D9488)),
                  title: const Text('Test SMS Parser', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Simulate bank SMS parsing safely without a SIM card', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showSmsSimulatorDialog,
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Section: Preferences
          _sectionHeader('PREFERENCES'),
          Container(
            decoration: _cardBoxDecoration(),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_rounded, color: Color(0xFF059669)),
                  title: const Text('Appearance & Theme', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: Text(_getThemeName(_currentThemeMode), style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showThemePickerModal,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.currency_rupee_rounded, color: Color(0xFF059669)),
                  title: const Text('Default Currency', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: Text('Current: $_currency (INR)', style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Section: Smart Notifications
          _sectionHeader('NOTIFICATIONS'),
          Container(
            decoration: _cardBoxDecoration(),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    _notifPermissionGranted ? Icons.notifications_active_rounded : Icons.notifications_off_rounded,
                    color: _notifPermissionGranted ? const Color(0xFF10B981) : Colors.amber.shade700,
                  ),
                  title: const Text('Notification Permission', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(
                    _notifPermissionGranted
                        ? 'Permission granted for phone notifications'
                        : 'Permission denied — open Android settings to enable',
                    style: TextStyle(
                      fontSize: 12,
                      color: _notifPermissionGranted ? const Color(0xFF10B981) : Colors.amber.shade700,
                    ),
                  ),
                  trailing: _notifPermissionGranted
                      ? null
                      : OutlinedButton(
                          onPressed: () => openAppSettings(),
                          child: const Text('Settings'),
                        ),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _expenseNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Expense Notifications', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Notify when manual or SMS expenses are saved', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('expense_notifications_enabled', v, () => _expenseNotif = v),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _incomeNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Income Notifications', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Notify when income or salary is recorded', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('income_notifications_enabled', v, () => _incomeNotif = v),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _budgetWarnNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Budget Warnings', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Alert at 50%, 80%, 100%, and exceeded limits', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('spending_alerts_enabled', v, () => _budgetWarnNotif = v),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _lowBalanceNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Low Balance Alerts', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Alert when available balance falls below threshold', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('low_balance_alerts_enabled', v, () => _lowBalanceNotif = v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_rounded, color: Color(0xFFEA580C)),
                  title: const Text('Minimum Balance Threshold', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(
                    'Current: $_currency${_lowBalanceThreshold.toStringAsFixed(0)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                  trailing: const Icon(Icons.edit_rounded, size: 18),
                  onTap: _editLowBalanceThreshold,
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _dailySummaryNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Daily Spending Summary', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text("Summary of today's expenses by category", style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('daily_summary_enabled', v, () => _dailySummaryNotif = v),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _unusualSpendNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Unusual Spending Alerts', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Detect expenses much higher than your usual average', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('unusual_spending_enabled', v, () => _unusualSpendNotif = v),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _billNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Bill Reminders', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Reminders before bill due dates', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('bill_reminders_enabled', v, () => _billNotif = v),
                ),
                const Divider(height: 1),
                SwitchListTile.adaptive(
                  value: _goalNotif,
                  activeColor: const Color(0xFF059669),
                  title: const Text('Savings Goal Notifications', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Notify at 25%, 50%, 75%, and 100% milestones', style: TextStyle(fontSize: 12)),
                  onChanged: (v) => _setNotifPref('goal_notifications_enabled', v, () => _goalNotif = v),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Section: Privacy & Security
          _sectionHeader('PRIVACY'),
          Container(
            decoration: _cardBoxDecoration(),
            child: Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: PrivacyService.instance.hideBalancesNotifier,
                  builder: (context, hidden, _) {
                    return SwitchListTile.adaptive(
                      value: hidden,
                      activeColor: const Color(0xFF059669),
                      secondary: Icon(
                        hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                        color: const Color(0xFF059669),
                      ),
                      title: const Text(
                        'Hide Balances & Amounts',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                      subtitle: Text(
                        'Mask monetary amounts across Dashboard, Budgets, Reports & History',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                      ),
                      onChanged: (v) => PrivacyService.instance.setHideBalances(v),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_rounded, color: Color(0xFF059669)),
                  title: const Text('Local Privacy Policy', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: const Text('Learn how your SMS & finances stay on your device', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _showPrivacyInfo,
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Section: Backup & Restore
          _sectionHeader('DATA BACKUP & RESTORE'),
          Container(
            decoration: _cardBoxDecoration(),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cloud_upload_rounded, color: Color(0xFF0D9488)),
                  title: const Text('Create JSON Backup', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: const Text('Export all transactions, budgets & bills to a file', style: TextStyle(fontSize: 12)),
                  trailing: Icon(Icons.share_rounded, size: 20, color: theme.colorScheme.onSurface.withOpacity(0.65)),
                  onTap: _exportJsonBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_backup_restore_rounded, color: Color(0xFF2563EB)),
                  title: const Text('Restore from Backup', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: const Text('Preview & restore from a saved .json backup file', style: TextStyle(fontSize: 12)),
                  trailing: Icon(Icons.file_open_rounded, size: 20, color: theme.colorScheme.onSurface.withOpacity(0.65)),
                  onTap: _restoreBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.table_chart_rounded, color: Color(0xFF0284C7)),
                  title: const Text('Export to CSV', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  subtitle: const Text('Share or save spreadsheet file', style: TextStyle(fontSize: 12)),
                  trailing: Icon(Icons.share_rounded, size: 20, color: theme.colorScheme.onSurface.withOpacity(0.65)),
                  onTap: _exportCsv,
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Section: Danger Zone
          _sectionHeader('DANGER ZONE'),
          Container(
            decoration: _cardBoxDecoration(),
            child: ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: Colors.red),
              title: const Text(
                'Clear All Data',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.red),
              ),
              subtitle: const Text(
                'Permanently reset transactions and budgets',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              onTap: _clearAllData,
            ),
          ),

          const SizedBox(height: 28),

          // App Info
          Center(
            child: Column(
              children: [
                Text(
                  'Expense Tracker • v2.0 (Tappy Edition)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade500),
                ),
                const SizedBox(height: 4),
                Text(
                  '100% Offline & Private Local Storage',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }

  BoxDecoration _cardBoxDecoration() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return BoxDecoration(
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
    );
  }
}

class _SmsSimulatorSheet extends StatefulWidget {
  final Color textColor;

  const _SmsSimulatorSheet({required this.textColor});

  @override
  State<_SmsSimulatorSheet> createState() => _SmsSimulatorSheetState();
}

class _SmsSimulatorSheetState extends State<_SmsSimulatorSheet> {
  final TextEditingController _controller = TextEditingController();
  Map<String, dynamic>? _result;
  bool _isAnalyzing = false;

  final List<Map<String, String>> _samples = const [
    {
      'label': 'Kirana Store (Groceries)',
      'text': 'Paid Rs. 180.00 to Sharma Kirana Stores via UPI Ref 412384759683 on 24-11-2024. Bal: Rs 15420.',
      'sender': 'VM-PAYTM',
    },
    {
      'label': 'Retail Shop (Shopping)',
      'text': 'Sent Rs.1,299.00 from Kotak Bank AC 7890 to Trends Garments Bazaar on 24-Nov-24 Ref 409823145678.',
      'sender': 'KOTAKB',
    },
    {
      'label': 'HDFC Debit (Swiggy)',
      'text': 'Dear UPI user A/C X1234 debited by 450.00 on 24-Nov-24 to SWIGGY (UPI Ref no 432987654321).',
      'sender': 'VM-HDFCBK',
    },
    {
      'label': 'Salary (Credit)',
      'text': 'Your A/C X5678 is credited by Rs 65,000.00 on 24-Nov-2024 by NEFT salary. Clear Bal Rs 82,340.',
      'sender': 'HDFCBK',
    },
    {
      'label': 'Refund (Credit)',
      'text': 'Refund of Rs. 499.00 received from Amazon India on A/C XX4321. Ref 554321890123.',
      'sender': 'ICICIB',
    },
    {
      'label': 'Petrol Pump (Fuel)',
      'text': 'Debited Rs 500.00 from A/C *1122 on 24-Nov-24 to Indian Oil Petrol Pump. Avl Bal Rs 3,400.',
      'sender': 'PNBSMS',
    },
    {
      'label': 'Failed Txn (Filtered)',
      'text': 'Transaction of Rs 500 failed due to technical error. Your account has not been debited.',
      'sender': 'HDFCBK',
    },
    {
      'label': 'OTP (Filtered)',
      'text': 'Your OTP for login is 492018. Valid for 10 mins. Do not share with anyone.',
      'sender': 'SBIBNK',
    },
  ];

  String? _selectedSender;

  @override
  void initState() {
    super.initState();
    _controller.text = _samples.first['text']!;
    _selectedSender = _samples.first['sender'];
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _simulate() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() => _isAnalyzing = true);

    try {
      final res = await SmsDetectorService.instance.previewSmsParsing(
        body: text,
        sender: _selectedSender,
      );

      if (mounted) {
        setState(() {
          _result = res;
          _isAnalyzing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.science_rounded, color: Color(0xFF0D9488), size: 26),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'SMS Parser Simulator',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: widget.textColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Test debit/credit detection and smart categorization on a physical SIM-less phone without touching the database.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
            const SizedBox(height: 14),

            Text(
              'QUICK TEST SAMPLES',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _samples.map((s) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(s['label']!, style: const TextStyle(fontSize: 12)),
                      onPressed: () {
                        setState(() {
                          _controller.text = s['text']!;
                          _selectedSender = s['sender'];
                          _result = null;
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _controller,
              maxLines: 3,
              style: TextStyle(fontSize: 13, color: widget.textColor),
              decoration: InputDecoration(
                hintText: 'Enter or paste bank SMS here...',
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: _isAnalyzing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.play_arrow_rounded),
                label: Text(_isAnalyzing ? 'Simulating...' : 'Test SMS Parsing'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _isAnalyzing ? null : _simulate,
              ),
            ),

            if (_result != null) ...[
              const SizedBox(height: 16),
              _buildResultCard(isDark),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(bool isDark) {
    final res = _result!;
    final isSuccess = res['success'] == true;

    if (!isSuccess) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.amber.withOpacity(isDark ? 0.15 : 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.amber.shade700.withOpacity(0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.filter_alt_off_rounded, color: Colors.amber.shade700, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ignored / Filtered Out',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: isDark ? const Color(0xFFFBBF24) : Colors.amber.shade900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    res['reason']?.toString() ?? 'Non-financial or filtered message.',
                    style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '✓ Database safely untouched.',
                    style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final isIncome = res['type'] == 'income';
    final isRefund = res['isRefund'] == true;
    final isConfident = res['isConfident'] == true;
    final category = res['category'] as String? ?? 'Other Expenses';
    final amount = (res['amount'] as num?)?.toDouble() ?? 0.0;
    final merchant = res['merchant'] as String? ?? 'Generic / Unspecified';
    final refId = res['referenceId'] as String? ?? 'Generated Fingerprint';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: (isIncome ? Colors.green : Colors.teal).withOpacity(isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: (isIncome ? Colors.green : const Color(0xFF0D9488)).withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isRefund
                      ? Colors.purple.withOpacity(0.2)
                      : (isIncome ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isRefund ? 'REFUND / CREDIT' : (isIncome ? 'INCOMING / CREDIT' : 'OUTGOING / DEBIT'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isRefund ? Colors.purple : (isIncome ? Colors.green : Colors.red),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isConfident ? Colors.green.withOpacity(0.15) : Colors.amber.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isConfident ? 'High Confidence' : 'Needs Review',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isConfident ? Colors.green : Colors.amber.shade800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: isIncome ? const Color(0xFF10B981) : widget.textColor,
            ),
          ),
          const SizedBox(height: 8),
          _detailRow('Merchant / Party', merchant),
          _detailRow('Smart Category', category),
          _detailRow('Bank / Method', '${res['bankName'] ?? 'Unknown'} • ${res['paymentMethod'] ?? 'SMS'}'),
          _detailRow('Ref ID / Hash', refId),
          const Divider(height: 16),
          const Row(
            children: [
              Icon(Icons.shield_outlined, size: 14, color: Colors.green),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Preview Mode: Zero database writes performed.',
                  style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: widget.textColor),
            ),
          ),
        ],
      ),
    );
  }
}
