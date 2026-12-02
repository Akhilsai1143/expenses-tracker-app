import 'package:intl/intl.dart';

class ParsedTransaction {
  final double amount;
  final String type; // 'income' or 'expense'
  final DateTime date;
  final String? merchant;
  final String? paymentSourceId;
  final String? bankName;
  final String? referenceId;
  final String paymentMethod;
  final String rawBody;
  final bool isRefund;

  const ParsedTransaction({
    required this.amount,
    required this.type,
    required this.date,
    this.merchant,
    this.paymentSourceId,
    this.bankName,
    this.referenceId,
    required this.paymentMethod,
    required this.rawBody,
    this.isRefund = false,
  });
}

class SmsParser {
  // Common Indian Bank Sender Codes
  static const Map<String, String> bankSenderMap = {
    'HDFC': 'HDFC Bank',
    'SBI': 'State Bank of India',
    'ICICI': 'ICICI Bank',
    'AXIS': 'Axis Bank',
    'KOTAK': 'Kotak Mahindra Bank',
    'PNB': 'Punjab National Bank',
    'BOB': 'Bank of Baroda',
    'CANARA': 'Canara Bank',
    'UNION': 'Union Bank',
    'IDFC': 'IDFC First Bank',
    'INDUS': 'IndusInd Bank',
    'YES': 'Yes Bank',
    'PAYTM': 'Paytm Payments Bank',
    'AIRTEL': 'Airtel Payments Bank',
    'AMEX': 'American Express',
    'CITI': 'Citi Bank',
    'APGB': 'Andhrapradhesh Grammena Bank',
    'BARODA': 'Bank of Baroda',
    'CENTRAL': 'Central Bank of India',
    'IOB': 'Indian Overseas Bank',
  };

  // Blacklist to avoid treating bank names or UPI apps as merchants
  static const Set<String> _blacklistedMerchantNames = {
    'hdfc', 'hdfc bank', 'sbi', 'state bank of india', 'state bank', 'icici', 'icici bank',
    'axis', 'axis bank', 'kotak', 'kotak mahindra bank', 'pnb', 'bob', 'bank of baroda',
    'canara bank', 'union bank', 'idfc', 'idfc first bank', 'indusind', 'yes bank',
    'paytm payments bank', 'airtel payments bank', 'amex', 'citi bank', 'bank', 'bank a/c',
    'google pay', 'gpay', 'phonepe', 'paytm', 'bhim', 'amazon pay', 'cred', 'upi', 'vpa',
    'self', 'customer', 'card', 'account', 'debit card', 'credit card', 'atm', 'user',
    'neft', 'imps', 'rtgs', 'nach', 'ecs',
    'your a/c', 'your account', 'your card', 'a/c', 'ac', 'account no', 'unknown',
    'your bank', 'merchant', 'beneficiary', 'sender', 'receiver',
  };

  /// Main method: Returns ParsedTransaction if the SMS is a valid financial debit/credit, null otherwise.
  static ParsedTransaction? parse({
    required String body,
    String? sender,
    DateTime? messageDate,
  }) {
    if (body.trim().isEmpty) return null;

    final lower = body.toLowerCase();

    // 1. Filter out OTPs, verification codes, marketing promos, failed/declined/reversed transactions
    if (_isIgnoredMessage(lower)) {
      return null;
    }

    // 2. Identify transaction direction (debit: expense vs credit: income)
    final type = _extractType(lower);
    if (type == null) return null;

    // 3. Extract amount
    final amount = _extractAmount(body);
    if (amount == null || amount <= 0) return null;

    // 4. Check if transaction is a refund
    final isRefund = _isRefundMessage(lower);

    // 5. Extract merchant / payee / payer description and stable payment-source identifier
    final merchant = _extractMerchant(body, type);
    final paymentSourceId = extractStablePaymentSource(body: body, merchant: merchant);

    // 6. Extract bank name
    final bankName = _extractBank(sender, body);

    // 7. Extract Reference ID or generate deterministic fallback fingerprint
    final txnDate = _extractDate(body) ?? messageDate ?? DateTime.now();
    final ref = _extractReference(body) ??
        'FP-${DateFormat('yyyyMMdd').format(txnDate)}-${amount.toStringAsFixed(0)}-${_generateShortHash(body)}';

    // 8. Payment method detection (UPI, Card, NetBanking, ATM)
    final paymentMethod = _detectPaymentMethod(lower);

    return ParsedTransaction(
      amount: amount,
      type: type,
      date: txnDate,
      merchant: merchant,
      paymentSourceId: paymentSourceId,
      bankName: bankName,
      referenceId: ref,
      paymentMethod: paymentMethod,
      rawBody: body,
      isRefund: isRefund,
    );
  }

