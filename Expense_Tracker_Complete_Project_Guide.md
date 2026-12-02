# Flutter Expense Tracker — Complete Technical Architecture & Interview Mastery Guide

---

## Executive Summary

The **Flutter Expense Tracker** is a production-grade, privacy-first, intelligent personal finance application developed with **Flutter (Dart 3)**. It is engineered to solve the primary point of failure in personal budgeting apps: **the friction of manual transaction entry**.

Instead of requiring users to manually log every cup of coffee, fuel fill-up, or grocery order, the application features an **automated, consent-based bank SMS transaction detection and classification engine**. It automatically extracts amounts, transaction types, merchant names, reference numbers, and financial categories directly from bank SMS alerts in real-time.

Crucially, this application is built on a **100% Local-First Architecture**. It contains **zero remote backend dependencies** (no Node.js, Express, Firebase, AWS, or cloud databases). All data persistence, query optimization, analytics calculations, and budget alerting engines run locally within an embedded **SQLite database (Schema Version 3)** using `sqflite`. To guarantee complete privacy and zero data leakage, **the Android `INTERNET` permission is deliberately omitted**.

---

## 1. High-Level Architecture & Technical Specifications

```mermaid
flowchart TD
    subgraph Host OS Layer (Android)
        P1["Telephony Content Provider (SMS)"]
        P2["AlarmManager & Notification System"]
        P3["Storage Access Framework (SAF)"]
        P4["Protected Linux UID Sandbox (/data/data/...)"]
    end

    subgraph Native Platform Bridge
        K1["MainActivity.kt (MethodChannel: saf)"]
    end

    subgraph Flutter Core & Business Logic Layer (Dart)
        S1["SmsDetectorService & SmsParser (Regex Engine)"]
        S2["CategoryClassifier (Rule-Based Heuristics)"]
        S3["AlertAndNotificationService (Local Alarms)"]
        S4["BackupService (JSON/CSV Export & Restore)"]
        S5["DatabaseService (SQLite Helper - Version 3)"]
    end

    subgraph Presentation & UI Layer (Material 3)
        U1["Dashboard Tab (Balance Card & Privacy Eye)"]
        U2["Transactions Screen & Quick Add Form"]
        U3["50/30/20 Budgeting & Category Limits"]
        U4["Bills & Exact Recurring Alarms"]
        U5["Financial Calendar (Continuous Range Selection)"]
        U6["Interactive Reports & Analytics (fl_chart)"]
        U7["More Hub & Settings"]
    end

    P1 -.->|"Runtime READ_SMS"| S1
    S1 --> S2
    S2 --> S5
    S5 <-->|"Indexed SQL Queries"| P4
    S3 <-->|"Exact Alarms"| P2
    S4 <-->|"SAF MethodChannel"| K1
    K1 <--> P3
    S5 <--> U1 & U2 & U3 & U4 & U5 & U6
```

### Technical Specifications Matrix

| Dimension | Specification | Engineering Rationale |
| :--- | :--- | :--- |
| **Framework** | Flutter 3.x (Dart 3) | Single codebase compiled directly to native ARM machine code with Impeller graphics engine. |
| **Target Platform** | Android (API 24 to 35) | Java 17 compatibility with Core Library Desugaring enabled for modern `java.time` APIs. |
| **Persistence Engine** | SQLite 3 via `sqflite` | Embedded, ACID-compliant relational SQL engine. Zero network latency, instant queries. |
| **Schema Version** | **Version 3** | 8 normalized tables, 5 B-tree performance indices, zero-data-loss incremental migration. |
| **Backend Architecture** | **Zero Remote Backend** | Local-First. Eliminates server costs, cloud breaches, and network latency. |
| **Network Egress** | **None** (`INTERNET` omitted) | OS-enforced zero data exfiltration. Absolute privacy guarantee. |
| **Storage Access** | Storage Access Framework (SAF) | Native Kotlin bridge to comply with Android 11+ Scoped Storage requirements. |
| **Automated Testing** | 37 Unit & Integration Tests | Comprehensive coverage across models, SQLite migrations, parser regex, and threshold alerts. |

---

## 2. Directory Structure & Codebase Map

