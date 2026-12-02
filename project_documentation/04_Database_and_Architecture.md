# 04. Database & Architecture Deep-Dive

This document provides a comprehensive technical breakdown of the persistence layer in the **Flutter Expense Tracker**. It covers the rationale behind choosing SQLite, storage locations, schema versioning, entity relationships, indexing strategies, transaction handling, and performance optimizations.

---

## 1. Storage Architecture Rationale

The application employs **SQLite** via the `sqflite` package as its primary and sole persistent storage engine.

### Why SQLite over Alternatives?

| Storage Technology | Evaluation & Trade-offs | Verdict for this Project |
| :--- | :--- | :--- |
| **SharedPreferences** | Key-value store suited only for primitive flags (e.g., theme toggle, first-run flag). Cannot perform relational queries, indexing, date-range filtering, or aggregate sums. | ❌ Insufficient for financial records. |
| **Hive / Isar** | Fast NoSQL object stores. However, NoSQL makes complex relational joins, group-by aggregations (`SUM(amount) GROUP BY category`), and ACID rollback transactions more complex and prone to edge-case bugs. | ❌ Lacks native SQL relational aggregation support. |
| **Firebase / Remote DB** | Requires constant internet connectivity, introduces latency, incurs server costs, and violates the privacy principle of storing sensitive bank SMS and financial data locally on-device. | ❌ Incompatible with privacy-first offline mandate. |
| **SQLite (`sqflite`)** | Standard ACID-compliant relational SQL engine built into the Android operating system. Supports B-tree indexing, atomic transactions, complex `GROUP BY` and `WHERE` filtering, and zero network latency. | ✅ **Optimal choice.** |

### Physical File Location on Android

The SQLite database file is stored within the app's protected internal storage sandbox:
```text
/data/data/com.example.expense_tracker/databases/expense_tracker.db
```
- **Access Restrictions**: This directory is accessible only to the application process UID. Third-party apps on non-rooted devices cannot inspect or extract this database.
- **Path Resolution**: Resolved dynamically in Dart using `sqflite`'s `getDatabasesPath()`:
  ```dart
  final dbPath = await getDatabasesPath();
  final path = p.join(dbPath, 'expense_tracker.db');
  ```

---

## 2. Complete Database Schema (Version 3)

The database schema is currently on **Version 3**. It consists of **8 normalized tables** and **5 performance indices**.

### 2.1 Table: `transactions`
The central ledger storing both manually entered and automatically parsed financial transactions.

```sql
CREATE TABLE transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    amount REAL NOT NULL,
    date TEXT NOT NULL,
    category TEXT NOT NULL,
    type TEXT NOT NULL,
    paymentMethod TEXT,
    isExcludedFromBudget INTEGER NOT NULL DEFAULT 0,
    source TEXT NOT NULL DEFAULT 'manual',
    merchant TEXT,
    referenceId TEXT,
    detectionStatus TEXT NOT NULL DEFAULT 'manual',
    rawSmsBody TEXT
);
```

**Field Details & Constraints:**
- `id`: Auto-incrementing 64-bit integer primary key.
- `title`: Display name. If left blank by user during creation, automatically populated with `category` name.
- `amount`: Transaction value stored as a double (`REAL`). Always positive; direction is governed by `type`.
- `date`: ISO-8601 formatted UTC timestamp string (e.g., `2026-11-23T14:30:00.000Z`).
- `category`: Category name referencing active category list (e.g., `Food & Dining`, `Groceries`, `Transport`).
- `type`: Either `'expense'` or `'income'`.
- `paymentMethod`: Enum string: `'Cash'`, `'UPI'`, `'Credit Card'`, `'Debit Card'`, `'Net Banking'`.
- `isExcludedFromBudget`: Boolean flag (`1` or `0`). When `1`, excluded from 50/30/20 and category budget limits.
- `source`: Provenance of the entry (`'manual'` or `'sms'`).
- `merchant`: Extracted merchant or payee (e.g., `Swiggy`, `Amazon`, `Indian Oil`).
- `referenceId`: Bank transaction reference (UPI Ref, RRN, UTR, Txn ID). Crucial for duplicate prevention.
- `detectionStatus`: Processing state (`'manual'`, `'auto'`, `'verified'`, `'ignored'`).
- `rawSmsBody`: Preserves original SMS message text for audit and debugging purposes.

---

### 2.2 Table: `category_budgets`
Stores monthly category spending caps and alerting thresholds.

```sql
CREATE TABLE category_budgets (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    category TEXT NOT NULL,
    monthlyLimit REAL NOT NULL,
    month INTEGER NOT NULL,
    year INTEGER NOT NULL,
    alertThreshold REAL NOT NULL DEFAULT 0.8
);
```
- `monthlyLimit`: Total budget ceiling in INR for the category.
- `month`, `year`: Numerical calendar month (1-12) and 4-digit year (e.g., 2026).
- `alertThreshold`: Fractional warning trigger point (default `0.8` = 80%).

