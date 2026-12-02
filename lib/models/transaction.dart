class MoneyTransaction {
  final int? id;
  final String title;
  final String category;
  final double amount;
  final String type; // 'income' or 'expense'
  final DateTime date;
  final String paymentMethod;
  final String note;
  final String source; // 'manual', 'sms', 'notification', 'bank'
  final String? merchant;
  final String? bankName;
  final String? referenceId;
  final String? rawSms;

  const MoneyTransaction({
    this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.type,
    required this.date,
    required this.paymentMethod,
    required this.note,
    this.source = 'manual',
    this.merchant,
    this.bankName,
    this.referenceId,
    this.rawSms,
  });

  static String resolveTitle(String? title, String category, String? merchant) {
    if (title != null && title.trim().isNotEmpty) {
      return title.trim();
    }
    if (merchant != null && merchant.trim().isNotEmpty) {
      return merchant.trim();
    }
    return category;
  }

  bool get isIncome => type.toLowerCase() == 'income';
  bool get isAutoDetected => source.toLowerCase() != 'manual';

  MoneyTransaction copyWith({
    int? id,
    String? title,
    String? category,
    double? amount,
    String? type,
    DateTime? date,
    String? paymentMethod,
    String? note,
    String? source,
    String? merchant,
    String? bankName,
    String? referenceId,
    String? rawSms,
  }) {
    return MoneyTransaction(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      date: date ?? this.date,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      note: note ?? this.note,
      source: source ?? this.source,
      merchant: merchant ?? this.merchant,
      bankName: bankName ?? this.bankName,
      referenceId: referenceId ?? this.referenceId,
      rawSms: rawSms ?? this.rawSms,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title.trim().isNotEmpty ? title.trim() : resolveTitle(title, category, merchant),
        'category': category,
        'amount': amount,
        'type': type,
        'date': date.toIso8601String(),
        'payment_method': paymentMethod,
        'note': note,
        'source': source,
        'merchant': merchant,
        'bank_name': bankName,
        'reference_id': referenceId,
        'raw_sms': rawSms,
      };

  factory MoneyTransaction.fromMap(Map<String, Object?> map) {
    final rawTitle = map['title'] as String?;
    final cat = (map['category'] as String?) ?? 'Other Expenses';
    final merch = map['merchant'] as String?;
    final finalTitle = (rawTitle != null && rawTitle.trim().isNotEmpty)
        ? rawTitle
        : resolveTitle(rawTitle, cat, merch);

    return MoneyTransaction(
      id: map['id'] as int?,
      title: finalTitle,
      category: cat,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      type: (map['type'] as String?) ?? 'expense',
      date: map['date'] != null
          ? DateTime.tryParse(map['date'] as String) ?? DateTime.now()
          : DateTime.now(),
      paymentMethod: (map['payment_method'] as String?) ?? 'UPI',
      note: (map['note'] as String?) ?? '',
      source: (map['source'] as String?) ?? 'manual',
      merchant: merch,
      bankName: map['bank_name'] as String?,
      referenceId: map['reference_id'] as String?,
      rawSms: map['raw_sms'] as String?,
    );
  }
}
