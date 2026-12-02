# 03. Folder Structure & Codebase Explanation

This document provides a complete, granular architectural map of the **Flutter Expense Tracker** project codebase. It explains every directory, every primary source file, key class implementations, state management paradigms, and design patterns used throughout the application.

---

## 1. Complete Project Directory Tree

Below is the directory structure of the repository:

```text
expense_tracker/
├── android/                                    # Android native host project
│   ├── app/
│   │   ├── build.gradle.kts                   # App-level build script (Java 17, desugaring, targetSdk 35)
│   │   └── src/
│   │       └── main/
│   │           ├── AndroidManifest.xml        # Permissions: SMS, Notifications, Boot Completed, Exact Alarms
│   │           ├── kotlin/com/example/expense_tracker/
│   │           │   └── MainActivity.kt        # Custom Kotlin FlutterActivity with SAF MethodChannel
│   │           └── res/                       # App icons, notification drawables, styles
│   ├── build.gradle.kts                       # Root project build configuration
│   └── settings.gradle.kts                    # Gradle plugin portal & repository declarations
├── assets/
│   └── icons/                                 # Static vector & raster icons
├── lib/                                       # Dart source code (Application logic)
│   ├── main.dart                              # Application entrypoint & initialization
│   ├── models/                                # Data transfer objects & entity models
│   │   ├── app_category.dart                  # Category model (id, name, icon, color, isDefault)
│   │   ├── bill_reminder.dart                 # Recurring bill reminder model (due dates, recurrence)
│   │   ├── category_budget.dart               # Monthly budget limit per category with thresholds
│   │   ├── financial_goal.dart                # Savings goal tracker (target, current, deadlines)
│   │   ├── merchant_rule.dart                 # Learned merchant-to-category mapping rule
│   │   ├── salary_plan.dart                   # 50/30/20 envelope budgeting distribution model
│   │   ├── spending_alert.dart                # Notification/alert log entity
│   │   └── transaction.dart                   # Master financial transaction entity model
│   ├── screens/                               # UI presentation layer (Screens & tabs)
│   │   ├── bills_screen.dart                  # Bills management, recurrence, and marked-paid toggles
│   │   ├── budget_screen.dart                 # 50/30/20 salary envelope planning & category budgets
│   │   ├── dashboard_tab.dart                 # Financial overview, balance card, recent transactions
│   │   ├── financial_calendar_screen.dart     # Daily cash flow calendar with continuous range filter
│   │   ├── financial_goals_screen.dart        # Goal progress cards, deposit dialogs, completion status
│   │   ├── home_screen.dart                   # Main shell scaffold with BottomNavigationBar & FAB
│   │   ├── more_hub_screen.dart               # Navigation hub for secondary features & utilities
│   │   ├── notification_center_screen.dart    # Historical alerts and budget warning messages
│   │   ├── reports_screen.dart                # fl_chart analytics, category breakdowns, monthly trends
│   │   ├── settings_screen.dart               # Theme toggle, backup & restore, SMS scan controls
│   │   ├── transaction_form_screen.dart       # Add/Edit transaction with category & payment selector
│   │   └── transactions_screen.dart           # Filterable, searchable master transaction list
│   ├── services/                              # Core business logic, storage & platform interaction
│   │   ├── alert_and_notification_service.dart# Local notifications, exact alarms, threshold alerts
│   │   ├── backup_service.dart                # JSON/CSV import/export, safety backups, SAF fallback
│   │   ├── category_classifier.dart           # Rule-based merchant classification engine
│   │   ├── database_service.dart              # SQLite helper, schema v3 migrations, CRUD operations
│   │   ├── sms_detector_service.dart          # Reads device SMS, triggers parser & database insertion
│   │   └── sms_parser.dart                    # Regex extraction engine for bank SMS messages
│   ├── theme/
│   │   └── app_theme.dart                     # Custom Material 3 color schemes, typography, card shapes
│   └── utils/
│       └── currency_formatter.dart            # Indian Rupee (₹) formatting & compact number display
├── test/                                      # Automated test suite (37 passing tests)
│   ├── alert_service_test.dart                # Tests for budget threshold calculation & warnings
│   ├── backup_service_test.dart               # JSON validation, backup generation & restore checks
│   ├── category_classifier_test.dart          # Keyword matching, custom merchant rule prioritization
│   ├── database_test.dart                     # SQLite in-memory CRUD operations & index testing
│   ├── model_serialization_test.dart         # fromMap/toMap round-trip integrity tests
│   ├── salary_budget_test.dart                # 50/30/20 ratio math and overflow edge cases
│   └── sms_parser_test.dart                   # Regex evaluation across 10+ real bank SMS templates
├── pubspec.yaml                               # Flutter dependencies, SDK constraints & assets
└── README.md                                  # Repository overview and quickstart guide
```

