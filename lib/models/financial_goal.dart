class FinancialGoal {
  final int? id;
  final String name;
  final double targetAmount;
  final double currentAmount;
  final DateTime startDate;
  final DateTime targetDate;
  final String status; // 'in_progress', 'completed', 'cancelled'
  final String notes;

  const FinancialGoal({
    this.id,
    required this.name,
    required this.targetAmount,
    this.currentAmount = 0.0,
    required this.startDate,
    required this.targetDate,
    this.status = 'in_progress',
    this.notes = '',
  });

  double get progressRatio => targetAmount <= 0 ? 0.0 : (currentAmount / targetAmount).clamp(0.0, 1.0);
  double get remainingAmount => (targetAmount - currentAmount).clamp(0.0, double.infinity);
  bool get isAchieved => currentAmount >= targetAmount;

  String get motivationalMessage {
    final pct = (progressRatio * 100).round();
    if (isAchieved) {
      return "🎉 Outstanding! You've achieved your savings goal!";
    }
    if (pct >= 85) {
      return "Almost there! Only ₹${remainingAmount.toStringAsFixed(0)} more to reach your goal!";
    }
    if (pct >= 50) {
      return "You're doing great! You've completed $pct% of your goal.";
    }
    if (pct > 0) {
      return "Great start! Keep setting money aside regularly.";
    }
    return "Start saving today to reach your target!";
  }

  FinancialGoal copyWith({
    int? id,
    String? name,
    double? targetAmount,
    double? currentAmount,
    DateTime? startDate,
    DateTime? targetDate,
    String? status,
    String? notes,
  }) {
    return FinancialGoal(
      id: id ?? this.id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      currentAmount: currentAmount ?? this.currentAmount,
      startDate: startDate ?? this.startDate,
      targetDate: targetDate ?? this.targetDate,
      status: status ?? this.status,
      notes: notes ?? this.notes,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'target_amount': targetAmount,
        'current_amount': currentAmount,
        'start_date': startDate.toIso8601String(),
        'target_date': targetDate.toIso8601String(),
        'status': status,
        'notes': notes,
      };

  factory FinancialGoal.fromMap(Map<String, Object?> map) {
    return FinancialGoal(
      id: map['id'] as int?,
      name: map['name'] as String,
      targetAmount: (map['target_amount'] as num).toDouble(),
      currentAmount: (map['current_amount'] as num?)?.toDouble() ?? 0.0,
      startDate: DateTime.parse(map['start_date'] as String),
      targetDate: DateTime.parse(map['target_date'] as String),
      status: (map['status'] as String?) ?? 'in_progress',
      notes: (map['notes'] as String?) ?? '',
    );
  }
}
