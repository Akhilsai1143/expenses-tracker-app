class CategoryBudget {
  final int? id;
  final String category;
  final double budgetAmount;

  const CategoryBudget({
    this.id,
    required this.category,
    required this.budgetAmount,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'category': category,
        'budget_amount': budgetAmount,
      };

  factory CategoryBudget.fromMap(Map<String, Object?> map) {
    return CategoryBudget(
      id: map['id'] as int?,
      category: map['category'] as String,
      budgetAmount: (map['budget_amount'] as num).toDouble(),
    );
  }

  CategoryBudget copyWith({
    int? id,
    String? category,
    double? budgetAmount,
  }) {
    return CategoryBudget(
      id: id ?? this.id,
      category: category ?? this.category,
      budgetAmount: budgetAmount ?? this.budgetAmount,
    );
  }
}