---

## 2. Directory Responsibilities

### `android/`
Contains the native Android host project. Unlike default Flutter templates, this project includes:
- **`MainActivity.kt`**: Contains custom Kotlin code establishing a Flutter `MethodChannel` (`com.example.expense_tracker/saf`) for opening native Android Storage Access Framework (SAF) file pickers (`ACTION_CREATE_DOCUMENT` and `ACTION_OPEN_DOCUMENT`). This prevents `FilePicker` exceptions on modern Android 11+ (API 30+) devices with Scoped Storage restrictions.
- **`AndroidManifest.xml`**: Declares required permissions (`READ_SMS`, `RECEIVE_SMS`, `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`) while **intentionally omitting** `android.permission.INTERNET` to guarantee complete privacy and zero data exfiltration.
- **`build.gradle.kts`**: Sets `compileSdk = 35`, `targetSdk = 35`, `minSdk = 24`, enables Java 17 compatibility, and configures Core Library Desugaring (`desugar_jdk_libs:2.1.4`) so `java.time` APIs work seamlessly across older Android versions.

### `lib/models/`
Houses pure Dart data structures representing business entities. Every model implements:
- Immutability where possible (final fields).
- `toMap()`: Serializes Dart objects into SQLite-compatible `Map<String, dynamic>` maps (e.g., converting `DateTime` objects to ISO-8601 strings, `bool` to integer `0` or `1`, and `Color` to ARGB integers).
- `fromMap(Map<String, dynamic> map)`: Factory constructor deserializing database rows into strongly-typed Dart objects.
- `copyWith(...)`: Utility method for functional, immutable state updates.

### `lib/services/`
The backbone of application business logic. Services are decoupled from UI widgets:
- They interact with the SQLite database, native Android APIs, and local notification hardware.
- Most services follow the **Singleton pattern** (`DatabaseService.instance`, `AlertAndNotificationService()`, `SmsDetectorService()`) to guarantee a single point of resource contention and prevent database connection locking.

### `lib/screens/`
The UI presentation layer built with Flutter Material 3 components.
- Screens are constructed using `StatefulWidget` for dynamic state lifecycles and reactive rebuilds.
- Heavy computations (e.g., aggregating monthly totals, grouping transactions by date, computing 50/30/20 percentages) are executed in async methods or background microtasks during `initState` or when triggered by user interaction, keeping frame rendering at a fluid 60-120 FPS.

### `lib/theme/` and `lib/utils/`
- **`app_theme.dart`**: Centralizes light and dark themes using modern high-contrast color palettes (Deep Indigo primary, Mint Emerald income, Coral Rose expense, Slate backgrounds) with custom card elevations, rounded corners (`BorderRadius.circular(16)`), and unified typography.
- **`currency_formatter.dart`**: Implements standard Indian numbering system formatting (`₹ 1,23,456.78`) and compact notations (`₹ 1.2L`, `₹ 45K`).

---

## 3. Deep-Dive Code Explanation of Core Files

### 3.1 `lib/main.dart`
The execution entrypoint. Performs crucial asynchronous setup before invoking `runApp`:
```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize SQLite database instance and run pending migrations
  await DatabaseService.instance.database;
  
  // Initialize flutter_local_notifications plugin and create Android channels
  await AlertAndNotificationService().initialize();
  
  runApp(const ExpenseTrackerApp());
}
```
**Key Highlights:**
- `WidgetsFlutterBinding.ensureInitialized()`: Connects the Flutter engine to the host native binary prior to running async plugins.
- `ExpenseTrackerApp`: Sets up `MaterialApp`, defines global theme modes, configures `debugShowCheckedModeBanner: false`, and sets `HomeScreen` as the primary home destination.