```text
expense_tracker/
├── android/
│   ├── app/
│   │   ├── build.gradle.kts                   # SDK 35, Java 17, Core Library Desugaring
│   │   └── src/main/
│   │       ├── AndroidManifest.xml            # READ_SMS, POST_NOTIFICATIONS, EXACT_ALARM (NO INTERNET)
│   │       └── kotlin/.../MainActivity.kt     # Native Kotlin SAF MethodChannel bridge
├── lib/
│   ├── main.dart                              # Binding initialization, SQLite init, notification channel
│   ├── models/                                # Immutable DTOs with fromMap/toMap serialization
│   │   ├── app_category.dart                  # Categories with icons and colors
│   │   ├── bill_reminder.dart                 # Scheduled bills with recurrence rules
│   │   ├── category_budget.dart               # Monthly spending caps and warning thresholds
│   │   ├── financial_goal.dart                # Savings targets with progress tracking
│   │   ├── merchant_rule.dart                 # Learned merchant-to-category associations
│   │   ├── salary_plan.dart                   # 50/30/20 envelope budgeting distribution model
│   │   ├── spending_alert.dart                # Historical threshold notification logs
│   │   └── transaction.dart                   # Master financial transaction ledger model
│   ├── screens/                               # Presentation layer (Material 3)
│   │   ├── bills_screen.dart                  # Bill reminders with paid toggle and responsive layout
│   │   ├── budget_screen.dart                 # 50/30/20 envelope planning and category limit bars
│   │   ├── dashboard_tab.dart                 # Balance overview card, privacy eye, quick actions
│   │   ├── financial_calendar_screen.dart     # Daily cash flow dots and continuous range selector
│   │   ├── financial_goals_screen.dart        # Goal progress bars and deposit dialogs
│   │   ├── home_screen.dart                   # Shell scaffold with BottomNavigationBar & FAB
│   │   ├── more_hub_screen.dart               # Navigation hub for secondary utilities
│   │   ├── notification_center_screen.dart    # Historical alerts center
│   │   ├── reports_screen.dart                # fl_chart bar charts, pie charts, and MoM trends
│   │   ├── settings_screen.dart               # Theme toggle, SAF backup & restore, SMS scan controls
│   │   ├── transaction_form_screen.dart       # Fast entry form with smart title fallback
│   │   └── transactions_screen.dart           # Virtualized filterable transaction list
│   ├── services/                              # Core business logic layer
│   │   ├── alert_and_notification_service.dart# Android Notification Channels & AlarmManager scheduler
│   │   ├── backup_service.dart                # JSON/CSV import/export, safety snapshots, SAF fallback
│   │   ├── category_classifier.dart           # Rule-based merchant classification heuristics
│   │   ├── database_service.dart              # SQLite helper, schema v3 migrations, CRUD operations
│   │   ├── sms_detector_service.dart          # Reads SMS content provider, handles duplicate checks
│   │   └── sms_parser.dart                    # Multi-stage regex extraction pipeline
│   ├── theme/app_theme.dart                   # Material 3 colors, dark/light modes, card shapes
│   └── utils/currency_formatter.dart          # Indian numbering format (₹ 1,23,456.78)
├── project_documentation/                     # 10 deep-dive modular documentation guides
└── test/                                      # 37 passing automated test suites
```

---

## 3. Database Schema Version 3 & Performance Indexing

The application manages **8 normalized tables** in SQLite:

```mermaid
erDiagram
    APP_CATEGORIES ||--o{ TRANSACTIONS : classifies
    APP_CATEGORIES ||--o{ CATEGORY_BUDGETS : limits
    APP_CATEGORIES ||--o{ BILL_REMINDERS : categorizes
    APP_CATEGORIES ||--o{ FINANCIAL_GOALS : targets
    APP_CATEGORIES ||--o{ MERCHANT_RULES : maps_to
    TRANSACTIONS ||--o{ SPENDING_ALERTS : triggers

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
```

### The 5 Performance B-Tree Indices

```sql
-- 1. Date index: Instant calendar range and monthly summary queries
CREATE INDEX idx_transactions_date ON transactions(date);

-- 2. Category index: Fast grouping for pie charts and category budgets
CREATE INDEX idx_transactions_category ON transactions(category);

-- 3. Reference ID index: Reduces SMS duplicate seeks from O(N) to O(log N)
CREATE INDEX idx_transactions_ref_id ON transactions(referenceId);

-- 4. Compound budget index: Instant retrieval of active monthly limits
CREATE INDEX idx_budgets_month_year ON category_budgets(month, year);

-- 5. Bill due date index: Chronological sorting of pending bills
CREATE INDEX idx_bills_due_date ON bill_reminders(dueDate);
```

