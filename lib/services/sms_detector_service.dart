import 'dart:io';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/merchant_rule.dart';
import '../models/transaction.dart';
import 'alert_and_notification_service.dart';
import 'category_classifier.dart';
import 'database_service.dart';
import 'sms_parser.dart';

class SmsProcessOutcome {
  final MoneyTransaction? savedTransaction;
  final bool needsConfirmation;
  final bool isDuplicate;

  const SmsProcessOutcome({
    this.savedTransaction,
    this.needsConfirmation = false,
    this.isDuplicate = false,
  });
}

class SmsScanResult {
  final int totalScanned;
  final int validDetected;
  final int newlyImported;
  final int duplicatesSkipped;
  final List<MoneyTransaction> pendingConfirmations;
  final String? errorMessage;

  const SmsScanResult({
    this.totalScanned = 0,
    this.validDetected = 0,
    this.newlyImported = 0,
    this.duplicatesSkipped = 0,
    this.pendingConfirmations = const [],
    this.errorMessage,
  });

  bool get isSuccess => errorMessage == null;
}

class SmsDetectorService {
  SmsDetectorService._();
  static final SmsDetectorService instance = SmsDetectorService._();

  final SmsQuery _smsQuery = SmsQuery();

  Future<bool> isAutoTrackingEnabled() async {
    final val = await DatabaseService.instance.getSetting('auto_tracking_enabled', 'true');
    return val == 'true';
  }

  Future<void> setAutoTrackingEnabled(bool enabled) async {
    await DatabaseService.instance.setSetting('auto_tracking_enabled', enabled.toString());
  }

  Future<PermissionStatus> getPermissionStatus() async {
    if (!Platform.isAndroid) return PermissionStatus.denied;
    return Permission.sms.status;
  }

  Future<PermissionStatus> requestPermission() async {
    if (!Platform.isAndroid) return PermissionStatus.denied;
    return Permission.sms.request();
  }

  /// Scans inbox SMS messages for bank debit/credit transactions,
  /// parses amounts and merchants, classifies categories, and saves non-duplicates.
  Future<SmsScanResult> scanAndImport({int limit = 50}) async {
    if (!Platform.isAndroid) {
      return const SmsScanResult(
        errorMessage: 'Automatic SMS detection is supported on Android devices only. Use manual entry on this platform.',
      );
    }

    final enabled = await isAutoTrackingEnabled();
    if (!enabled) {
      return const SmsScanResult(
        errorMessage: 'Automatic SMS tracking is currently disabled in Settings.',
      );
    }

    final status = await Permission.sms.status;
    if (!status.isGranted) {
      final req = await Permission.sms.request();
      if (!req.isGranted) {
        return const SmsScanResult(
          errorMessage: 'SMS permission is required to detect bank transactions. Please grant permission in App Settings.',
        );
      }
    }

    try {
      final messages = await _smsQuery.querySms(
        kinds: [SmsQueryKind.inbox],
        count: limit,
      );

      int validDetected = 0;
      int newlyImported = 0;
      int duplicatesSkipped = 0;
      final pendingConfirmations = <MoneyTransaction>[];

      // Preload user merchant rules once for performance
      final userRules = await DatabaseService.instance.getMerchantRules();

      for (final msg in messages) {
        final outcome = await processAndSaveSms(
          body: msg.body ?? '',
          sender: msg.address ?? '',
          date: msg.date,
          preloadedRules: userRules,
        );

        if (outcome.savedTransaction != null) {
          validDetected++;
          newlyImported++;
          if (outcome.needsConfirmation) {
            pendingConfirmations.add(outcome.savedTransaction!);
          }
        } else if (outcome.isDuplicate) {
          validDetected++;
          duplicatesSkipped++;
        }
      }

      return SmsScanResult(
        totalScanned: messages.length,
        validDetected: validDetected,
        newlyImported: newlyImported,
        duplicatesSkipped: duplicatesSkipped,
        pendingConfirmations: pendingConfirmations,
      );
    } catch (_) {
      return const SmsScanResult(
        errorMessage: 'Could not scan SMS inbox right now. Please check SMS permissions and try again.',
      );
    }
  }