---

### 3.2 `lib/services/database_service.dart`
Manages the SQLite database lifecycle using `sqflite`.
- **Database Name**: `expense_tracker.db`
- **Current Version**: `3`
- **Pattern**: Singleton with lazy initialization:
```dart
class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();
  static Database? _database;
  DatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('expense_tracker.db');
    return _database!;
  }
}
```
- **Lifecycle & Migration Strategy (`onUpgrade`)**:
  - `Version 1`: Initial tables: `transactions`, `category_budgets`, `bill_reminders`, `spending_alerts`.
  - `Version 2`: Adds `salary_plans` (for 50/30/20 budgeting), `financial_goals`, `merchant_rules`, and `app_categories`.
  - `Version 3`: Adds metadata columns to `transactions` (`source`, `merchant`, `referenceId`, `detectionStatus`, `rawSmsBody`) and creates **5 database indices** (`idx_transactions_date`, `idx_transactions_category`, `idx_transactions_ref_id`, `idx_budgets_month_year`, `idx_bills_due_date`) to optimize queries over large datasets.
- **Key Methods**:
  - `insertTransaction(Transaction t)`: Inserts a record and executes an automated post-insert trigger checking if category budgets have crossed threshold limits.
  - `getTransactions(...)`: Supports filtering by category, transaction type (income/expense), date range, and pagination (`limit`, `offset`).
  - `getCategorySpending(int month, int year)`: Executes a `rawQuery` with `SUM(amount)` grouped by category for instant analytics.
  - `getMonthlySummary(int month, int year)`: Computes total income, total expense, and net balance in a single optimized aggregate SQL query.

---

### 3.3 `lib/services/sms_parser.dart`
The regex engine that extracts structured financial data from unstructured bank SMS text.
- **Class**: `SmsParser`
- **Output**: `ParsedSmsResult` (containing amount, type: debit/credit, merchant, bankName, referenceId, rawBody, isFinancial).
- **Core Parsing Pipeline**:
  1. **Spam & Non-Financial Gate**: Checks text against OTP patterns (`otp`, `one time password`, `verification code`, `secret code`) and promotional phrases. If found, returns `isFinancial: false` immediately.
  2. **Amount Extraction**: Matches against comprehensive currency patterns (`(?:rs\.?|inr|₹)\s*([\d,]+(?:\.\d{1,2})?)`). Cleans commas and converts string to `double`.
  3. **Debit vs Credit Detection**: Evaluates positive debit keywords (`debited`, `spent`, `paid`, `transferred to`, `withdrawn`, `purchase at`) and credit keywords (`credited`, `deposited`, `received`, `refunded`, `salary`).
  4. **Merchant Extraction**: Uses intelligent lookaround regex to capture receiver names after keywords like `to`, `at`, `vpa`, `info`, `trf to`. Cleans trailing punctuation, reference tags, and uppercase junk.
  5. **Bank Origin Identification**: Reads the SMS header/sender address (e.g., `VM-HDFCBK`, `AD-SBIINB`, `AXISBK`) and maps it to a human-readable institution ("HDFC Bank", "State Bank of India", "Axis Bank").
  6. **Reference ID Extraction**: Captures UPI reference numbers, RRN, UTR, or Txn IDs for bulletproof duplicate transaction prevention.

---

### 3.4 `lib/services/sms_detector_service.dart`
Coordinates scanning the Android SMS inbox using `flutter_sms_inbox`.
- **Method `scanInboxForTransactions({int daysBack = 30})`**:
  1. Requests Android runtime permission `Permission.sms.request()`.
  2. If granted, queries the SMS content provider (`SmsQuery().querySms(...)`) for messages received within the specified lookback window.
  3. Iterates through each message and runs `SmsParser.parse(sms.body, sender: sms.address, date: sms.date)`.
  4. If `isFinancial` is true, performs a **two-tier duplicate check**:
     - *Tier 1*: Checks if `referenceId` already exists in the `transactions` table.
     - *Tier 2*: If `referenceId` is null, checks for an existing transaction with identical amount, matching category, and date within a 10-minute window.
  5. Passes merchant string to `CategoryClassifier.categorize(merchant, amount)` to determine the appropriate category.
  6. Inserts valid, non-duplicate transactions into SQLite with `source = 'sms'` and `detectionStatus = 'auto'`.
  7. Returns a `ScanSummary` containing counts of scanned messages, newly imported transactions, and skipped duplicates.