---

## 4. Automated SMS Detection & Classification Pipeline

Financial tracking automation is executed through a 5-stage pipeline:

```mermaid
flowchart TD
    A["Raw Bank SMS Text"] --> B{"Stage 1: Spam & OTP Gate"}
    B -- "Contains 'otp', 'code', 'promo'" --> C["Discard (Non-Financial)"]
    B -- "Financial Alert" --> D["Stage 2: Amount Extraction (Regex)"]
    D --> E["Stage 3: Debit vs Credit Classification"]
    E --> F["Stage 4: Merchant & Header Extraction"]
    F --> G["Stage 5: Reference ID Extraction (RRN/UTR/TxnID)"]
    G --> H{"Tier 1: Check referenceId in SQLite"}
    H -- "Match Found" --> I["Skip (Duplicate Record)"]
    H -- "No Match / Null" --> J{"Tier 2: Temporal Fuzzy Check (10-min window)"}
    J -- "Match Found" --> I
    J -- "No Match" --> K["Stage 6: Category Classifier"]
    K --> L[("Insert into SQLite Database")]
```

### Why SMS Querying over `NotificationListenerService`?
1. **Data Completeness**: SMS alerts include full account numbers, available balances, timestamps, and 12-digit UPI RRN / UTR reference IDs. Push notifications often truncate text.
2. **Historical Ingestion**: SMS inbox scanning retroactively imports the last 30+ days of spending upon app install. Notification listeners only observe alerts going forward.
3. **Battery & System Health**: On-demand scanning runs in milliseconds and uses zero background battery, whereas notification daemons must stay resident in RAM.
4. **Scoped Permissions**: Queries only the SMS provider rather than intercepting messages from all apps on the phone.

---

## 5. Technical Highlights Across the 9 Core Modules

1. **Dashboard & Financial Overview**:
   - Real-time aggregation of income, expenses, and net balance via indexed SQL aggregate queries.
   - **Privacy Masking ("Privacy Eye")**: Masks sensitive balance and transaction figures with `••••••` for secure usage in public environments.
2. **Transaction Management**:
   - Filterable, searchable virtualized `ListView.builder` ensuring 60–120 FPS performance.
   - **Smart Title Fallback**: Title is optional; leaving it blank automatically saves using the selected Category name, allowing transaction entry in under 3 seconds.
   - Budget exclusion toggle (`isExcludedFromBudget`) for one-off non-routine expenses.
3. **50/30/20 Envelope Salary Budgeting**:
   - Automatically allocates user salary into 50% Needs, 30% Wants, and 20% Savings.
   - Computes real-time consumption ratios per envelope based on active spending.
4. **Category Budgets & Multi-Tier Spending Alerts**:
   - Real-time threshold monitoring triggering alerts at:
     - **75%**: Informational caution.
     - **90%**: Critical warning notification.
     - **100%**: High-priority budget exceeded alert.
5. **Bill Reminders & Exact Alarm Scheduling**:
   - Handles One-Time, Weekly, Monthly, and Yearly recurrence.
   - Schedules exact alarms via Android's `AlarmManager` with `exactAllowWhileIdle`, firing reliably even in Doze Mode.
   - Implements `RECEIVE_BOOT_COMPLETED` to reschedule alarms after device reboots.
6. **Financial Calendar & Continuous Range Selection**:
   - Custom calendar builders display daily cash flow dot markers (green for income, red for expenses).
   - Allows users to select any continuous multi-day range (e.g., 5th to 20th), dynamically highlighting intermediate days and computing net cash flow for that period.
7. **Interactive Analytics & Reports**:
   - Monthly cash flow bar charts and category distribution donut charts powered by `fl_chart`.
   - Calculates Month-over-Month (MoM) percentage change with dynamic trend badges.
8. **Financial Goals & Target Tracking**:
   - Tracks savings goals with real-time progress percentages, remaining balances, and recommended daily savings.
9. **Data Backup & Restore with Kotlin SAF**:
   - Custom Kotlin MethodChannel (`com.example.expense_tracker/saf`) interfaces with Android's Storage Access Framework (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`).
   - Exports all 8 tables to JSON and CSV.
   - Creates an automated pre-restore safety snapshot (`expense_tracker_pre_restore_safety.db`) and executes restores within an atomic SQLite transaction to prevent data corruption.

---

## 6. Real Technical Challenges Encountered & Solved