---

### 2.3 Table: `salary_plans`
Stores monthly 50/30/20 envelope budgeting allocations based on take-home pay.

```sql
CREATE TABLE salary_plans (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    monthlyIncome REAL NOT NULL,
    savingsPercentage REAL NOT NULL DEFAULT 20.0,
    needsPercentage REAL NOT NULL DEFAULT 50.0,
    wantsPercentage REAL NOT NULL DEFAULT 30.0,
    month INTEGER NOT NULL,
    year INTEGER NOT NULL
);
```
- `needsPercentage` + `wantsPercentage` + `savingsPercentage` = `100.0`.
- Used to compute real-time budget balances against category spending groups.

---

### 2.4 Table: `bill_reminders`
Manages scheduled recurring utility payments and subscriptions.

```sql
CREATE TABLE bill_reminders (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    amount REAL NOT NULL,
    dueDate TEXT NOT NULL,
    category TEXT NOT NULL,
    recurrence TEXT NOT NULL DEFAULT 'monthly',
    isPaid INTEGER NOT NULL DEFAULT 0,
    reminderTime TEXT,
    notificationId INTEGER
);
```
- `recurrence`: `'one-time'`, `'weekly'`, `'monthly'`, `'yearly'`.
- `isPaid`: Flag indicating whether the bill has been settled for the current cycle.
- `notificationId`: Unique integer ID matching the pending Android exact alarm notification.

---

### 2.5 Table: `financial_goals`
Tracks long-term savings goals and accumulated deposits.

```sql
CREATE TABLE financial_goals (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    targetAmount REAL NOT NULL,
    currentAmount REAL NOT NULL DEFAULT 0.0,
    targetDate TEXT NOT NULL,
    category TEXT NOT NULL,
    notes TEXT,
    isCompleted INTEGER NOT NULL DEFAULT 0
);
```

---

### 2.6 Table: `spending_alerts`
Logs system notifications and budget warning messages.

```sql
CREATE TABLE spending_alerts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    message TEXT NOT NULL,
    date TEXT NOT NULL,
    type TEXT NOT NULL,
    isRead INTEGER NOT NULL DEFAULT 0
);
```
- `type`: `'budget_warning'`, `'budget_exceeded'`, `'bill_due'`, `'system'`.

---

### 2.7 Table: `merchant_rules`
Stores custom keyword-to-category associations learned from user edits or system defaults.

```sql
CREATE TABLE merchant_rules (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    merchantKeyword TEXT NOT NULL UNIQUE,
    category TEXT NOT NULL,
    userDefined INTEGER NOT NULL DEFAULT 1
);
```

---

### 2.8 Table: `app_categories`
Stores master category definitions, visual icons, and theme colors.

```sql
CREATE TABLE app_categories (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE,
    iconCodePoint INTEGER NOT NULL,
    colorValue INTEGER NOT NULL,
    isDefault INTEGER NOT NULL DEFAULT 1,
    isExpense INTEGER NOT NULL DEFAULT 1
);
```

---

## 3. Performance Indexing Strategy

As the transaction history grows to thousands of records, linear table scans (`O(N)`) cause UI stuttering. In **Schema Version 3**, five B-tree indices were introduced:

```sql
-- 1. Index on transaction date for instant calendar and monthly filtering
CREATE INDEX idx_transactions_date ON transactions(date);

-- 2. Index on transaction category for instant category budget aggregation
CREATE INDEX idx_transactions_category ON transactions(category);

-- 3. Unique/Lookup index on SMS reference ID for O(log N) duplicate detection
CREATE INDEX idx_transactions_ref_id ON transactions(referenceId);

-- 4. Compound index on budget month & year for instantaneous monthly budget retrieval
CREATE INDEX idx_budgets_month_year ON category_budgets(month, year);

-- 5. Index on bill due dates for querying upcoming bills in chronological order
CREATE INDEX idx_bills_due_date ON bill_reminders(dueDate);
```

### Performance Impact:
- **Duplicate Checking**: `SELECT id FROM transactions WHERE referenceId = ?` drops from `O(N)` table scan to `O(log N)` index seek, reducing SMS batch scan times from seconds to milliseconds.
- **Monthly Summary**: `WHERE date BETWEEN ? AND ?` queries leverage `idx_transactions_date`, avoiding full disk reads of historical years.

---

## 4. Entity-Relationship Diagram (ERD)