---

### 3.5 `lib/services/category_classifier.dart`
Rule-based heuristic classifier mapping merchants to categories:
- **Hierarchical Priority**:
  1. **User Defined Rules**: Queries `merchant_rules` table. If the user previously assigned "Swiggy" to "Food", user preference overrides everything.
  2. **Built-in Keyword Mapping**: Evaluates categorized keyword dictionaries:
     - `Food & Dining`: swiggy, zomato, mcdonalds, starbucks, kfc, burger king, domino, restaurant, cafe, bar, eatery.
     - `Groceries`: blinkit, zepto, instamart, bigbasket, dmart, spencer, nature basket, super market, kirana.
     - `Transport & Fuel`: uber, ola, rapido, metro, irctc, petrol, fuel, hpcl, bpcl, iocl, shell.
     - `Shopping`: amazon, flipkart, myntra, ajio, zara, h&m, meesho, nykaa, croma, reliance.
     - `Bills & Utilities`: electricity, bescom, tatapower, airtel, jio, vi, gas, cylinder, indane, water, broadband.
     - `Entertainment & OTT`: netflix, spotify, hotstar, prime video, bookmyshow, pvr, inox, youtube.
     - `Health & Medical`: apollo, pharmeasy, 1mg, netmeds, hospital, clinic, pharmacy, diagnostics.
  3. **Default Fallback**: Assigns `"Other"` if no match is found, allowing user manual correction.

---

### 3.6 `lib/services/alert_and_notification_service.dart`
Manages device notifications and threshold alerts using `flutter_local_notifications`.
- **Initialization**: Configures `AndroidInitializationSettings('@mipmap/ic_launcher')` and creates a high-importance Android Notification Channel (`expense_alerts_channel`).
- **Budget Threshold Alerts (`checkBudgetThresholds(String category, double newExpense)`)**:
  - Retrieves current monthly spending for the category and compares it against `monthlyLimit`.
  - Determines threshold breaches:
    - **75%**: Informational warning ("Approaching budget limit").
    - **90%**: High warning ("Critical: 90% budget consumed").
    - **100%**: Exceeded alert ("Alert: Budget limit exceeded for [Category]!").
  - Triggers an instant heads-up Android notification and logs the event in the `spending_alerts` table.
- **Bill Reminders (`scheduleBillReminder(BillReminder bill)`)**:
  - Uses `zonedSchedule` with `AndroidScheduleMode.exactAllowWhileIdle` to fire alarms even in Android Doze mode.
  - Automatically handles recurrence (Weekly, Monthly, Yearly) by calculating the next trigger timestamp.

---

### 3.7 `lib/services/backup_service.dart`
Handles database export and restore with multi-layer redundancy.
- **Export Data**:
  - Queries all 8 SQLite tables (`transactions`, `category_budgets`, `salary_plans`, `bill_reminders`, `financial_goals`, `spending_alerts`, `merchant_rules`, `app_categories`).
  - Serializes data into a structured JSON payload containing version metadata, timestamp, and table rows.
  - Generates human-readable CSV files for spreadsheet analysis.
- **Storage Strategy**:
  - Invokes custom Kotlin MethodChannel `com.example.expense_tracker/saf` to prompt Android's native file picker (`ACTION_CREATE_DOCUMENT`), allowing users to save directly to Google Drive, SD Card, or Downloads.
  - If native SAF is unavailable, safely falls back to `path_provider` app documents directory.
- **Restore Data & Safety Backup**:
  - Validates JSON structure before touching the active database.
  - **Creates an automated safety backup** (`expense_tracker_pre_restore_safety.db`) before executing restore.
  - Wraps table truncation and record re-insertion inside a single atomic SQLite `db.transaction(...)`. If any error occurs, the transaction rolls back cleanly.

---