| Challenge | Root Cause | Technical Solution |
| :--- | :--- | :--- |
| **1. Android 11+ Scoped Storage Crash** | Android 11+ prohibits direct file writes to `/sdcard/`. Standard file pickers crashed with `SecurityException`. | Built a native Kotlin bridge in `MainActivity.kt` using Android's native Storage Access Framework (SAF) via `MethodChannel`. |
| **2. 5.8px RenderFlex Overflow** | An unconstrained horizontal `Row` on the Bills card exceeded screen bounds on 360dp devices when displaying long titles. | Wrapped title column in `Expanded(flex: 1)`, applied `TextOverflow.ellipsis` with `maxLines: 1`, and set `MainAxisSize.min` on action chips. |
| **3. Black Screen on Pushed Routes** | Pushed routes in More Hub lacked resolved `ThemeData` context and had uncaught async database exceptions. | Wrapped all secondary screens in top-level `Scaffold` widgets with fallback background colors, and added `try-catch` error boundaries. |
| **4. Diverse Bank SMS Formats & Duplicates** | Non-standardized bank SMS phrasing led to false positives, missed amounts, and duplicate entries. | Engineered a multi-stage regex engine (`SmsParser`) and a two-tier duplicate check (indexed reference ID + temporal fuzzy matching). |
| **5. Continuous Calendar Range Highlighting** | `table_calendar` default builders rendered disconnected circular highlights for range selections. | Built custom day cell builders that dynamically style start, intermediate, and end cells with continuous rounded pill decorations. |

---

## 7. Curated Top 20 Technical Interview Questions & Answers

### Q1. Why did you choose SQLite over NoSQL alternatives like Hive, Isar, or SharedPreferences?
> *"Financial tracking is relational and aggregation-heavy. Operations like calculating monthly net balance (`SUM(amount) WHERE date BETWEEN ...`), grouping spending by category for pie charts, and verifying budget thresholds are native $O(\log N)$ relational operations in SQL. NoSQL stores require loading the full dataset into Dart memory and iterating through it manually, increasing RAM usage and introducing potential inconsistencies. SQLite provides ACID transaction guarantees, B-tree indexing, and zero network latency."*

### Q2. How does the app guarantee 100% data privacy?
> *"By architectural design:
> 1. All data resides in an embedded SQLite database stored inside the app's protected Linux sandbox (`/data/data/com.example.expense_tracker/databases/`).
> 2. The `android.permission.INTERNET` permission is **deliberately omitted** from `AndroidManifest.xml`.
> 3. Because the OS kernel prevents network socket allocation, no library or dependency can exfiltrate financial data or SMS text off the device."*

### Q3. How does the SMS parsing engine detect financial transactions?
> *"The pipeline in `SmsParser` evaluates messages in stages:
> 1. **Spam & OTP Gate**: Discards non-financial messages containing keywords like `otp`, `verification code`, or `promo`.
> 2. **Amount Regex**: Extracts currency values preceded by `Rs.`, `INR`, or `₹`.
> 3. **Debit vs Credit Classifier**: Identifies spending (`debited`, `spent`, `paid`) vs income (`credited`, `received`).
> 4. **Merchant Extraction**: Extracts beneficiary names following markers like `paid to`, `at`, `vpa`, or UPI handles (`@`).
> 5. **Bank Header Mapping**: Maps sender prefixes (e.g., `HDFCBK`, `SBIINB`) to bank names.
> 6. **Reference ID Extraction**: Extracts UPI reference numbers, RRNs, or UTRs for duplicate prevention."*

### Q4. How do you prevent duplicate transactions when scanning the SMS inbox multiple times?
> *"We use a **two-tier duplicate detection strategy**:
> - **Tier 1 (Exact Reference Match)**: When an SMS contains an extracted reference number (UPI RRN, UTR, or Txn ID), the system queries our indexed `referenceId` column. If a match is found, the transaction is skipped.
> - **Tier 2 (Temporal Fuzzy Match)**: If no reference ID is present (e.g., in some POS card swipe alerts), the system checks for existing records with the same amount, matching category, and a timestamp within a $\pm 10$-minute window."*

### Q5. Why did you write a custom Kotlin `MethodChannel` instead of using a Flutter file picker package?
> *"On Android 11+ (API 30+), Google's Scoped Storage policy blocks direct access to shared storage. Generic file picker packages often crash or require broad storage permissions that violate Google Play policies. By writing a targeted Kotlin `MethodChannel` in `MainActivity.kt` using Android's native Storage Access Framework (`ACTION_CREATE_DOCUMENT` and `ACTION_OPEN_DOCUMENT`), the app lets users pick any storage provider (Google Drive, SD card, Downloads) with scoped `content://` URIs, requiring zero storage permissions."*

