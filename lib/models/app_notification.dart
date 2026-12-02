class AppNotificationType {
  static const String expenseRecorded = 'expense_recorded';
  static const String incomeReceived = 'income_received';
  static const String budgetWarning = 'budget_warning';
  static const String budgetExceeded = 'budget_exceeded';
  static const String lowBalance = 'low_balance';
  static const String billReminder = 'bill_reminder';
  static const String goalMilestone = 'goal_milestone';
  static const String unusualSpending = 'unusual_spending';
  static const String dailySummary = 'daily_summary';
  static const String monthlySavings = 'monthly_savings';
}

class AppNotification {
  final int? id;
  final String title;
  final String message;
  final String type;
  final DateTime createdAt;
  final bool isRead;
  final int? relatedId;
  final String? relatedType; // 'transaction', 'budget', 'bill', 'goal', 'monthly_savings', 'dashboard'
  final String? relatedCategory;
  final String? dedupeKey;

  const AppNotification({
    this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.createdAt,
    this.isRead = false,
    this.relatedId,
    this.relatedType,
    this.relatedCategory,
    this.dedupeKey,
  });

  AppNotification copyWith({
    int? id,
    String? title,
    String? message,
    String? type,
    DateTime? createdAt,
    bool? isRead,
    int? relatedId,
    String? relatedType,
    String? relatedCategory,
    String? dedupeKey,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
      relatedId: relatedId ?? this.relatedId,
      relatedType: relatedType ?? this.relatedType,
      relatedCategory: relatedCategory ?? this.relatedCategory,
      dedupeKey: dedupeKey ?? this.dedupeKey,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'message': message,
        'type': type,
        'created_at': createdAt.toIso8601String(),
        'is_read': isRead ? 1 : 0,
        'related_id': relatedId,
        'related_type': relatedType,
        'related_category': relatedCategory,
        'dedupe_key': dedupeKey,
      };

  factory AppNotification.fromMap(Map<String, Object?> map) {
    return AppNotification(
      id: map['id'] as int?,
      title: (map['title'] as String?) ?? '',
      message: (map['message'] as String?) ?? '',
      type: (map['type'] as String?) ?? AppNotificationType.expenseRecorded,
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ?? DateTime.now(),
      isRead: (map['is_read'] as int?) == 1,
      relatedId: (map['related_id'] as num?)?.toInt(),
      relatedType: map['related_type'] as String?,
      relatedCategory: map['related_category'] as String?,
      dedupeKey: map['dedupe_key'] as String?,
    );
  }
}
