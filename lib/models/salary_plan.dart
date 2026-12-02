class SalaryPlan {
  final int? id;
  final int month;
  final int year;
  final double monthlySalary;
  final double additionalIncome;
  final String notes;

  const SalaryPlan({
    this.id,
    required this.month,
    required this.year,
    required this.monthlySalary,
    this.additionalIncome = 0.0,
    this.notes = '',
  });

  double get totalIncome => monthlySalary + additionalIncome;

  SalaryPlan copyWith({
    int? id,
    int? month,
    int? year,
    double? monthlySalary,
    double? additionalIncome,
    String? notes,
  }) {
    return SalaryPlan(
      id: id ?? this.id,
      month: month ?? this.month,
      year: year ?? this.year,
      monthlySalary: monthlySalary ?? this.monthlySalary,
      additionalIncome: additionalIncome ?? this.additionalIncome,
      notes: notes ?? this.notes,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'month': month,
        'year': year,
        'monthly_salary': monthlySalary,
        'additional_income': additionalIncome,
        'notes': notes,
      };

  factory SalaryPlan.fromMap(Map<String, Object?> map) {
    return SalaryPlan(
      id: map['id'] as int?,
      month: map['month'] as int,
      year: map['year'] as int,
      monthlySalary: (map['monthly_salary'] as num).toDouble(),
      additionalIncome: (map['additional_income'] as num?)?.toDouble() ?? 0.0,
      notes: (map['notes'] as String?) ?? '',
    );
  }
}