### Q6. How did you resolve the `RenderFlex overflowed by 5.8 pixels` error?
> *"The overflow occurred on narrower screens because a horizontal `Row` in the bill reminder card contained a leading icon, a title/due date column, and a trailing amount chip without flexible constraints. When long titles or larger currency amounts rendered, they exceeded the row's available width. I resolved it by wrapping the title column in an `Expanded(flex: 1)` widget with `TextOverflow.ellipsis` and `maxLines: 1`, and setting `MainAxisSize.min` on the trailing action container."*

### Q7. How does the database migration (`onUpgrade`) preserve user data across app updates?
> *"SQLite maintains an internal user version pragma (`PRAGMA user_version`). In `DatabaseService`, `onUpgrade(Database db, int oldVersion, int newVersion)` checks the previous version sequentially. Migrating from v1 to v2 creates new tables (`salary_plans`, `financial_goals`), while migrating to v3 adds new columns to `transactions` via `ALTER TABLE` and creates 5 B-tree performance indices. Because statements are additive, existing user records remain intact."*

### Q8. How do bill reminders fire on time when Android is in Doze Mode?
> *"Standard timers pause when Android enters deep sleep. We use `flutter_local_notifications` with `androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle` and declare `SCHEDULE_EXACT_ALARM` in the manifest. This instructs the OS `AlarmManager` to wake the device temporarily to display the notification. We also listen for `RECEIVE_BOOT_COMPLETED` to reschedule alarms after device restarts."*

### Q9. Can this app read transaction data directly from Google Pay, PhonePe, or Paytm?
> *"No, that is technically impossible. Android enforces Linux UID application sandbox isolation. Each app runs under its own distinct UID, and the OS kernel prohibits any third-party app from reading another app's private SQLite databases or memory. Transaction detection is achieved by parsing the official SMS transaction alerts generated by the underlying banking institutions."*

### Q10. How does the 50/30/20 envelope budgeting logic work?
> *"The user specifies their monthly take-home salary. The model allocates 50% for Needs (rent, groceries, utilities, healthcare), 30% for Wants (dining out, entertainment, shopping), and 20% for Savings (investments, emergency funds). As expenses are recorded, the app maps each category to its respective envelope, calculates consumption percentages, and alerts the user if discretionary spending exceeds its 30% cap."*

### Q11. What is the purpose of `WidgetsFlutterBinding.ensureInitialized()` in `main()`?
> *"It ensures that the binary messenger between the Flutter framework and the host Android platform is initialized before running asynchronous startup operations, such as resolving database paths with `DatabaseService.instance.database` or setting up notification channels."*

### Q12. How did you optimize `fl_chart` performance in the Reports screen?
> *"Instead of passing raw transaction lists to chart widgets, the UI executes SQL `GROUP BY` aggregate queries, supplying the chart with small, pre-computed summary lists (e.g., 6 monthly bar values or 8 category slices). In addition, chart containers use fixed aspect ratios to minimize layout recalculations during touch interactions."*

### Q13. How does the Category Classifier prioritize rules?
> *"It uses a two-tier hierarchy:
> 1. **User Defined Rules**: Checks the `merchant_rules` table in SQLite. If a user previously mapped a merchant to a specific category, their preference overrides default mappings.
> 2. **Built-in Dictionaries**: If no user rule exists, it matches against built-in keyword dictionaries for food, groceries, fuel, shopping, bills, entertainment, and healthcare.
> 3. **Fallback**: If no match is found, it defaults to `'Other'` for manual user assignment."*

### Q14. What happens if a database restore operation fails mid-way?
> *"Before starting a restore, `BackupService` copies the active database file to `expense_tracker_pre_restore_safety.db`. Table truncations and record insertions are wrapped inside an atomic `db.transaction(...)`. If an error occurs, SQLite rolls back the transaction. If a critical failure occurs, the safety backup file is restored, preventing data loss."*

### Q15. Why didn't you build an unkillable background service to intercept SMS in real time?
> *"Modern Android versions enforce strict background execution limits. Persistent background daemons drain battery, consume RAM, and are frequently killed by OEM battery managers. More importantly, continuously running background SMS interceptors raises user privacy concerns. On-demand scanning gives users full control, executes in milliseconds, uses zero background battery, and reliably captures all transactions across the last 30+ days."*