  /// Safely simulates parsing a sample SMS message without inserting into database or requiring a SIM.
  /// Returns the simulated ParsedTransaction and classified Category preview.
  Future<Map<String, dynamic>> previewSmsParsing({
    required String body,
    String? sender,
    DateTime? date,
  }) async {
    final parsed = SmsParser.parse(
      body: body,
      sender: sender,
      messageDate: date,
    );

    if (parsed == null) {
      return {
        'success': false,
        'reason': 'Message filtered out (non-transaction, OTP, promo, failed/declined, or balance-only)',
      };
    }

    final classification = await CategoryClassifier.classifyWithConfidence(
      text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
      type: parsed.type,
      merchant: parsed.merchant,
      paymentSourceId: parsed.paymentSourceId,
    );

    return {
      'success': true,
      'amount': parsed.amount,
      'type': parsed.type,
      'merchant': parsed.merchant,
      'paymentSourceId': parsed.paymentSourceId,
      'category': classification.category,
      'bankName': parsed.bankName,
      'paymentMethod': parsed.paymentMethod,
      'referenceId': parsed.referenceId,
      'isRefund': parsed.isRefund,
      'isConfident': classification.isConfident,
      'needsReview': !classification.isConfident,
      'parsed': parsed,
    };
  }

  /// Parses, classifies, and safely saves a single SMS into SQLite (with duplicate protection).
  Future<SmsProcessOutcome> processAndSaveSms({
    required String body,
    String? sender,
    DateTime? date,
    List<MerchantRule>? preloadedRules,
  }) async {
    final parsed = SmsParser.parse(
      body: body,
      sender: sender,
      messageDate: date,
    );

    if (parsed == null) {
      return const SmsProcessOutcome();
    }

    final classification = await CategoryClassifier.classifyWithConfidence(
      text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
      type: parsed.type,
      merchant: parsed.merchant,
      paymentSourceId: parsed.paymentSourceId,
      preloadedRules: preloadedRules,
    );

    final needsConfirmation = !classification.isConfident && parsed.type == 'expense';

    final noteText = parsed.isRefund
        ? 'Refund auto-detected via ${parsed.bankName ?? 'Bank SMS'}'
        : (classification.isConfident
            ? 'Auto-detected via ${parsed.bankName ?? 'Bank SMS'}'
            : 'Auto-detected via ${parsed.bankName ?? 'Bank SMS'} • Needs Review');

    final defaultTitle = parsed.type == 'income'
        ? (parsed.isRefund ? 'Refund Received' : 'Bank Credit')
        : 'Card / UPI Payment';

    final storedMerchant = parsed.merchant ?? parsed.paymentSourceId;

    final transaction = MoneyTransaction(
      title: parsed.merchant ?? defaultTitle,
      category: classification.category,
      amount: parsed.amount,
      type: parsed.type,
      date: parsed.date,
      paymentMethod: parsed.paymentMethod,
      note: noteText,
      source: 'sms',
      merchant: storedMerchant,
      bankName: parsed.bankName,
      referenceId: parsed.referenceId,
      rawSms: parsed.rawBody,
    );

    final id = await DatabaseService.instance.insertDetectedTransaction(transaction);
    if (id == null) {
      return const SmsProcessOutcome(isDuplicate: true);
    }

    final savedTxn = transaction.copyWith(id: id);

    if (parsed.type == 'expense') {
      await AlertAndNotificationService.instance.notifyExpenseSaved(savedTxn);
      await AlertAndNotificationService.instance.evaluateUnusualSpending(savedTxn);
      await AlertAndNotificationService.instance.evaluateSpendingWarnings(
        category: savedTxn.category,
        transactionDate: savedTxn.date,
      );
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
    } else if (parsed.type == 'income') {
      await AlertAndNotificationService.instance.notifyIncomeReceived(savedTxn);
      await AlertAndNotificationService.instance.evaluateLowBalanceAlert();
    }

    return SmsProcessOutcome(
      savedTransaction: savedTxn,
      needsConfirmation: needsConfirmation,
    );
  }

  /// Confirms the user's selected category for a pending transaction and optionally remembers
  /// the rule if a safe, stable payment-source identifier exists.
  Future<bool> confirmTransactionCategory({
    required MoneyTransaction transaction,
    required String selectedCategory,
    String? customSourceName,
    bool rememberRule = true,
  }) async {
    final cleanedCustomName = customSourceName?.trim() ?? '';
    final stableSourceId = SmsParser.extractStablePaymentSource(
      body: transaction.rawSms,
      merchant: transaction.merchant,
    );

    final updatedTitle = cleanedCustomName.isNotEmpty
        ? cleanedCustomName
        : transaction.title;
    final updatedMerchant = cleanedCustomName.isNotEmpty
        ? cleanedCustomName
        : transaction.merchant;
    final cleanedNote = transaction.note.replaceAll(' • Needs Review', '').trim();

    final updatedTxn = transaction.copyWith(
      title: updatedTitle,
      merchant: updatedMerchant,
      category: selectedCategory,
      note: cleanedNote,
    );

    await DatabaseService.instance.updateTransaction(updatedTxn);

    if (rememberRule && stableSourceId != null) {
      return CategoryClassifier.learnCorrection(
        merchantOrTitle: stableSourceId,
        category: selectedCategory,
      );
    }
    return false;
  }
}
