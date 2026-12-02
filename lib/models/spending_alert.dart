class SpendingAlert {
  final int? id;
  final String category;
  final int alertLevel; // 1 = 75%, 2 = 90%, 3 = 100%+, 4 = overall high
  final String message;
  final DateTime createdAt;
  final bool isRead;

  const SpendingAlert({
    this.id,
    required this.category,
    required this.alertLevel,
    required this.message,
    required this.createdAt,
    this.isRead = false,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'category': category,
        'alert_level': alertLevel,
        'message': message,
        'created_at': createdAt.toIso8601String(),
        'is_read': isRead ? 1 : 0,
      };

  factory SpendingAlert.fromMap(Map<String, Object?> map) {
    return SpendingAlert(
      id: map['id'] as int?,
      category: map['category'] as String,
      alertLevel: map['alert_level'] as int,
      message: map['message'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      isRead: (map['is_read'] as int?) == 1,
    );
  }
}