### Q16. How does continuous multi-day range selection work on the Financial Calendar?
> *"Using `table_calendar`, the screen maintains `_rangeStart` and `_rangeEnd` state variables. Custom calendar builders inspect dates to render rounded left corners on the start date, rectangular fills on intermediate dates, and rounded right corners on the end date. The UI filters the transaction list to show records within the selected range and recalculates total income, expenses, and net cash flow."*

### Q17. What are the 5 database indices in this project?
> *"1. `idx_transactions_date`: Accelerates calendar and monthly range queries.
> 2. `idx_transactions_category`: Speeds up category-specific spending calculations.
> 3. `idx_transactions_ref_id`: Optimizes SMS duplicate detection from $O(N)$ table scans to $O(\log N)$ seeks.
> 4. `idx_budgets_month_year`: Fast lookup of active monthly category limits.
> 5. `idx_bills_due_date`: Accelerates chronological queries for upcoming unpaid bills."*

### Q18. How do you prevent SQL injection in SQLite?
> *"By using parameterized queries with positional `?` placeholders provided by `sqflite` (e.g., `db.rawQuery('SELECT * FROM transactions WHERE category = ?', [cat])`). The SQLite engine handles escaping and treats parameters strictly as data values, preventing SQL injection."*

### Q19. How did you resolve the More Hub black screen issue?
> *"The black screen was caused by missing `ThemeData` context on pushed routes and unhandled null exceptions in sub-screen `initState` methods before migrations completed. I enclosed all secondary screens in top-level `Scaffold` widgets with fallback background colors linked to `Theme.of(context).scaffoldBackgroundColor`, added `try-catch` blocks around async fetchers, and implemented database migrations with default column values."*

### Q20. If you were required to add cloud synchronization, how would you design it?
> *"Using a **Zero-Knowledge End-to-End Encrypted (E2EE)** architecture:
> 1. Derive an AES-256-GCM encryption key on-device from the user's master password using `Argon2id`.
> 2. Encrypt transaction details, amounts, and metadata on-device prior to transmission.
> 3. The cloud backend (PostgreSQL / Go / Node.js) would receive and store only encrypted ciphertext blobs.
> 4. Resolve concurrent sync updates using Conflict-Free Replicated Data Types (CRDTs) or Last-Write-Wins with vector clocks."*

---

## 8. Summary of Detailed Modular Documentation

For further technical reading, refer to the individual documents in the `project_documentation/` directory:

1. [01_Project_Overview.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/01_Project_Overview.md): Project summary, problem statement, Flutter rationale, target users, and complete Mermaid architecture diagram.
2. [02_Technology_Stack.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/02_Technology_Stack.md): Deep-dive into dependencies, Android SDK 35 configuration, Java 17 desugaring, and test frameworks.
3. [03_Folder_Structure_and_Code_Explanation.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/03_Folder_Structure_and_Code_Explanation.md): Granular file tree and line-by-line explanation of core models, services, screens, and design patterns.
4. [04_Database_and_Architecture.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/04_Database_and_Architecture.md): SQLite deep dive, Schema Version 3 (all 8 tables and 5 indices), ER diagram, and version migrations.
5. [05_SMS_and_Notification_Detection.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/05_SMS_and_Notification_Detection.md): Android SMS architecture, permissions, regex parsing engine, and two-tier duplicate prevention.
6. [06_Backend_and_Security.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/06_Backend_and_Security.md): Local-First architecture rationale, Android Linux UID sandbox, Scoped Storage, and cloud sync roadmap.
7. [07_Feature_Explanation.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/07_Feature_Explanation.md): Mathematical formulas, state flows, and technical breakdowns across all 9 primary modules.
8. [08_Interview_Questions_and_Answers.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/08_Interview_Questions_and_Answers.md): 60+ technical interview questions and answers across Categories A through F.
9. [09_Project_Demo_Script.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/09_Project_Demo_Script.md): 30s, 1m, 2m, and 5m presentation scripts, screen-by-screen demo steps, and tough follow-up answers.
10. [10_Challenges_and_Future_Scope.md](file:///c:/Users/Conquerors/Desktop/expense_tracker/project_documentation/10_Challenges_and_Future_Scope.md): 5 real engineering challenges faced and solved, plus the production roadmap (TFLite, Biometrics, E2EE sync).