### 3.8 Presentation Layer (Key Screens)

#### `lib/screens/home_screen.dart`
The master scaffold container:
- Hosts an `IndexedStack` containing the 4 primary tabs: `DashboardTab`, `TransactionsScreen`, `BudgetScreen`, and `ReportsScreen`.
- Houses the central floating action button (FAB) for adding new transactions.
- Provides a clean Material 3 `NavigationBar` with haptic feedback.

#### `lib/screens/dashboard_tab.dart`
The primary overview screen:
- **Balance Card**: Displays Total Balance, Monthly Income, and Monthly Expenses. Includes an eye toggle icon for **privacy masking** (obscures amounts with `••••••` for privacy in public spaces).
- **Quick Actions**: Buttons for Quick Scan SMS, Add Expense, Add Income, and View Analytics.
- **Budget Snapshot**: Visual progress bars showing consumption against monthly category limits.
- **Recent Transactions List**: Displays the 5 most recent records with category badges, amounts, and source indicators (SMS vs Manual).

#### `lib/screens/transaction_form_screen.dart`
The add/edit transaction interface:
- Supports amount input with a large calculator-style numeric field.
- Type toggle: Income or Expense.
- Category picker with colored circular icons.
- **Smart Title Fallback**: Title is optional; if left blank, automatically saves using the selected Category Name.
- Payment method selector: Cash, UPI, Credit Card, Debit Card, Net Banking.
- Checkbox to exclude transaction from monthly budget calculations (useful for one-off non-routine expenses).

#### `lib/screens/budget_screen.dart`
Dual-mode budget management:
1. **50/30/20 Envelope Planning**: Allows user to input their monthly take-home salary. Automatically calculates:
   - **50% Needs**: Essential living expenses (Rent, Groceries, Utilities, Bills).
   - **30% Wants**: Discretionary spending (Dining, Entertainment, Shopping).
   - **20% Savings**: Wealth accumulation (Investments, Emergency fund).
   Compares real-time spending in each bucket against these targets.
2. **Category-Specific Budgets**: Visual cards showing spent vs allocated limits, progress bars (green < 75%, orange 75-90%, red > 90%), and edit thresholds.

#### `lib/screens/financial_calendar_screen.dart`
Cash flow visualization on a monthly calendar:
- Built with `table_calendar`.
- Custom calendar day builders display red/green dot indicators representing daily spending and income.
- **Continuous Date Range Filter**: Users can select custom date ranges to view aggregated net cash flow, income, and expenses for any selected period.

#### `lib/screens/reports_screen.dart`
In-depth financial analytics:
- Interactive monthly bar charts and category distribution pie charts powered by `fl_chart`.
- Month-over-month spending comparison (identifies whether spending increased or decreased compared to the previous calendar month).
- Top spending categories and largest single transactions.

---

## 4. Design Patterns & Architecture Employed

| Design Pattern | Implementation in Codebase | Purpose & Benefit |
| :--- | :--- | :--- |
| **Singleton Pattern** | `DatabaseService.instance`, `AlertAndNotificationService()`, `SmsDetectorService()` | Ensures only one database connection pool exists, preventing concurrency deadlocks and memory leaks. |
| **Data Transfer Object (DTO) / Factory** | `Transaction.fromMap()`, `toMap()`, `copyWith()` in all models | Clean separation between SQLite raw rows and strongly-typed immutable Dart models. |
| **Repository / Service Pattern** | `DatabaseService`, `BackupService`, `SmsParser` | Separates business logic from UI widgets. Screens never execute raw SQL; they invoke typed service methods. |
| **Strategy / Rules Engine Pattern** | `CategoryClassifier.categorize()` | Decouples merchant classification heuristics and keyword dictionaries from SMS ingestion logic. |
| **Observer / Reactive UI** | `StatefulWidget`, `setState()`, `ValueNotifier`, `FutureBuilder` | Manages component lifecycles, handles async data fetching, and provides smooth reactive updates without heavy third-party framework overhead. |
| **Platform Channel Pattern** | `MethodChannel('com.example.expense_tracker/saf')` | Bridges Flutter Dart code with native Android Kotlin code to access modern Storage Access Framework APIs. |
