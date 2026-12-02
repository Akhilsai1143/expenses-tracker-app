import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/transaction.dart';
import '../models/category_budget.dart';
import '../models/merchant_rule.dart';
import '../models/bill_reminder.dart';
import '../models/financial_goal.dart';
import '../models/salary_plan.dart';
import '../models/spending_alert.dart';
import '../models/month_end_forecast.dart';
import '../models/monthly_savings.dart';
import '../models/app_notification.dart';

class DatabaseService {
  DatabaseService._();

  static final DatabaseService instance = DatabaseService._();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;

    final dbPath = await getDatabasesPath();

    _database = await openDatabase(
      p.join(dbPath, 'expense_tracker.db'),
      version: 5,
      onCreate: (db, version) async {
        await _createTablesV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          try {
            await db.execute("ALTER TABLE transactions ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'");
          } catch (_) {}
          try {
            await db.execute("ALTER TABLE transactions ADD COLUMN merchant TEXT");
          } catch (_) {}
          try {
            await db.execute("ALTER TABLE transactions ADD COLUMN bank_name TEXT");
          } catch (_) {}
          try {
            await db.execute("ALTER TABLE transactions ADD COLUMN reference_id TEXT");
          } catch (_) {}
          try {
            await db.execute("ALTER TABLE transactions ADD COLUMN raw_sms TEXT");
          } catch (_) {}

          await db.execute('''
            CREATE TABLE IF NOT EXISTS category_budgets (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              category TEXT UNIQUE NOT NULL,
              budget_amount REAL NOT NULL
            )
          ''');

          await db.execute('''
            CREATE TABLE IF NOT EXISTS merchant_rules (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              keyword TEXT UNIQUE NOT NULL,
              category TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
        }

        if (oldVersion < 3) {
          await _createV3SpecificTables(db);
        }

        if (oldVersion < 4) {
          await _createV4SpecificTables(db);
        }

        if (oldVersion < 5) {
          await _createV5SpecificTables(db);
        }

        await _createIndexes(db);
      },
    );

    return _database!;
  }

  Future<void> _createTablesV3(Database db) async {
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        date TEXT NOT NULL,
        payment_method TEXT NOT NULL,
        note TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'manual',
        merchant TEXT,
        bank_name TEXT,
        reference_id TEXT,
        raw_sms TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE category_budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT UNIQUE NOT NULL,
        budget_amount REAL NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE merchant_rules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        keyword TEXT UNIQUE NOT NULL,
        category TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await _createV3SpecificTables(db);
    await _createV4SpecificTables(db);
    await _createV5SpecificTables(db);

    await db.insert('settings', {
      'setting_key': 'monthly_budget',
      'setting_value': '25000',
    });

    await db.insert('settings', {
      'setting_key': 'auto_tracking_enabled',
      'setting_value': 'true',
    });

    await db.insert('settings', {
      'setting_key': 'currency_symbol',
      'setting_value': '₹',
    });

    await db.insert('settings', {
      'setting_key': 'spending_alerts_enabled',
      'setting_value': 'true',
    });

    await db.insert('settings', {
      'setting_key': 'bill_reminders_enabled',
      'setting_value': 'true',
    });

    await _createIndexes(db);
  }

  Future<void> _createV3SpecificTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS salary_plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        month INTEGER NOT NULL,
        year INTEGER NOT NULL,
        monthly_salary REAL NOT NULL DEFAULT 0.0,
        additional_income REAL NOT NULL DEFAULT 0.0,
        notes TEXT,
        UNIQUE(month, year)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        amount REAL NOT NULL,
        category TEXT NOT NULL,
        due_date TEXT NOT NULL,
        reminder_days_before INTEGER NOT NULL DEFAULT 3,
        recurrence TEXT NOT NULL DEFAULT 'monthly',
        is_paid INTEGER NOT NULL DEFAULT 0,
        paid_date TEXT,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS financial_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        current_amount REAL NOT NULL DEFAULT 0.0,
        start_date TEXT NOT NULL,
        target_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'in_progress',
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS spending_alerts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        alert_level INTEGER NOT NULL,
        message TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  Future<void> _createV4SpecificTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS monthly_savings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        year INTEGER NOT NULL,
        month INTEGER NOT NULL,
        total_income REAL NOT NULL DEFAULT 0.0,
        total_expense REAL NOT NULL DEFAULT 0.0,
        saved_amount REAL NOT NULL DEFAULT 0.0,
        overspent_amount REAL NOT NULL DEFAULT 0.0,
        status TEXT NOT NULL DEFAULT 'even',
        recorded_at TEXT NOT NULL,
        UNIQUE(year, month)
      )
    ''');
  }

  Future<void> _createV5SpecificTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_notifications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        related_id INTEGER,
        related_type TEXT,
        related_category TEXT,
        dedupe_key TEXT UNIQUE
      )
    ''');
  }

  Future<void> _createIndexes(Database db) async {
    try {
      await db.execute('CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions (date);');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_transactions_type ON transactions (type);');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_transactions_ref ON transactions (reference_id);');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_bills_due ON bills (due_date);');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_salary_date ON salary_plans (year, month);');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_monthly_savings_date ON monthly_savings (year, month);');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_app_notifications_created ON app_notifications (created_at DESC);');
    } catch (_) {}
  }

  // ==================== TRANSACTION CRUD ====================
  Future<int> insertTransaction(MoneyTransaction transaction) async {
    final db = await database;
    return db.insert(
      'transactions',
      transaction.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<bool> isDuplicate(MoneyTransaction t) async {
    final db = await database;

    // 1. Check by reference_id / fingerprint if present
    if (t.referenceId != null && t.referenceId!.trim().isNotEmpty) {
      final rows = await db.query(
        'transactions',
        where: 'reference_id = ?',
        whereArgs: [t.referenceId!.trim()],
        limit: 1,
      );
      if (rows.isNotEmpty) return true;
    }

    // 2. Check by exact raw_sms text if present
    if (t.rawSms != null && t.rawSms!.trim().isNotEmpty) {
      final rows = await db.query(
        'transactions',
        where: 'raw_sms = ?',
        whereArgs: [t.rawSms!.trim()],
        limit: 1,
      );
      if (rows.isNotEmpty) return true;
    }

    // 3. Time window check for identical amount, direction and title/merchant
    final minDate = t.date.subtract(const Duration(hours: 6)).toIso8601String();
    final maxDate = t.date.add(const Duration(hours: 6)).toIso8601String();

    final matches = await db.query(
      'transactions',
      where: 'amount = ? AND type = ? AND date BETWEEN ? AND ?',
      whereArgs: [t.amount, t.type, minDate, maxDate],
    );

    for (final row in matches) {
      final existingTitle = (row['title'] as String?)?.toLowerCase() ?? '';
      final newTitle = t.title.toLowerCase();
      final existingMerchant = (row['merchant'] as String?)?.toLowerCase() ?? '';
      final newMerchant = (t.merchant ?? '').toLowerCase();

      if (existingTitle == newTitle ||
          (newMerchant.isNotEmpty && existingMerchant == newMerchant)) {
        return true;
      }
    }

    return false;
  }

  Future<int?> insertDetectedTransaction(MoneyTransaction transaction) async {
    if (await isDuplicate(transaction)) {
      return null;
    }
    return insertTransaction(transaction);
  }

  Future<int> updateTransaction(MoneyTransaction transaction) async {
    final db = await database;
    return db.update(
      'transactions',
      transaction.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [transaction.id],
    );
  }

  Future<int> deleteTransaction(int id) async {
    final db = await database;
    return db.delete(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<MoneyTransaction>> getTransactions() async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(MoneyTransaction.fromMap).toList();
  }

  Future<List<MoneyTransaction>> getFilteredTransactions({
    String? query,
    String? type,
    String? category,
    String? source,
    String? paymentMethod,
    String? sortBy,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim()}%';
      whereClauses.add(
        '(title LIKE ? OR note LIKE ? OR merchant LIKE ? OR bank_name LIKE ? OR category LIKE ? OR reference_id LIKE ? OR CAST(amount AS TEXT) LIKE ?)',
      );
      whereArgs.addAll([q, q, q, q, q, q, q]);
    }

    if (type != null && type != 'all') {
      whereClauses.add('type = ?');
      whereArgs.add(type);
    }

    if (category != null && category != 'all') {
      whereClauses.add('category = ?');
      whereArgs.add(category);
    }

    if (paymentMethod != null && paymentMethod != 'all') {
      whereClauses.add('payment_method = ?');
      whereArgs.add(paymentMethod);
    }

    if (source != null && source != 'all') {
      if (source == 'auto') {
        whereClauses.add("source != 'manual'");
      } else {
        whereClauses.add('source = ?');
        whereArgs.add(source);
      }
    }

    if (startDate != null) {
      whereClauses.add('date >= ?');
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClauses.add('date <= ?');
      whereArgs.add(endDate.toIso8601String());
    }

    final where = whereClauses.isNotEmpty ? whereClauses.join(' AND ') : null;

    String orderClause = 'date DESC, id DESC';
    if (sortBy == 'amount_desc') {
      orderClause = 'amount DESC, date DESC';
    } else if (sortBy == 'amount_asc') {
      orderClause = 'amount ASC, date DESC';
    } else if (sortBy == 'date_asc') {
      orderClause = 'date ASC, id ASC';
    } else if (sortBy == 'date_desc') {
      orderClause = 'date DESC, id DESC';
    }

    final rows = await db.query(
      'transactions',
      where: where,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: orderClause,
    );

    return rows.map(MoneyTransaction.fromMap).toList();
  }

  // ==================== MONTHLY SUMMARIES & AGGREGATION ====================
  Future<Map<String, double>> getMonthlySummary(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final nextMonthStart = DateTime(year, month + 1, 1).toIso8601String();

    final result = await db.rawQuery('''
      SELECT LOWER(TRIM(type)) as txn_type, SUM(amount) as total 
      FROM transactions 
      WHERE date >= ? AND date < ? 
      GROUP BY LOWER(TRIM(type))
    ''', [start, nextMonthStart]);

    double income = 0;
    double expense = 0;

    for (final row in result) {
      final type = row['txn_type'] as String?;
      final total = (row['total'] as num?)?.toDouble() ?? 0.0;
      if (type == 'income' || type == 'credit') {
        income += total;
      } else if (type == 'expense' || type == 'debit') {
        expense += total;
      }
    }

    return {
      'income': income,
      'expense': expense,
      'balance': income - expense,
    };
  }

  /// Computes cumulative available spending balance across all history:
  /// (All-time Income - All-time Expense) - Total Recorded Monthly Savings.
  /// This accounts for carry-forward balances without double-counting set-aside savings.
  Future<double> getAvailableBalance() async {
    final db = await database;
    final txnResult = await db.rawQuery('''
      SELECT LOWER(TRIM(type)) as txn_type, SUM(amount) as total
      FROM transactions
      GROUP BY LOWER(TRIM(type))
    ''');

    double totalIncome = 0.0;
    double totalExpense = 0.0;
    for (final row in txnResult) {
      final type = row['txn_type'] as String?;
      final total = (row['total'] as num?)?.toDouble() ?? 0.0;
      if (type == 'income' || type == 'credit') {
        totalIncome += total;
      } else if (type == 'expense' || type == 'debit') {
        totalExpense += total;
      }
    }

    final totalSaved = await getTotalAccumulatedSavings();
    return (totalIncome - totalExpense) - totalSaved;
  }

  Future<DateTime?> getEarliestTransactionDate() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT MIN(date) as min_date FROM transactions');
    if (rows.isEmpty) return null;
    final raw = rows.first['min_date'] as String?;
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  // ==================== MONTHLY SAVINGS LEDGER ====================
  Future<MonthlySavings?> getMonthlySavingsForMonth(int year, int month) async {
    final db = await database;
    final rows = await db.query(
      'monthly_savings',
      where: 'year = ? AND month = ?',
      whereArgs: [year, month],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MonthlySavings.fromMap(rows.first);
  }

  Future<List<MonthlySavings>> getAllMonthlySavings() async {
    final db = await database;
    final rows = await db.query(
      'monthly_savings',
      orderBy: 'year DESC, month DESC',
    );
    return rows.map(MonthlySavings.fromMap).toList();
  }

  Future<double> getTotalAccumulatedSavings() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT SUM(saved_amount) as total FROM monthly_savings',
    );
    if (rows.isEmpty) return 0.0;
    return (rows.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  /// Inserts a monthly savings record only if no record exists for (year, month).
  /// Returns true if inserted, false if already present (idempotent).
  Future<bool> insertMonthlySavingsIfAbsent(MonthlySavings savings) async {
    final db = await database;
    final map = savings.toMap()..remove('id');
    final id = await db.insert(
      'monthly_savings',
      map,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id > 0;
  }

  Future<Map<String, double>> getCategorySpending(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final nextMonthStart = DateTime(year, month + 1, 1).toIso8601String();

    final result = await db.rawQuery('''
      SELECT category, SUM(amount) as total 
      FROM transactions 
      WHERE LOWER(TRIM(type)) IN ('expense', 'debit') AND date >= ? AND date < ? 
      GROUP BY category
      ORDER BY total DESC
    ''', [start, nextMonthStart]);

    final map = <String, double>{};
    for (final row in result) {
      final cat = row['category'] as String;
      final total = (row['total'] as num?)?.toDouble() ?? 0.0;
      map[cat] = total;
    }
    return map;
  }

  // ==================== PAYMENT METHOD SPENDING & METRICS ====================
  Future<Map<String, double>> getPaymentMethodSpending(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final nextMonthStart = DateTime(year, month + 1, 1).toIso8601String();

    final result = await db.rawQuery('''
      SELECT payment_method, SUM(amount) as total 
      FROM transactions 
      WHERE LOWER(TRIM(type)) IN ('expense', 'debit') AND date >= ? AND date < ? 
      GROUP BY payment_method
      ORDER BY total DESC
    ''', [start, nextMonthStart]);

    final map = <String, double>{};
    for (final row in result) {
      final method = (row['payment_method'] as String?)?.trim();
      final displayMethod = (method == null || method.isEmpty) ? 'Other' : method;
      final total = (row['total'] as num?)?.toDouble() ?? 0.0;
      map[displayMethod] = (map[displayMethod] ?? 0.0) + total;
    }
    return map;
  }

  // ==================== DAILY & WEEKLY SPENDING AVERAGES ====================
  Future<Map<String, double>> getSpendingAverages(int year, int month) async {
    final summary = await getMonthlySummary(year, month);
    final totalExpense = summary['expense'] ?? 0.0;
    final totalIncome = summary['income'] ?? 0.0;

    final now = DateTime.now();
    int daysElapsed;
    if (now.year == year && now.month == month) {
      daysElapsed = now.day;
    } else {
      daysElapsed = DateTime(year, month + 1, 0).day;
    }
    if (daysElapsed < 1) daysElapsed = 1;

    final dailyAvg = totalExpense / daysElapsed;
    final weeklyAvg = dailyAvg * 7;
    final savingsRate = totalIncome > 0
        ? (((totalIncome - totalExpense) / totalIncome) * 100).clamp(0.0, 100.0)
        : 0.0;

    return {
      'daily_average': dailyAvg,
      'weekly_average': weeklyAvg,
      'total_expense': totalExpense,
      'savings_rate': savingsRate,
      'days_counted': daysElapsed.toDouble(),
    };
  }

  // ==================== CATEGORY COMPARISON (MONTH OVER MONTH) ====================
  Future<List<Map<String, dynamic>>> getCategorySpendingComparison(int year, int month) async {
    final currentSpending = await getCategorySpending(year, month);
    final prevDate = DateTime(year, month - 1);
    final prevSpending = await getCategorySpending(prevDate.year, prevDate.month);

    final allCategories = {...currentSpending.keys, ...prevSpending.keys};
    final comparison = <Map<String, dynamic>>[];

    for (final cat in allCategories) {
      final current = currentSpending[cat] ?? 0.0;
      final prev = prevSpending[cat] ?? 0.0;
      double diffPercent = 0.0;
      if (prev > 0) {
        diffPercent = ((current - prev) / prev) * 100;
      } else if (current > 0) {
        diffPercent = 100.0;
      }

      comparison.add({
        'category': cat,
        'current_amount': current,
        'previous_amount': prev,
        'difference_amount': current - prev,
        'percentage_change': diffPercent,
        'is_increased': current > prev,
      });
    }

    comparison.sort((a, b) => (b['current_amount'] as double).compareTo(a['current_amount'] as double));
    return comparison;
  }

  // ==================== DAILY TRANSACTION TOTALS (CALENDAR) ====================
  Future<Map<int, Map<String, dynamic>>> getDailyTransactionTotals(int year, int month) async {
    final db = await database;
    final start = DateTime(year, month, 1).toIso8601String();
    final end = DateTime(year, month + 1, 0, 23, 59, 59).toIso8601String();

    final rows = await db.rawQuery('''
      SELECT date, amount, type 
      FROM transactions 
      WHERE date >= ? AND date <= ?
      ORDER BY date ASC
    ''', [start, end]);

    final map = <int, Map<String, dynamic>>{};
    for (final row in rows) {
      final dt = DateTime.tryParse(row['date'] as String);
      if (dt == null) continue;
      final day = dt.day;
      final amt = (row['amount'] as num?)?.toDouble() ?? 0.0;
      final type = (row['type'] as String?)?.toLowerCase() ?? 'expense';

      map.putIfAbsent(day, () => {
        'income': 0.0,
        'expense': 0.0,
        'count': 0,
      });

      if (type == 'income') {
        map[day]!['income'] = (map[day]!['income'] as double) + amt;
      } else {
        map[day]!['expense'] = (map[day]!['expense'] as double) + amt;
      }
      map[day]!['count'] = (map[day]!['count'] as int) + 1;
    }

    return map;
  }

  // ==================== OVERALL BUDGET & CATEGORY BUDGETS ====================
  Future<double> getMonthlyBudget() async {
    final db = await database;
    final rows = await db.query(
      'settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: ['monthly_budget'],
      limit: 1,
    );

    if (rows.isEmpty) return 25000;
    return double.tryParse(rows.first['setting_value'] as String) ?? 25000;
  }

  Future<void> setMonthlyBudget(double amount) async {
    final db = await database;
    await db.insert(
      'settings',
      {
        'setting_key': 'monthly_budget',
        'setting_value': amount.toString(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<CategoryBudget>> getCategoryBudgets() async {
    final db = await database;
    final rows = await db.query('category_budgets', orderBy: 'category ASC');
    return rows.map(CategoryBudget.fromMap).toList();
  }

  Future<void> setCategoryBudget(String category, double amount) async {
    final db = await database;
    await db.insert(
      'category_budgets',
      {
        'category': category,
        'budget_amount': amount,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCategoryBudget(String category) async {
    final db = await database;
    await db.delete(
      'category_budgets',
      where: 'category = ?',
      whereArgs: [category],
    );
  }

  Future<double> getTotalAllocatedCategoryBudget() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT SUM(budget_amount) as total FROM category_budgets');
    if (rows.isEmpty) return 0.0;
    return (rows.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  // ==================== SALARY & MONTHLY INCOME PLANNING ====================
  Future<SalaryPlan> getSalaryPlan(int year, int month) async {
    final db = await database;
    final rows = await db.query(
      'salary_plans',
      where: 'year = ? AND month = ?',
      whereArgs: [year, month],
      limit: 1,
    );

    if (rows.isNotEmpty) {
      return SalaryPlan.fromMap(rows.first);
    }

    // Default to the overall monthly budget setting as salary baseline
    final baseBudget = await getMonthlyBudget();
    return SalaryPlan(
      month: month,
      year: year,
      monthlySalary: baseBudget,
      additionalIncome: 0.0,
      notes: '',
    );
  }

  Future<void> setSalaryPlan(SalaryPlan plan) async {
    final db = await database;
    await db.insert(
      'salary_plans',
      plan.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>> getSalaryPlanningSummary(int year, int month) async {
    final plan = await getSalaryPlan(year, month);
    final totalAllocated = await getTotalAllocatedCategoryBudget();
    final summary = await getMonthlySummary(year, month);
    final totalIncome = plan.totalIncome;
    final unallocated = (totalIncome - totalAllocated).clamp(0.0, double.infinity);

    return {
      'salary_plan': plan,
      'total_income': totalIncome,
      'monthly_salary': plan.monthlySalary,
      'additional_income': plan.additionalIncome,
      'total_allocated': totalAllocated,
      'unallocated': unallocated,
      'total_spent': summary['expense'] ?? 0.0,
      'remaining_budget': (totalIncome - (summary['expense'] ?? 0.0)),
    };
  }

  Future<MonthEndForecast> getMonthEndForecast(int year, int month) async {
    final summary = await getSalaryPlanningSummary(year, month);
    final totalIncome = (summary['total_income'] as num?)?.toDouble() ?? 0.0;
    final totalSpent = (summary['total_spent'] as num?)?.toDouble() ?? 0.0;

    return MonthEndForecast.calculate(
      year: year,
      month: month,
      currentExpenses: totalSpent,
      plannedIncome: totalIncome,
    );
  }

  // ==================== BILLS & REMINDERS ====================
  Future<int> insertBill(BillReminder bill) async {
    final db = await database;
    return db.insert(
      'bills',
      bill.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateBill(BillReminder bill) async {
    final db = await database;
    return db.update(
      'bills',
      bill.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [bill.id],
    );
  }

  Future<int> deleteBill(int id) async {
    final db = await database;
    return db.delete('bills', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<BillReminder>> getBills({bool? isPaid}) async {
    final db = await database;
    final where = isPaid != null ? 'is_paid = ?' : null;
    final whereArgs = isPaid != null ? [isPaid ? 1 : 0] : null;

    final rows = await db.query(
      'bills',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'due_date ASC, id ASC',
    );
    return rows.map(BillReminder.fromMap).toList();
  }

  Future<List<BillReminder>> getUpcomingBills({int days = 7}) async {
    final all = await getBills(isPaid: false);
    return all.where((b) => !b.isOverdue && b.daysUntilDue <= days).toList();
  }

  Future<List<BillReminder>> getOverdueBills() async {
    final all = await getBills(isPaid: false);
    return all.where((b) => b.isOverdue).toList();
  }

  Future<void> markBillPaid(int billId, {bool createTransaction = true}) async {
    final db = await database;
    final rows = await db.query('bills', where: 'id = ?', whereArgs: [billId], limit: 1);
    if (rows.isEmpty) return;

    final bill = BillReminder.fromMap(rows.first);
    final now = DateTime.now();

    await db.update(
      'bills',
      {
        'is_paid': 1,
        'paid_date': now.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [billId],
    );

    if (createTransaction) {
      final txn = MoneyTransaction(
        title: bill.name,
        category: bill.category,
        amount: bill.amount,
        type: 'expense',
        date: now,
        paymentMethod: 'UPI',
        note: 'Bill payment: ${bill.name}',
        source: 'manual',
      );
      await insertTransaction(txn);
    }
  }

  // ==================== FINANCIAL GOALS ====================
  Future<int> insertGoal(FinancialGoal goal) async {
    final db = await database;
    return db.insert(
      'financial_goals',
      goal.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateGoal(FinancialGoal goal) async {
    final db = await database;
    return db.update(
      'financial_goals',
      goal.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [goal.id],
    );
  }

  Future<int> deleteGoal(int id) async {
    final db = await database;
    return db.delete('financial_goals', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<FinancialGoal>> getGoals() async {
    final db = await database;
    final rows = await db.query('financial_goals', orderBy: 'target_date ASC, id ASC');
    return rows.map(FinancialGoal.fromMap).toList();
  }

  Future<void> contributeToGoal(int id, double amount) async {
    final db = await database;
    final rows = await db.query('financial_goals', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;

    final goal = FinancialGoal.fromMap(rows.first);
    final newAmount = goal.currentAmount + amount;
    final status = newAmount >= goal.targetAmount ? 'completed' : goal.status;

    await db.update(
      'financial_goals',
      {
        'current_amount': newAmount,
        'status': status,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ==================== SPENDING ALERTS & HISTORY ====================
  Future<int> insertAlert(SpendingAlert alert) async {
    final db = await database;
    return db.insert(
      'spending_alerts',
      alert.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SpendingAlert>> getRecentAlerts({int limit = 5}) async {
    final db = await database;
    final rows = await db.query(
      'spending_alerts',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(SpendingAlert.fromMap).toList();
  }

  Future<bool> hasRecentAlertForCategory(String category, int level, {Duration window = const Duration(hours: 24)}) async {
    final db = await database;
    final since = DateTime.now().subtract(window).toIso8601String();
    final rows = await db.query(
      'spending_alerts',
      where: 'category = ? AND alert_level = ? AND created_at >= ?',
      whereArgs: [category, level, since],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> markAlertsAsRead() async {
    final db = await database;
    await db.update('spending_alerts', {'is_read': 1});
  }

  Future<List<SpendingAlert>> getAllAlerts() async {
    final db = await database;
    final rows = await db.query(
      'spending_alerts',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(SpendingAlert.fromMap).toList();
  }

  Future<int> getUnreadAlertCount() async {
    return getUnreadNotificationCount();
  }

  Future<void> clearAlerts() async {
    final db = await database;
    await db.delete('spending_alerts');
    await db.delete('app_notifications');
  }

  // ==================== SMART NOTIFICATION CENTER ====================
  Future<int?> insertNotificationIfAbsent(AppNotification notification) async {
    final db = await database;
    final map = notification.toMap()..remove('id');
    final id = await db.insert(
      'app_notifications',
      map,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id > 0 ? id : null;
  }

  Future<List<AppNotification>> getAppNotifications({int? limit}) async {
    final db = await database;
    final rows = await db.query(
      'app_notifications',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(AppNotification.fromMap).toList();
  }

  Future<int> getUnreadNotificationCount() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM app_notifications WHERE is_read = 0',
    );
    if (rows.isEmpty) return 0;
    return (rows.first['cnt'] as num?)?.toInt() ?? 0;
  }

  Future<void> markNotificationAsRead(int id) async {
    final db = await database;
    await db.update(
      'app_notifications',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markAllNotificationsAsRead() async {
    final db = await database;
    await db.update('app_notifications', {'is_read': 1});
    await db.update('spending_alerts', {'is_read': 1});
  }

  Future<void> clearAppNotifications() async {
    final db = await database;
    await db.delete('app_notifications');
  }

  Future<MoneyTransaction?> getTransactionById(int id) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MoneyTransaction.fromMap(rows.first);
  }

  Future<List<double>> getCategoryExpenseAmounts(
    String category, {
    int? excludeTransactionId,
  }) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      columns: ['amount'],
      where: excludeTransactionId != null
          ? "LOWER(type) = 'expense' AND category = ? AND id != ?"
          : "LOWER(type) = 'expense' AND category = ?",
      whereArgs: excludeTransactionId != null
          ? [category, excludeTransactionId]
          : [category],
    );
    return rows
        .map((r) => (r['amount'] as num?)?.toDouble() ?? 0.0)
        .where((a) => a > 0)
        .toList();
  }

  // ==================== SMART FINANCIAL INSIGHTS GENERATOR ====================
  Future<List<String>> getSmartInsights(
    int year,
    int month, {
    List<BillReminder>? overdueBillsCache,
    List<BillReminder>? upcomingBillsCache,
    Map<String, double>? currentSpendingCache,
    List<CategoryBudget>? categoryBudgetsCache,
    List<FinancialGoal>? goalsCache,
    MonthEndForecast? forecastCache,
  }) async {
    final insights = <String>[];

    // 1. Check upcoming/overdue bills
    final overdueBills = overdueBillsCache ?? await getOverdueBills();
    if (overdueBills.isNotEmpty) {
      insights.add('⚠️ Your ${overdueBills.first.name} bill (₹${overdueBills.first.amount.toStringAsFixed(0)}) is overdue.');
    } else {
      final upcoming = upcomingBillsCache ?? await getUpcomingBills(days: 3);
      if (upcoming.isNotEmpty) {
        final b = upcoming.first;
        insights.add('📅 ${b.name} (₹${b.amount.toStringAsFixed(0)}) is due in ${b.daysUntilDue == 0 ? 'today' : '${b.daysUntilDue} days'}.');
      }
    }

    // 2. Spending comparison with previous month
    final prevMonthDate = DateTime(year, month - 1);
    final currentSpending = currentSpendingCache ?? await getCategorySpending(year, month);
    final prevSpending = await getCategorySpending(prevMonthDate.year, prevMonthDate.month);

    final currentTotal = currentSpending.values.fold<double>(0, (s, a) => s + a);
    final prevTotal = prevSpending.values.fold<double>(0, (s, a) => s + a);

    if (prevTotal > 0 && currentTotal > 0) {
      final diffPct = ((currentTotal - prevTotal) / prevTotal * 100).round();
      if (diffPct > 15) {
        insights.add('📈 Overall spending is $diffPct% higher than last month.');
      } else if (diffPct < -10) {
        insights.add('📉 Great job! Spending is down ${diffPct.abs()}% compared with last month.');
      }
    }

    // 3. Month-end spending velocity & forecast
    final forecast = forecastCache ?? await getMonthEndForecast(year, month);
    if (forecast.plannedIncome > 0 && forecast.daysRemaining > 0 && forecast.daysElapsed >= 3) {
      if (forecast.isOverspendingProjected) {
        final over = (forecast.projectedTotalExpense - forecast.plannedIncome).round();
        insights.add('🔮 Spending Forecast: At your current velocity (₹${forecast.averageDailySpend.round()}/day), you may exceed your planned budget by ₹$over. Safe pace: ₹${forecast.safeDailyPace.round()}/day.');
      } else {
        final surplus = forecast.projectedSavingsOrOverspend.round();
        insights.add('🔮 Month-End Forecast: On track to finish with ₹$surplus surplus! Recommended daily pace: up to ₹${forecast.safeDailyPace.round()}/day.');
      }
    }

    // 4. Top category insight
    if (currentSpending.isNotEmpty) {
      final top = currentSpending.entries.first;
      insights.add('🏆 ${top.key} is your top expense category this month (₹${top.value.toStringAsFixed(0)}).');
    }

    // 5. Budget remaining insight
    final categoryBudgets = categoryBudgetsCache ?? await getCategoryBudgets();
    for (final b in categoryBudgets) {
      final spent = currentSpending[b.category] ?? 0.0;
      final rem = b.budgetAmount - spent;
      if (spent >= b.budgetAmount) {
        insights.add('🚨 You have exceeded your ${b.category} budget by ₹${(spent - b.budgetAmount).toStringAsFixed(0)}.');
        break;
      } else if (rem > 0 && b.budgetAmount > 0 && spent / b.budgetAmount >= 0.75) {
        insights.add('💡 You have ₹${rem.toStringAsFixed(0)} remaining in your ${b.category} budget.');
        break;
      }
    }

    // 6. Goal progress insight
    final goals = goalsCache ?? await getGoals();
    final activeGoals = goals.where((g) => !g.isAchieved && g.status == 'in_progress').toList();
    if (activeGoals.isNotEmpty) {
      final g = activeGoals.first;
      final pct = (g.progressRatio * 100).round();
      insights.add('🎯 Savings Goal: "${g.name}" is $pct% completed (₹${g.remainingAmount.toStringAsFixed(0)} left).');
    }

    // Fallback if no specific insights yet
    if (insights.isEmpty) {
      insights.add('✨ Keep adding your transactions to receive personalized financial insights.');
    }

    return insights;
  }

  // ==================== MERCHANT RULES ====================
  Future<List<MerchantRule>> getMerchantRules() async {
    final db = await database;
    final rows = await db.query('merchant_rules', orderBy: 'created_at DESC');
    return rows.map(MerchantRule.fromMap).toList();
  }

  Future<void> learnMerchantRule(String keyword, String category) async {
    if (keyword.trim().isEmpty) return;
    final db = await database;
    await db.insert(
      'merchant_rules',
      {
        'keyword': keyword.toLowerCase().trim(),
        'category': category,
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ==================== GENERIC SETTINGS ====================
  Future<String> getSetting(String key, String defaultValue) async {
    final db = await database;
    final rows = await db.query(
      'settings',
      where: 'setting_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return defaultValue;
    return rows.first['setting_value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'settings',
      {
        'setting_key': key,
        'setting_value': value,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ==================== CLEAR DATA ====================
  Future<void> clearAllData() async {
    final db = await database;
    await db.delete('transactions');
    await db.delete('category_budgets');
    await db.delete('merchant_rules');
    await db.delete('bills');
    await db.delete('financial_goals');
    await db.delete('salary_plans');
    await db.delete('spending_alerts');
    await db.delete('monthly_savings');
    await db.delete('app_notifications');
  }

  // ==================== FULL DATABASE BACKUP & RESTORE ====================
  Future<Map<String, dynamic>> exportAllData() async {
    final db = await database;

    final txns = await db.query('transactions', orderBy: 'date DESC, id DESC');
    final budgets = await db.query('category_budgets', orderBy: 'category ASC');
    final rules = await db.query('merchant_rules', orderBy: 'keyword ASC');
    final bills = await db.query('bills', orderBy: 'due_date ASC, id ASC');
    final goals = await db.query('financial_goals', orderBy: 'target_date ASC, id ASC');
    final salary = await db.query('salary_plans', orderBy: 'year DESC, month DESC');
    final alerts = await db.query('spending_alerts', orderBy: 'created_at DESC, id DESC');
    final monthlySavings = await db.query('monthly_savings', orderBy: 'year DESC, month DESC');
    final appNotifications = await db.query('app_notifications', orderBy: 'created_at DESC, id DESC');
    final settingsRows = await db.query('settings');

    final settingsMap = <String, String>{};
    for (final row in settingsRows) {
      settingsMap[row['setting_key'] as String] = row['setting_value'] as String;
    }

    return {
      'app': 'ExpenseTracker',
      'schema_version': 5,
      'exported_at': DateTime.now().toIso8601String(),
      'counts': {
        'transactions': txns.length,
        'category_budgets': budgets.length,
        'merchant_rules': rules.length,
        'bills': bills.length,
        'financial_goals': goals.length,
        'salary_plans': salary.length,
        'spending_alerts': alerts.length,
        'monthly_savings': monthlySavings.length,
        'app_notifications': appNotifications.length,
      },
      'settings': settingsMap,
      'transactions': txns,
      'category_budgets': budgets,
      'merchant_rules': rules,
      'bills': bills,
      'financial_goals': goals,
      'salary_plans': salary,
      'spending_alerts': alerts,
      'monthly_savings': monthlySavings,
      'app_notifications': appNotifications,
    };
  }

  Future<Map<String, int>> restoreAllData(Map<String, dynamic> data, {bool replaceExisting = true}) async {
    final db = await database;

    return await db.transaction<Map<String, int>>((txn) async {
      if (replaceExisting) {
        await txn.delete('transactions');
        await txn.delete('category_budgets');
        await txn.delete('merchant_rules');
        await txn.delete('bills');
        await txn.delete('financial_goals');
        await txn.delete('salary_plans');
        await txn.delete('spending_alerts');
        await txn.delete('monthly_savings');
        await txn.delete('app_notifications');
      }

      int txnCount = 0;
      int budgetCount = 0;
      int ruleCount = 0;
      int billCount = 0;
      int goalCount = 0;
      int salaryCount = 0;
      int alertCount = 0;

      // Restore settings
      if (data['settings'] is Map) {
        final settings = data['settings'] as Map;
        for (final entry in settings.entries) {
          final key = entry.key.toString().trim();
          if (key.isEmpty || key.length > 64) continue;
          await txn.insert(
            'settings',
            {'setting_key': key, 'setting_value': entry.value.toString()},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      } else if (data['monthly_budget'] != null) {
        final budgetVal = double.tryParse(data['monthly_budget'].toString());
        if (budgetVal != null && budgetVal.isFinite && budgetVal >= 0) {
          await txn.insert(
            'settings',
            {'setting_key': 'monthly_budget', 'setting_value': budgetVal.toString()},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // Restore transactions (whitelisted columns & validated values)
      if (data['transactions'] is List) {
        final list = data['transactions'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'title', 'category', 'amount', 'type', 'date',
              'payment_method', 'note', 'source', 'merchant', 'bank_name',
              'reference_id', 'raw_sms',
            });
            final amt = (row['amount'] as num?)?.toDouble();
            final type = (row['type'] as String?)?.toLowerCase();
            if (amt == null || !amt.isFinite || amt < 0) continue;
            if (type != 'income' && type != 'expense') continue;
            row['amount'] = amt;
            row['type'] = type;
            row['title'] = (row['title'] ?? '').toString();
            row['category'] = (row['category'] ?? 'Other Expenses').toString();
            row['date'] = (row['date'] ?? DateTime.now().toIso8601String()).toString();
            row['payment_method'] = (row['payment_method'] ?? 'UPI').toString();
            row['note'] = (row['note'] ?? '').toString();
            row['source'] = (row['source'] ?? 'manual').toString();
            await txn.insert('transactions', row, conflictAlgorithm: ConflictAlgorithm.replace);
            txnCount++;
          }
        }
      }

      // Restore category_budgets
      if (data['category_budgets'] is List) {
        final list = data['category_budgets'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {'id', 'category', 'budget_amount'});
            final amt = (row['budget_amount'] as num?)?.toDouble();
            final cat = row['category']?.toString().trim() ?? '';
            if (cat.isEmpty || amt == null || !amt.isFinite || amt < 0) continue;
            row['category'] = cat;
            row['budget_amount'] = amt;
            await txn.insert('category_budgets', row, conflictAlgorithm: ConflictAlgorithm.replace);
            budgetCount++;
          }
        }
      }

      // Restore merchant_rules
      if (data['merchant_rules'] is List) {
        final list = data['merchant_rules'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {'id', 'keyword', 'category', 'created_at'});
            final kw = row['keyword']?.toString().trim().toLowerCase() ?? '';
            final cat = row['category']?.toString().trim() ?? '';
            if (kw.isEmpty || cat.isEmpty) continue;
            row['keyword'] = kw;
            row['category'] = cat;
            row['created_at'] = (row['created_at'] ?? DateTime.now().toIso8601String()).toString();
            await txn.insert('merchant_rules', row, conflictAlgorithm: ConflictAlgorithm.replace);
            ruleCount++;
          }
        }
      }

      // Restore bills
      if (data['bills'] is List) {
        final list = data['bills'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'name', 'amount', 'category', 'due_date',
              'reminder_days_before', 'recurrence', 'is_paid', 'paid_date', 'notes',
            });
            final amt = (row['amount'] as num?)?.toDouble();
            final name = row['name']?.toString().trim() ?? '';
            if (name.isEmpty || amt == null || !amt.isFinite || amt < 0) continue;
            row['name'] = name;
            row['amount'] = amt;
            row['category'] = (row['category'] ?? 'Bills & Utilities').toString();
            row['due_date'] = (row['due_date'] ?? DateTime.now().toIso8601String()).toString();
            await txn.insert('bills', row, conflictAlgorithm: ConflictAlgorithm.replace);
            billCount++;
          }
        }
      }

      // Restore financial_goals
      if (data['financial_goals'] is List) {
        final list = data['financial_goals'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'name', 'target_amount', 'current_amount',
              'start_date', 'target_date', 'status', 'notes',
            });
            final target = (row['target_amount'] as num?)?.toDouble();
            final current = (row['current_amount'] as num?)?.toDouble() ?? 0.0;
            final name = row['name']?.toString().trim() ?? '';
            if (name.isEmpty || target == null || !target.isFinite || target <= 0) continue;
            row['name'] = name;
            row['target_amount'] = target;
            row['current_amount'] = (current.isFinite && current >= 0) ? current : 0.0;
            row['start_date'] = (row['start_date'] ?? DateTime.now().toIso8601String()).toString();
            row['target_date'] = (row['target_date'] ?? DateTime.now().toIso8601String()).toString();
            await txn.insert('financial_goals', row, conflictAlgorithm: ConflictAlgorithm.replace);
            goalCount++;
          }
        }
      }

      // Restore salary_plans
      if (data['salary_plans'] is List) {
        final list = data['salary_plans'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'month', 'year', 'monthly_salary', 'additional_income', 'notes',
            });
            final month = (row['month'] as num?)?.toInt();
            final year = (row['year'] as num?)?.toInt();
            final salary = (row['monthly_salary'] as num?)?.toDouble() ?? 0.0;
            final add = (row['additional_income'] as num?)?.toDouble() ?? 0.0;
            if (month == null || month < 1 || month > 12 || year == null || year < 2000) continue;
            if (!salary.isFinite || salary < 0 || !add.isFinite || add < 0) continue;
            row['month'] = month;
            row['year'] = year;
            row['monthly_salary'] = salary;
            row['additional_income'] = add;
            await txn.insert('salary_plans', row, conflictAlgorithm: ConflictAlgorithm.replace);
            salaryCount++;
          }
        }
      }

      // Restore spending_alerts
      if (data['spending_alerts'] is List) {
        final list = data['spending_alerts'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'category', 'alert_level', 'message', 'created_at', 'is_read',
            });
            if (row['message'] == null || row['category'] == null) continue;
            await txn.insert('spending_alerts', row, conflictAlgorithm: ConflictAlgorithm.replace);
            alertCount++;
          }
        }
      }

      // Restore monthly_savings
      int savingsCount = 0;
      if (data['monthly_savings'] is List) {
        final list = data['monthly_savings'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'year', 'month', 'total_income', 'total_expense',
              'saved_amount', 'overspent_amount', 'status', 'recorded_at',
            });
            final month = (row['month'] as num?)?.toInt();
            final year = (row['year'] as num?)?.toInt();
            final inc = (row['total_income'] as num?)?.toDouble() ?? 0.0;
            final exp = (row['total_expense'] as num?)?.toDouble() ?? 0.0;
            final saved = (row['saved_amount'] as num?)?.toDouble() ?? 0.0;
            final overspent = (row['overspent_amount'] as num?)?.toDouble() ?? 0.0;
            if (month == null || month < 1 || month > 12 || year == null || year < 2000) continue;
            if (!inc.isFinite || inc < 0 || !exp.isFinite || exp < 0) continue;
            if (!saved.isFinite || saved < 0 || !overspent.isFinite || overspent < 0) continue;
            row['month'] = month;
            row['year'] = year;
            row['total_income'] = inc;
            row['total_expense'] = exp;
            row['saved_amount'] = saved;
            row['overspent_amount'] = overspent;
            row['status'] = (row['status'] ?? 'even').toString();
            row['recorded_at'] = (row['recorded_at'] ?? DateTime.now().toIso8601String()).toString();
            await txn.insert('monthly_savings', row, conflictAlgorithm: ConflictAlgorithm.replace);
            savingsCount++;
          }
        }
      }

      // Restore app_notifications
      int notificationCount = 0;
      if (data['app_notifications'] is List) {
        final list = data['app_notifications'] as List;
        for (final item in list) {
          if (item is Map) {
            final row = _sanitizeRow(item, const {
              'id', 'title', 'message', 'type', 'created_at',
              'is_read', 'related_id', 'related_type', 'related_category', 'dedupe_key',
            });
            final title = row['title']?.toString().trim() ?? '';
            final message = row['message']?.toString().trim() ?? '';
            final type = row['type']?.toString().trim() ?? '';
            if (title.isEmpty || message.isEmpty || type.isEmpty) continue;
            row['title'] = title;
            row['message'] = message;
            row['type'] = type;
            row['created_at'] = (row['created_at'] ?? DateTime.now().toIso8601String()).toString();
            row['is_read'] = (row['is_read'] == 1 || row['is_read'] == true) ? 1 : 0;
            await txn.insert('app_notifications', row, conflictAlgorithm: ConflictAlgorithm.ignore);
            notificationCount++;
          }
        }
      }

      return {
        'transactions': txnCount,
        'category_budgets': budgetCount,
        'merchant_rules': ruleCount,
        'bills': billCount,
        'financial_goals': goalCount,
        'salary_plans': salaryCount,
        'spending_alerts': alertCount,
        'monthly_savings': savingsCount,
        'app_notifications': notificationCount,
      };
    });
  }

  Map<String, Object?> _sanitizeRow(Map raw, Set<String> allowedColumns) {
    final sanitized = <String, Object?>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      if (allowedColumns.contains(key)) {
        sanitized[key] = entry.value;
      }
    }
    return sanitized;
  }
}
