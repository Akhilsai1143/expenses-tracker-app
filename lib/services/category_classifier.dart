import '../models/app_category.dart';
import '../models/merchant_rule.dart';
import 'database_service.dart';
import 'sms_parser.dart';

class CategoryClassificationResult {
  final String category;
  final bool isConfident;
  final String? matchedKeyword;

  const CategoryClassificationResult({
    required this.category,
    required this.isConfident,
    this.matchedKeyword,
  });
}

class CategoryClassifier {
  /// Structured category priority order for matching
  static const List<String> _categoryPriorityOrder = [
    'Health & Medical',
    'Fuel',
    'Bills & Utilities',
    'Transportation',
    'Food & Dining',
    'Groceries',
    'Subscriptions',
    'Travel',
    'Education',
    'Personal Care',
    'Entertainment',
    'Rent',
    'Shopping',
  ];

  /// Classifies a merchant/description into an AppCategory name with confidence rating.
  /// 1. Checks user-defined / learned rules from the database first (highest priority).
  /// 2. Checks built-in keyword dictionaries for each category.
  /// 3. If confident, marks isConfident = true.
  /// 4. If uncertain, marks isConfident = false so the UI/service can tag for review.
  static Future<CategoryClassificationResult> classifyWithConfidence({
    required String text,
    required String type,
    String? merchant,
    String? paymentSourceId,
    List<MerchantRule>? preloadedRules,
  }) async {
    final lowerText = _normalizeText(text);
    final lowerMerchant = _normalizeMerchantKey(merchant ?? '');
    final lowerSourceId = (paymentSourceId ?? '').toLowerCase().trim();

    // 1. User-defined / learned rules from Database (Highest Priority)
    // Ensure expense-only rules never override incoming ('income') transactions.
    final rules = preloadedRules ?? await DatabaseService.instance.getMerchantRules();
    for (final rule in rules) {
      final rawK = rule.keyword.toLowerCase().trim();
      final k = _normalizeMerchantKey(rawK);
      if (rawK.isEmpty || k.isEmpty) continue;
      final ruleIsIncome = AppCategory.findByName(rule.category).isIncome;
      if (type == 'income' && !ruleIsIncome) continue;
      if (type == 'expense' && ruleIsIncome) continue;

      final matchesSource = lowerSourceId.isNotEmpty && (lowerSourceId == rawK || lowerSourceId == k);
      final matchesMerchant = lowerMerchant.isNotEmpty &&
          (lowerMerchant == k || _matchesKeyword(lowerMerchant, k));
      final matchesText = rawK.contains('@') || rawK.startsWith('acct:')
          ? text.toLowerCase().contains(rawK)
          : _matchesKeyword(lowerText, k);
      if (matchesSource || matchesMerchant || matchesText) {
        return CategoryClassificationResult(
          category: rule.category,
          isConfident: true,
          matchedKeyword: rule.keyword,
        );
      }
    }

    // 2. Income Classification
    if (type == 'income') {
      if (lowerText.contains('salary') ||
          lowerText.contains('payroll') ||
          lowerText.contains('wages') ||
          lowerText.contains('stipend')) {
        return const CategoryClassificationResult(
          category: 'Salary',
          isConfident: true,
          matchedKeyword: 'salary',
        );
      }
      return const CategoryClassificationResult(
        category: 'Income',
        isConfident: true,
        matchedKeyword: 'income',
      );
    }

    // 3. Expense Categories matching in prioritized order
    for (final catName in _categoryPriorityOrder) {
      final category = AppCategory.findByName(catName);
      for (final kw in category.defaultKeywords) {
        if (_matchesKeyword(lowerText, kw) || (lowerMerchant.isNotEmpty && _matchesKeyword(lowerMerchant, kw))) {
          return CategoryClassificationResult(
            category: category.name,
            isConfident: true,
            matchedKeyword: kw,
          );
        }
      }
    }

    // 4. Check other remaining expense categories
    for (final cat in AppCategory.expenseCategories) {
      if (_categoryPriorityOrder.contains(cat.name) || cat.id == 'other_expenses') {
        continue;
      }
      for (final kw in cat.defaultKeywords) {
        if (_matchesKeyword(lowerText, kw) || (lowerMerchant.isNotEmpty && _matchesKeyword(lowerMerchant, kw))) {
          return CategoryClassificationResult(
            category: cat.name,
            isConfident: true,
            matchedKeyword: kw,
          );
        }
      }
    }

    // 5. Fallback for unclassified / uncertain small shop merchant
    return const CategoryClassificationResult(
      category: 'Other Expenses',
      isConfident: false,
      matchedKeyword: null,
    );
  }

  /// Backward-compatible classify method returning the category name.
  static Future<String> classify({
    required String text,
    required String type,
    String? merchant,
    String? paymentSourceId,
    List<MerchantRule>? preloadedRules,
  }) async {
    final result = await classifyWithConfidence(
      text: text,
      type: type,
      merchant: merchant,
      paymentSourceId: paymentSourceId,
      preloadedRules: preloadedRules,
    );
    return result.category;
  }

  static String _normalizeText(String input) {
    return input.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Normalizes merchant identifiers for reliable matching across capitalization,
  /// extra spaces, and common punctuation while preserving VPAs (@) and acct: IDs.
  static String _normalizeMerchantKey(String input) {
    final trimmed = input.toLowerCase().trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('@') || trimmed.startsWith('acct:')) {
      return trimmed.replaceAll(RegExp(r'\s+'), '');
    }
    return trimmed
        .replaceAll(RegExp(r"['’.,\-_/]+"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Matches keyword against text using strict word-token boundaries for both
  /// single-word and multi-word keywords.
  static bool _matchesKeyword(String text, String keyword) {
    if (keyword.isEmpty) return false;
    final escaped = RegExp.escape(keyword).replaceAll(RegExp(r'\\ '), r'\s+');
    final pattern = RegExp('(^|[^a-z0-9_])$escaped([^a-z0-9_]|\$)', caseSensitive: false);
    return pattern.hasMatch(text);
  }

  /// Remembers a user category correction ONLY if [merchantOrTitle] is a safe,
  /// non-generic payment-source identifier. Returns true if a rule was saved.
  static Future<bool> learnCorrection({
    required String merchantOrTitle,
    required String category,
  }) async {
    if (!SmsParser.isSafePaymentSourceIdentifier(merchantOrTitle)) {
      return false;
    }
    final cleaned = _normalizeMerchantKey(merchantOrTitle);
    if (!SmsParser.isSafePaymentSourceIdentifier(cleaned)) {
      return false;
    }
    await DatabaseService.instance.learnMerchantRule(cleaned, category);
    return true;
  }
}
