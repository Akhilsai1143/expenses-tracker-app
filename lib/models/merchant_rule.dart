class MerchantRule {
  final int? id;
  final String keyword;
  final String category;
  final DateTime createdAt;

  const MerchantRule({
    this.id,
    required this.keyword,
    required this.category,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'keyword': keyword.toLowerCase().trim(),
        'category': category,
        'created_at': createdAt.toIso8601String(),
      };

  factory MerchantRule.fromMap(Map<String, Object?> map) {
    return MerchantRule(
      id: map['id'] as int?,
      keyword: map['keyword'] as String,
      category: map['category'] as String,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