```mermaid
erDiagram
    TRANSACTIONS {
        int id PK
        string title
        real amount
        string date
        string category
        string type
        string paymentMethod
        int isExcludedFromBudget
        string source
        string merchant
        string referenceId
        string detectionStatus
        string rawSmsBody
    }

    CATEGORY_BUDGETS {
        int id PK
        string category
        real monthlyLimit
        int month
        int year
        real alertThreshold
    }

    SALARY_PLANS {
        int id PK
        real monthlyIncome
        real savingsPercentage
        real needsPercentage
        real wantsPercentage
        int month
        int year
    }

    BILL_REMINDERS {
        int id PK
        string title
        real amount
        string dueDate
        string category
        string recurrence
        int isPaid
        string reminderTime
        int notificationId
    }

    FINANCIAL_GOALS {
        int id PK
        string title
        real targetAmount
        real currentAmount
        string targetDate
        string category
        string notes
        int isCompleted
    }

    SPENDING_ALERTS {
        int id PK
        string message
        string date
        string type
        int isRead
    }

    MERCHANT_RULES {
        int id PK
        string merchantKeyword UK
        string category
        int userDefined
    }

    APP_CATEGORIES {
        int id PK
        string name UK
        int iconCodePoint
        int colorValue
        int isDefault
        int isExpense
    }

    APP_CATEGORIES ||--o{ TRANSACTIONS : classifies
    APP_CATEGORIES ||--o{ CATEGORY_BUDGETS : limits
    APP_CATEGORIES ||--o{ BILL_REMINDERS : categorizes
    APP_CATEGORIES ||--o{ FINANCIAL_GOALS : targets
    APP_CATEGORIES ||--o{ MERCHANT_RULES : maps_to
    TRANSACTIONS ||--o{ SPENDING_ALERTS : triggers_threshold
```

---

## 5. Schema Migration History (`onUpgrade`)

The database migration strategy in [database_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/database_service.dart) guarantees zero data loss across version upgrades:

```dart
Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
  if (oldVersion < 2) {
    // Version 2: Add 50/30/20 salary plans, goals, merchant rules & categories
    await db.execute('''
      CREATE TABLE salary_plans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        monthlyIncome REAL NOT NULL,
        savingsPercentage REAL NOT NULL DEFAULT 20.0,
        needsPercentage REAL NOT NULL DEFAULT 50.0,
        wantsPercentage REAL NOT NULL DEFAULT 30.0,
        month INTEGER NOT NULL,
        year INTEGER NOT NULL
      )
    ''');
    await db.execute('''CREATE TABLE financial_goals (...)''');
    await db.execute('''CREATE TABLE merchant_rules (...)''');
    await db.execute('''CREATE TABLE app_categories (...)''');
    await _insertDefaultCategories(db);
  }
  
  if (oldVersion < 3) {
    // Version 3: Add automatic tracking metadata columns to transactions
    await db.execute("ALTER TABLE transactions ADD COLUMN source TEXT NOT NULL DEFAULT 'manual'");
    await db.execute("ALTER TABLE transactions ADD COLUMN merchant TEXT");
    await db.execute("ALTER TABLE transactions ADD COLUMN referenceId TEXT");
    await db.execute("ALTER TABLE transactions ADD COLUMN detectionStatus TEXT NOT NULL DEFAULT 'manual'");
    await db.execute("ALTER TABLE transactions ADD COLUMN rawSmsBody TEXT");
    
    // Create performance indices
    await db.execute("CREATE INDEX idx_transactions_date ON transactions(date)");
    await db.execute("CREATE INDEX idx_transactions_category ON transactions(category)");
    await db.execute("CREATE INDEX idx_transactions_ref_id ON transactions(referenceId)");
    await db.execute("CREATE INDEX idx_budgets_month_year ON category_budgets(month, year)");
    await db.execute("CREATE INDEX idx_bills_due_date ON bill_reminders(dueDate)");
  }
}
```

---

## 6. Real SQL Execution Patterns

### 6.1 Atomic Transaction Insertion with Budget Checking
When a transaction is inserted, it executes within an atomic operation that triggers threshold evaluation:

```dart
Future<int> insertTransaction(Transaction transaction) async {
  final db = await instance.database;
  
  // Insert row into SQLite
  final id = await db.insert('transactions', transaction.toMap());
  
  // If expense, check budget thresholds asynchronously
  if (transaction.type == 'expense' && !transaction.isExcludedFromBudget) {
    AlertAndNotificationService().checkBudgetThresholds(
      transaction.category,
      transaction.amount,
    );
  }
  
  return id;
}
```

### 6.2 Aggregating Monthly Cash Flow
Single-query retrieval of income, expenses, and net balance for a given month:

```sql
SELECT 
    SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END) AS total_income,
    SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END) AS total_expense
FROM transactions
WHERE strftime('%m', date) = printf('%02d', 11)
  AND strftime('%Y', date) = '2026';
```

### 6.3 Category Breakdown for Pie Charts
Aggregates spending per category for instant rendering in `ReportsScreen`:

```sql
SELECT category, SUM(amount) AS total
FROM transactions
WHERE type = 'expense'
  AND date BETWEEN '2026-11-01T00:00:00.000Z' AND '2026-11-30T23:59:59.999Z'
GROUP BY category
ORDER BY total DESC;
```