  /// Determines whether the message should be ignored (OTPs, marketing, failed/declined, or balance-only).
  static bool _isIgnoredMessage(String lower) {
    // A. Ignore OTP & security authentication messages
    if (lower.contains('otp') ||
        lower.contains('one time password') ||
        lower.contains('verification code') ||
        lower.contains('secret code') ||
        lower.contains('do not share') ||
        lower.contains('security code') ||
        lower.contains('is your login code') ||
        lower.contains('is your password') ||
        lower.contains('use code') ||
        lower.contains('authentication code')) {
      return true;
    }

    // B. Ignore marketing, pre-approved loans, credit card offers
    if (lower.contains('apply now') ||
        lower.contains('pre-approved') ||
        lower.contains('pre approved') ||
        lower.contains('instant loan') ||
        lower.contains('personal loan') ||
        lower.contains('cashback of up to') ||
        lower.contains('click here') ||
        lower.contains('win exciting') ||
        lower.contains('congratulations! you are eligible') ||
        lower.contains('get a loan') ||
        lower.contains('hurry, offer valid') ||
        lower.contains('upgrade your card') ||
        lower.contains('claim your prize') ||
        lower.contains('claim cash reward') ||
        lower.contains('invest now')) {
      return true;
    }

    // C. Ignore failed, declined, unsuccessful, reversed, pending transactions
    if (lower.contains('failed') ||
        lower.contains('declined') ||
        lower.contains('unsuccessful') ||
        lower.contains('not processed') ||
        lower.contains('could not be processed') ||
        lower.contains('cannot be processed') ||
        lower.contains('could not be completed') ||
        lower.contains('has not been debited') ||
        lower.contains('not been debited') ||
        lower.contains('not debited') ||
        lower.contains('insufficient balance') ||
        lower.contains('insufficient funds') ||
        lower.contains('payment pending') ||
        lower.contains('request pending') ||
        lower.contains('transaction reversed') ||
        lower.contains('txn reversed') ||
        lower.contains('transaction cancelled') ||
        lower.contains('txn cancelled') ||
        lower.contains('mandate failed')) {
      return true;
    }

    // D. Ignore billing statements, payment due reminders, and UPI collect requests
    // when no actual debit/credit movement occurred.
    final hasCompletedMovement = lower.contains('debited') ||
        lower.contains('credited') ||
        lower.contains('spent') ||
        lower.contains('paid ') ||
        lower.contains('deposited') ||
        lower.contains('withdrawn') ||
        lower.contains('received') ||
        lower.contains('refund');

    if (!hasCompletedMovement &&
        (lower.contains('total amount due') ||
            lower.contains('minimum amount due') ||
            lower.contains('min amount due') ||
            lower.contains('min. due') ||
            lower.contains('statement generated') ||
            lower.contains('statement is generated') ||
            lower.contains('e-statement') ||
            lower.contains('collect request') ||
            lower.contains('payment request') ||
            lower.contains('has requested') ||
            lower.contains('mandate created'))) {
      return true;
    }

    // E. Ignore balance enquiry & statement messages without actual money movement
    final hasBalanceMention = lower.contains('balance is') ||
        lower.contains('bal in a/c') ||
        lower.contains('available balance') ||
        lower.contains('avail bal') ||
        lower.contains('clear balance') ||
        lower.contains('closing balance') ||
        lower.contains('outstanding balance') ||
        lower.contains('acct bal') ||
        lower.contains('mini statement') ||
        RegExp(r'\bbal(?:ance)?\s*[:\-]\s*(?:inr|rs\.?|₹)', caseSensitive: false).hasMatch(lower);

    final hasTransactionAction = lower.contains('debited') ||
        lower.contains('credited') ||
        lower.contains('spent') ||
        lower.contains('paid') ||
        lower.contains('payment') ||
        lower.contains('deposited') ||
        lower.contains('received') ||
        lower.contains('sent') ||
        lower.contains('withdrawn') ||
        lower.contains('purchase') ||
        lower.contains('refund') ||
        lower.contains('cashback');

    if (hasBalanceMention && !hasTransactionAction) {
      return true;
    }

    return false;
  }

