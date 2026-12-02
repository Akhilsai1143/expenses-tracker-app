class MonthlySavings {
  final int? id;
  final int year;
  final int month;
  final double totalIncome;
  final double totalExpense;
  final double savedAmount;
  final double overspentAmount;
  final String status; // 'saved', 'overspent', 'even'
  final DateTime recordedAt;

  const MonthlySavings({
    this.id,
    required this.year,
    required this.month,
    required this.totalIncome,
    required this.totalExpense,
    required this.savedAmount,
    required this.overspentAmount,
    required this.status,
    required this.recordedAt,
  });

  bool get isOverspent => overspentAmount > 0;
  double get netRemaining => totalIncome - totalExpense;

  Map<String, Object?> toMap() => {
        'id': id,
        'year': year,
        'month': month,
        'total_income': totalIncome,
        'total_expense': totalExpense,
        'saved_amount': savedAmount,
        'overspent_amount': overspentAmount,
        'status': status,
        'recorded_at': recordedAt.toIso8601String(),
      };

  factory MonthlySavings.fromMap(Map<String, Object?> map) {
    return MonthlySavings(
      id: map['id'] as int?,
      year: (map['year'] as num).toInt(),
      month: (map['month'] as num).toInt(),
      totalIncome: (map['total_income'] as num?)?.toDouble() ?? 0.0,
      totalExpense: (map['total_expense'] as num?)?.toDouble() ?? 0.0,
      savedAmount: (map['saved_amount'] as num?)?.toDouble() ?? 0.0,
      overspentAmount: (map['overspent_amount'] as num?)?.toDouble() ?? 0.0,
      status: (map['status'] as String?) ?? 'even',
      recordedAt: DateTime.tryParse((map['recorded_at'] as String?) ?? '') ?? DateTime.now(),
    );
  }
}
