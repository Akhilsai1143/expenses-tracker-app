class BillReminder {
  final int? id;
  final String name;
  final double amount;
  final String category;
  final DateTime dueDate;
  final int reminderDaysBefore; // e.g. 3, 1, 0
  final String recurrence; // 'one-time', 'weekly', 'monthly', 'yearly'
  final bool isPaid;
  final DateTime? paidDate;
  final String notes;

  const BillReminder({
    this.id,
    required this.name,
    required this.amount,
    required this.category,
    required this.dueDate,
    this.reminderDaysBefore = 3,
    this.recurrence = 'monthly',
    this.isPaid = false,
    this.paidDate,
    this.notes = '',
  });

  bool get isOverdue {
    if (isPaid) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.isBefore(today);
  }

  bool get isDueToday {
    if (isPaid) return false;
    final now = DateTime.now();
    return dueDate.year == now.year && dueDate.month == now.month && dueDate.day == now.day;
  }

  int get daysUntilDue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.difference(today).inDays;
  }

  String get statusText {
    if (isPaid) return 'Paid';
    if (isOverdue) {
      final days = daysUntilDue.abs();
      return 'Overdue by $days ${days == 1 ? 'day' : 'days'}';
    }
    if (isDueToday) return 'Due today';
    if (daysUntilDue == 1) return 'Due tomorrow';
    return 'Due in $daysUntilDue days';
  }

  BillReminder copyWith({
    int? id,
    String? name,
    double? amount,
    String? category,
    DateTime? dueDate,
    int? reminderDaysBefore,
    String? recurrence,
    bool? isPaid,
    DateTime? paidDate,
    String? notes,
  }) {
    return BillReminder(
      id: id ?? this.id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      dueDate: dueDate ?? this.dueDate,
      reminderDaysBefore: reminderDaysBefore ?? this.reminderDaysBefore,
      recurrence: recurrence ?? this.recurrence,
      isPaid: isPaid ?? this.isPaid,
      paidDate: paidDate ?? this.paidDate,
      notes: notes ?? this.notes,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'amount': amount,
        'category': category,
        'due_date': dueDate.toIso8601String(),
        'reminder_days_before': reminderDaysBefore,
        'recurrence': recurrence,
        'is_paid': isPaid ? 1 : 0,
        'paid_date': paidDate?.toIso8601String(),
        'notes': notes,
      };

  factory BillReminder.fromMap(Map<String, Object?> map) {
    return BillReminder(
      id: map['id'] as int?,
      name: map['name'] as String,
      amount: (map['amount'] as num).toDouble(),
      category: (map['category'] as String?) ?? 'Bills & Utilities',
      dueDate: DateTime.parse(map['due_date'] as String),
      reminderDaysBefore: (map['reminder_days_before'] as int?) ?? 3,
      recurrence: (map['recurrence'] as String?) ?? 'monthly',
      isPaid: (map['is_paid'] as int?) == 1,
      paidDate: map['paid_date'] != null ? DateTime.tryParse(map['paid_date'] as String) : null,
      notes: (map['notes'] as String?) ?? '',
    );
  }
}