  /// Checks if message indicates a refund
  static bool _isRefundMessage(String lower) {
    return lower.contains('refund of') ||
        lower.contains('refund received') ||
        lower.contains('refund has been credited') ||
        lower.contains('refund credited') ||
        lower.contains('has been refunded');
  }

  /// Extracts the transaction type ('income' or 'expense') based on full context.
  static String? _extractType(String lower) {
    // 1. Refunds are incoming money
    if (_isRefundMessage(lower)) {
      return 'income';
    }

    // 2. Cashbacks are incoming money
    if (lower.contains('cashback received') ||
        lower.contains('cashback credited') ||
        lower.contains('cashback of')) {
      return 'income';
    }

    // 3. Contextual check of user's account action (supports masked X/* digits and "was")
    final hasAccountCredit = RegExp(
      r'(?:your\s+(?:a/c|account|acct|card)|a/c\s*(?:no\.?\s*|ending\s*)?[x\*\d]+|account\s*(?:no\.?\s*|ending\s*)?[x\*\d]+|card\s*(?:no\.?\s*|ending\s*)?[x\*\d]+|acct\s*[x\*\d]*)\s+(?:has\s+been\s+|is\s+|was\s+)?(?:credited|deposited)',
      caseSensitive: false,
    ).hasMatch(lower) ||
    RegExp(
      r'(?:credited\s+to|credited\s+in|deposited\s+to|deposited\s+into|deposited\s+in)\s+(?:your\s+)?(?:a/c|account|acct|card)',
      caseSensitive: false,
    ).hasMatch(lower) ||
    RegExp(
      r'(?:inr|rs\.?|₹)\s*[\d,.]+\s+(?:is\s+|was\s+|has\s+been\s+)?(?:credited|deposited)\s+(?:to|in|into)\s+(?:your\s+)?(?:a/c|account|acct)',
      caseSensitive: false,
    ).hasMatch(lower);

    final hasAccountDebit = RegExp(
      r'(?:your\s+(?:a/c|account|acct|card)|a/c\s*(?:no\.?\s*|ending\s*)?[x\*\d]+|account\s*(?:no\.?\s*|ending\s*)?[x\*\d]+|card\s*(?:no\.?\s*|ending\s*)?[x\*\d]+|acct\s*[x\*\d]*)\s+(?:has\s+been\s+|is\s+|was\s+)?(?:debited|spent|deducted)',
      caseSensitive: false,
    ).hasMatch(lower) ||
    RegExp(
      r'(?:debited\s+from|deducted\s+from|spent\s+from|spent\s+on|withdrawn\s+from)\s+(?:your\s+)?(?:a/c|account|acct|card)',
      caseSensitive: false,
    ).hasMatch(lower) ||
    RegExp(
      r'(?:inr|rs\.?|₹)\s*[\d,.]+\s+(?:is\s+|was\s+|has\s+been\s+)?debited\s+from\s+(?:your\s+)?(?:a/c|account|acct)',
      caseSensitive: false,
    ).hasMatch(lower);

    if (hasAccountCredit && !hasAccountDebit) {
      return 'income';
    }
    if (hasAccountDebit && !hasAccountCredit) {
      return 'expense';
    }

    // If both credit and debit are present in message:
    // Check explicit "your a/c" / "your account" ownership first, then clause order
    if (hasAccountCredit && hasAccountDebit) {
      if (RegExp(r'your\s+(?:a/c|account|acct)\s+(?:has\s+been\s+|is\s+|was\s+)?(?:credited|deposited)', caseSensitive: false).hasMatch(lower) ||
          RegExp(r'(?:credited|deposited)\s+(?:to|in|into)\s+your\s+(?:a/c|account|acct)', caseSensitive: false).hasMatch(lower)) {
        return 'income';
      }
      if (RegExp(r'your\s+(?:a/c|account|acct)\s+(?:has\s+been\s+|is\s+|was\s+)?debited', caseSensitive: false).hasMatch(lower) ||
          RegExp(r'debited\s+from\s+your\s+(?:a/c|account|acct)', caseSensitive: false).hasMatch(lower)) {
        return 'expense';
      }
    }

    // e.g. "debited from A/C ... and credited to VPA xyz"
    if (lower.contains('debited') && lower.contains('credited to')) {
      final debitedIndex = lower.indexOf('debited');
      final creditedToIndex = lower.indexOf('credited to');
      if (debitedIndex < creditedToIndex) {
        return 'expense'; // User account was debited, merchant account credited
      }
      return 'income';
    }

    // e.g. "credited to A/C ... towards payment of"
    if (lower.contains('credited') && (lower.contains('payment') || lower.contains('purchase'))) {
      if (hasAccountCredit) {
        return 'income';
      }
    }

    // 4. Check received with amount / payment
    final hasReceivedPattern = RegExp(
      r'(?:received\s+(?:payment\s+of\s+)?(?:inr|rs\.?|₹)\s*[\d,.]+|\b(?:inr|rs\.?|₹)\s*[\d,.]+\s+(?:has\s+been\s+|was\s+|is\s+)?received\b|you\s+(?:have\s+)?received\b|money\s+received|payment\s+received|amount\s+received)',
      caseSensitive: false,
    ).hasMatch(lower);

    if (hasReceivedPattern) {
      return 'income';
    }

    // 5. Specific Credit indicators
    final creditKeywords = [
      'credited by',
      'credited with',
      'credited for',
      'credited towards',
      'credited in',
      'credited to',
      'is credited',
      'was credited',
      'has been credited',
      'got credited',
      'amount credited',
      'deposited into',
      'deposited in',
      'deposited to',
      'amount deposited',
      'salary for',
      'salary credited',
      'salary deposited',
      'payroll credited',
      'neft credit',
      'imps credit',
      'rtgs credit',
      'money added to',
      'money received',
      'refund received',
      'received from',
    ];

    for (final kw in creditKeywords) {
      if (lower.contains(kw)) return 'income';
    }

    // 6. Specific Debit indicators
    final debitKeywords = [
      'debited by',
      'debited from',
      'debited for',
      'debited with',
      'is debited',
      'was debited',
      'has been debited',
      'got debited',
      'auto-debited',
      'auto debited',
      'amount debited',
      'debited',
      'spent at',
      'spent on',
      'spent rs',
      'spent inr',
      'spent',
      'paid to',
      'paid towards',
      'paid through upi',
      'paid using',
      'paid rs',
      'paid inr',
      'paid',
      'payment sent',
      'upi payment sent',
      'payment successful',
      'payment to',
      'sent to',
      'sent rs',
      'sent inr',
      'money sent',
      'withdrawn from',
      'cash withdrawal',
      'atm withdrawal',
      'purchase of',
      'purchase at',
      'purchase on',
      'purchase',
      'charged on',
      'deducted from',
      'transferred to',
      'transfer to',
      'transfer successful',
    ];

    for (final kw in debitKeywords) {
      if (lower.contains(kw)) return 'expense';
    }

    // 7. Standalone fallback
    if (lower.contains('credited')) return 'income';
    if (lower.contains('debited')) return 'expense';

    return null;
  }

  /// Extracts numeric transaction amount from SMS text, skipping balance/limit figures when possible.
  static double? _extractAmount(String text) {
    final patterns = [
      RegExp(r'(?:inr|rs\.?|₹)\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
      RegExp(r'([\d,]+(?:\.\d{1,2})?)\s*(?:inr|rs\.?|₹)', caseSensitive: false),
      RegExp(r'(?:debited|credited|spent|paid|received|deposited)\s+(?:by|with|for|of)?\s*(?:rs\.?|inr|₹)?\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
    ];

    final balancePrefixPattern = RegExp(
      r'(?:avl\.?\s*bal|avail\.?\s*bal|available\s+balance|clear\s+bal(?:ance)?|closing\s+bal(?:ance)?|credit\s+limit|outstanding|\bbal(?:ance)?)\s*(?:is|:|\-)?\s*$',
      caseSensitive: false,
    );

    double? fallback;
    for (final reg in patterns) {
      for (final match in reg.allMatches(text)) {
        final raw = (match.group(1) ?? (match.groupCount >= 2 ? match.group(2) : null) ?? '').replaceAll(',', '');
        final val = double.tryParse(raw);
        if (val == null || val <= 0) continue;

        final prefixStart = (match.start - 28).clamp(0, text.length);
        final prefix = text.substring(prefixStart, match.start);
        if (balancePrefixPattern.hasMatch(prefix)) {
          fallback ??= val;
          continue;
        }
        return val;
      }
    }

    return fallback;
  }

  /// Extracts and normalizes merchant / receiver / payer name.
  static String? _extractMerchant(String text, String type) {
    // 1. UPI/P2M/<rrn>/<MERCHANT>/... or UPI/P2A/<rrn>/<MERCHANT>/...
    final upiP2mMatch = RegExp(r'UPI/(?:P2M|P2A|REV)/\d+/([^/]+)', caseSensitive: false).firstMatch(text);
    if (upiP2mMatch != null) {
      final raw = upiP2mMatch.group(1)?.trim();
      final clean = _normalizeMerchant(raw);
      if (clean != null) return clean;
    }

    // 2. Check for parenthesized name after VPA: e.g. "to 9876543210@paytm (Raju Tea Stall)"
    final parenMatch = RegExp(r'\([A-Za-z0-9\s\.\-&]{3,30}\)').firstMatch(text);
    if (parenMatch != null) {
      final candidate = parenMatch.group(0)!.replaceAll(RegExp(r'[\(\)]'), '').trim();
      final clean = _normalizeMerchant(candidate);
      if (clean != null) return clean;
    }

    // 3. Standard transaction regex patterns with strict word boundaries
    final patterns = [
      RegExp(r'\b(?:paid\s+(?:rs\.?|inr|₹)?\s*[\d,.]*\s*to|sent\s+(?:rs\.?|inr|₹)?\s*[\d,.]*\s*to|transfer\s+to|transferred\s+to|payment\s+to|txn\s+to|paid\s+through\s+upi\s+to)\s+([A-Za-z0-9\.\*\-@&_ ]{2,35})', caseSensitive: false),
      RegExp(r'\b(?:to\s+vpa|to|towards)\s+([A-Za-z0-9\.\*\-@&_ ]{2,35})', caseSensitive: false),
      RegExp(r'\b(?:at|info[:\-])\s+([A-Za-z0-9\.\*\-@&_ ]{2,35})', caseSensitive: false),
      RegExp(r'\b(?:received\s+(?:rs\.?|inr|₹)?\s*[\d,.]*\s*from|from\s+vpa|from|credited\s+by)\s+([A-Za-z0-9\.\*\-@&_ ]{2,35})', caseSensitive: false),
    ];

    for (final reg in patterns) {
      for (final match in reg.allMatches(text)) {
        final raw = match.group(1)?.trim() ?? '';
        final clean = _normalizeMerchant(raw);
        if (clean != null) return clean;
      }
    }

    return null;
  }

  /// Cleans, strips reference IDs and VPA noise, and normalizes a candidate merchant string.
  static String? _normalizeMerchant(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    var candidate = raw.trim();

    // Remove stop words and following text
    candidate = candidate.split(RegExp(
      r'\s+(?:on|ref|ref\s+no|utr|rrn|avl|bal|date|using|via|upi|a/c|acct|ending|through|for)\b',
      caseSensitive: false,
    )).first;

    // Handle VPA (@handle)
    if (candidate.contains('@')) {
      final parts = candidate.split('@');
      final prefix = parts.first;
      // If prefix is only digits (phone number), check if subsequent parts have text
      if (RegExp(r'^\d+$').hasMatch(prefix)) {
        return null;
      }
      candidate = prefix;
    }

    // Replace dots, underscores, dashes with spaces
    candidate = candidate.replaceAll(RegExp(r'[\._\-]'), ' ');

    // Strip trailing reference IDs or numbers
    candidate = candidate.replaceAll(RegExp(r'\b\d{4,}\b'), '').trim();

    // Strip special punctuation
    candidate = candidate.replaceAll(RegExp(r'[^\w\s&]'), '').trim();

    if (candidate.length < 2) return null;

    final normalized = _capitalize(candidate);
    final lower = normalized.toLowerCase();

    // Check blacklist (ignore bank names or UPI app names as merchants)
    if (_blacklistedMerchantNames.contains(lower)) {
      return null;
    }

    // Ignore purely numeric or single word numbers
    if (double.tryParse(candidate) != null) return null;

    return normalized;
  }

  /// Extracts bank name from sender code or SMS body.
  static String? _extractBank(String? sender, String text) {
    if (sender != null) {
      final cleanSender = sender.toUpperCase();
      for (final entry in bankSenderMap.entries) {
        if (cleanSender.contains(entry.key)) {
          return entry.value;
        }
      }
    }

    final upperText = text.toUpperCase();
    for (final entry in bankSenderMap.entries) {
      if (upperText.contains(entry.key)) {
        return entry.value;
      }
    }

    return 'Bank';
  }

  /// Extracts transaction reference number (UTR, RRN, Ref No, UPI Ref).
  static String? _extractReference(String text) {
    // 1. UPI/P2M/<rrn>/... or UPI/P2A/<rrn>/...
    final upiP2mMatch = RegExp(r'UPI/(?:P2M|P2A|REV)/([0-9]{6,25})', caseSensitive: false).firstMatch(text);
    if (upiP2mMatch != null) {
      return upiP2mMatch.group(1)?.trim();
    }

    // 2. Standard Ref No, UTR, RRN, Txn ID, UPI Ref
    final refReg = RegExp(
      r'(?:ref(?:\s+no)?\.?|utr|rrn|txn(?:\s+id)?|upi\s+(?:ref|txn\s+id))\s*[:\-]?\s*([A-Za-z0-9]{6,25})',
      caseSensitive: false,
    );
    final match = refReg.firstMatch(text);
    if (match != null) {
      return match.group(1)?.trim();
    }
    return null;
  }

  /// Detects payment method.
  static String _detectPaymentMethod(String lower) {
    if (lower.contains('upi') || lower.contains('@')) return 'UPI';
    if (lower.contains('credit card') || lower.contains('debit card') || lower.contains('card ending') || lower.contains('card xx')) {
      return 'Card';
    }
    if (lower.contains('atm') || lower.contains('cash withdrawal')) return 'Cash';
    if (lower.contains('netbanking') || lower.contains('neft') || lower.contains('rtgs') || lower.contains('imps')) {
      return 'Bank transfer';
    }
    return 'UPI';
  }

  /// Extracts valid calendar transaction date from SMS (ignores account/RRN digit runs).
  static DateTime? _extractDate(String text) {
    final maxYear = DateTime.now().year + 2;
    final patterns = [
      // Separated formats: 24-NOV-26, 24/11/2026, 24 Nov 2024
      RegExp(r'\b(\d{1,2})[-/\s]([A-Za-z]{3,9}|\d{1,2})[-/\s](\d{2,4})\b', caseSensitive: false),
      // Compact alpha month format: 20Nov26, 01Dec2024
      RegExp(r'\b(\d{1,2})(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*(\d{2,4})\b', caseSensitive: false),
    ];

    for (final reg in patterns) {
      for (final match in reg.allMatches(text)) {
        try {
          final day = int.parse(match.group(1)!);
          final monthStr = match.group(2)!;
          var year = int.parse(match.group(3)!);
          if (year < 100) year += 2000;

          if (year < 2000 || year > maxYear) continue;
          if (day < 1 || day > 31) continue;

          int month;
          final numericMonth = int.tryParse(monthStr);
          if (numericMonth != null) {
            month = numericMonth;
          } else {
            final parsed = DateFormat('MMM').parse(monthStr.substring(0, 3));
            month = parsed.month;
          }

          if (month < 1 || month > 12) continue;

          final dt = DateTime(year, month, day);
          if (dt.year == year && dt.month == month && dt.day == day) {
            return dt;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  /// Fast deterministic short hash for fallback fingerprinting
  static String _generateShortHash(String input) {
    final normalized = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    var hash = 0xcbf29ce484222325;
    for (var i = 0; i < normalized.length; i++) {
      hash ^= normalized.codeUnitAt(i);
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0').substring(0, 8);
  }

  /// Generic phrases that must NEVER be stored as a merchant rule identifier.
  static const Set<String> _genericPaymentLabels = {
    'card / upi payment',
    'upi payment',
    'bank credit',
    'refund received',
    'unknown upi merchant',
    'unknown merchant',
    'unknown',
    'payment',
    'transaction',
    'transfer',
    'online payment',
    'auto-detected',
    'auto detected',
    'other expenses',
    'other',
  };

  /// Returns true if [candidate] is a stable, non-generic payment-source identifier
  /// safe for saving a reusable merchant category rule.
  static bool isSafePaymentSourceIdentifier(String? candidate) {
    if (candidate == null) return false;
    final trimmed = candidate.trim();
    if (trimmed.length < 3) return false;

    final lower = trimmed.toLowerCase();
    if (_blacklistedMerchantNames.contains(lower) || _genericPaymentLabels.contains(lower)) {
      return false;
    }

    // Reject amounts, dates, or pure numeric strings
    if (double.tryParse(trimmed.replaceAll(',', '')) != null) return false;
    if (RegExp(r'^fp-\d{8}-').hasMatch(lower)) return false;

    // Reject long numeric UTR/reference IDs (e.g. 12-digit RRN)
    if (RegExp(r'^\d{6,}$').hasMatch(trimmed)) return false;

    // Reject generic phrases containing "upi payment" or "bank credit"
    if (lower == 'upi' || lower == 'upi transfer' || lower == 'bank transfer') {
      return false;
    }

    // Reject DLT SMS sender IDs (e.g. VM-HDFCBK, HDFCBK, SBIINB, ICICIB, AXISBK)
    if (RegExp(r'^[a-z]{2}-[a-z0-9]{4,10}$').hasMatch(lower)) {
      return false;
    }
    if (!lower.contains(' ')) {
      for (final code in bankSenderMap.keys) {
        final lc = code.toLowerCase();
        if (lower == lc ||
            lower == '${lc}bk' ||
            lower == '${lc}bnk' ||
            lower == '${lc}b' ||
            lower == '${lc}inb' ||
            lower == '${lc}sms') {
          return false;
        }
      }
    }

    return true;
  }

  /// Extracts a stable, unique payment-source identifier (VPA, payee account, or merchant descriptor)
  /// from an SMS body and/or merchant name. Returns null if no reliable identifier exists.
  static String? extractStablePaymentSource({
    String? body,
    String? merchant,
  }) {
    if (body != null && body.trim().isNotEmpty) {
      // 1. Prefer UPI VPA (e.g. 9876543210@paytm, shop@oksbi)
      final vpaMatches = RegExp(r'\b([a-zA-Z0-9._\-]{2,40}@[a-zA-Z0-9]{2,20})\b').allMatches(body);
      for (final m in vpaMatches) {
        final vpa = m.group(1)!.toLowerCase();
        final handle = vpa.split('@').last;
        // Skip email domains (contain a dot after @)
        if (!handle.contains('.') && isSafePaymentSourceIdentifier(vpa)) {
          return vpa;
        }
      }

      // 2. Check explicit payee/beneficiary destination account (not user's own debited A/C)
      final payeeAccMatch = RegExp(
        r'\b(?:to|towards|credited\s+to)\s+(?:a/c|acct|account)\s*(?:no\.?|ending)?\s*([\*Xx\d]{3,16})\b',
        caseSensitive: false,
      ).firstMatch(body);
      if (payeeAccMatch != null) {
        final rawAcc = payeeAccMatch.group(1)!.replaceAll(RegExp(r'[^0-9]'), '');
        if (rawAcc.length >= 3) {
          return 'acct:$rawAcc';
        }
      }
    }

    // 3. Fall back to non-generic normalized merchant descriptor
    if (isSafePaymentSourceIdentifier(merchant)) {
      return merchant!.trim().toLowerCase();
    }

    return null;
  }

  /// Capitalizes words in a string.
  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s.split(' ').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + (word.length > 1 ? word.substring(1).toLowerCase() : '');
    }).join(' ');
  }
}
