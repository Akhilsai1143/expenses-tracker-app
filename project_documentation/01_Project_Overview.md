# Part 1: Complete Project Overview

## 1. What is this Expense Tracker?

The **Expense Tracker** is a modern, privacy-focused, offline-first personal finance management application built with **Flutter** and **SQLite**. It allows users to track their income, monitor expenses, allocate monthly salary into category budgets, manage recurring bill reminders with local notifications, set long-term savings goals, and visualize cashflow trends through interactive calendars and charts.

Unlike typical cloud-based financial trackers that require account registration and send private transaction data to third-party cloud servers, this application functions **100% locally on the device**. It features an intelligent **consent-based SMS transaction detection system** that scans local bank SMS alerts (supporting major Indian banks like HDFC, SBI, ICICI, Axis, Kotak, etc.) to automatically extract transaction amounts, merchant names, payment modes, and reference IDs, matching them to expense categories without manual data entry.

---

## 2. What Problem Does It Solve?

1. **The Friction of Manual Entry**: The number one reason users abandon expense trackers is the tedium of manually opening an app and typing every coffee, grocery, or fuel expense. The automated SMS parser extracts transaction data directly from bank alerts upon user consent.
2. **Financial Data Privacy Concerns**: Traditional finance apps upload SMS contents, bank statements, and spending habits to remote cloud servers. This app enforces a **zero-cloud, zero-internet architecture**: no remote server, no user analytics tracking, and no `android.permission.INTERNET` declared in the manifest.
3. **Budget Exhaustion & Overspending**: Most users only realize they have overspent at the end of the month. This app features a **multi-tier warning threshold system** (75%, 90%, 100%+ category limit alerts) that warns users before budgets are blown.
4. **Forgotten Bill Penalties**: Utility bills, broadband, and credit card dues often incur late fees. The app includes a dedicated **Bill Reminders** module with exact-alarm local push notifications and recurring schedules (weekly, monthly, yearly).
5. **Lack of Salary Allocation Planning**: Users often don't know how much of their salary is safe to spend versus save. The **Salary & Income Planning** section provides a zero-based envelope budgeting system showing allocated versus unallocated savings buffers.

---

## 3. Why Was Flutter Chosen?

| Feature | Why Flutter Was the Best Choice |
| :--- | :--- |
| **Cross-Platform Foundation** | Written in Dart with a unified codebase. While optimized for Android with local SMS and notifications, the core UI and database layers can run on iOS and desktop with minimal platform-specific adapters. |
| **High Performance Rendering** | Flutter's native Impeller and Skia graphics engines bypass platform OEM widgets, rendering smooth 60fps/120fps animations, interactive calendar grids, and charts without lag. |
| **Rich Widget Ecosystem** | Flutter's declarative Material 3 widget system allowed building a modern iOS-inspired design (emerald and slate palette) with custom cards, badges, and modal sheets. |
| **Native Platform Interoperability** | Built-in `MethodChannel` architecture allows easy bridging between Dart and native Android Kotlin code (e.g. Android Storage Access Framework for backup file picking). |
| **Strong Offline Ecosystem** | Robust packages such as `sqflite` (SQLite database engine), `fl_chart` (data visualization), and `flutter_local_notifications` enable a full-featured standalone app without backend infrastructure. |

---

## 4. Target Users

* **Working Professionals & Salaried Employees**: Who receive fixed monthly salaries and want to allocate funds into budget categories (Rent, Groceries, Food, Utilities) and track remaining limits.
* **Privacy-Conscious Individuals**: Users who want automated expense tracking but refuse to link their bank credentials or upload their financial SMS messages to cloud servers.
* **Students & Young Adults**: Looking for a clean, intuitive app to build healthy savings habits and monitor discretionary spending (dining out, entertainment, shopping).
* **Users Managing Multiple Recurring Subscriptions & Bills**: Anyone who needs scheduled reminders for electricity, broadband, rent, and credit card due dates.

---

## 5. What Makes This App Different from a Basic Expense Tracker?

| Feature | Basic Expense Tracker | This Smart Expense Tracker |
| :--- | :--- | :--- |
| **Data Entry** | Manual only | **Hybrid**: Manual entry + Consent-based automatic bank SMS parsing |
| **Privacy Architecture** | Requires login, cloud sync | **Zero-Cloud, 100% Offline**: SQLite local database, no internet permission |
| **Budgeting** | Single static total budget | **Salary Envelope Planning**: Income allocation by category with unallocated buffer |
| **Alerts & Warnings** | None | **4-Level Smart Warning Thresholds** (75%, 90%, 100%, Overall Limit) |
| **Bill Management** | None or simple list | **Bill Reminders with Recurrence** + Exact-Alarm Local Push Notifications |
| **Calendar View** | Basic calendar | **Financial Calendar**: Continuous range selection, daily cashflow dots, period filtering |
| **Data Portability** | None | **Complete JSON & CSV Backup/Restore** with pre-validation and safety backups |
| **Dashboard Privacy** | Balances always visible | **One-Tap Privacy Masking Eye Icon** (`••••••`) beside remaining budget |

---

## 6. Main Modules of the Application

```
Expense Tracker
├── 1. Dashboard & Cashflow Hub
│   ├── Monthly Remaining Budget Card
│   ├── One-Tap Privacy Masking (Eye Toggle)
│   ├── Planned Income vs Spent Metric Cards
│   ├── Quick Action Pills (Add, Scan SMS, Calendar)
│   ├── Today's Spending & Threshold Warning Banner
│   └── Recent Transactions Preview
├── 2. Transaction Management
│   ├── Manual Income & Expense Form (Optional Title with Smart Fallback)
│   ├── Category Grid Selector (14 Financial Categories with Custom Badges)
│   ├── Transaction Detail Modal Sheet (View, Edit, Delete)
│   └── Search, Filter & Multi-Criteria Sort (Date, Amount, Category, Payment Mode)
├── 3. Smart Automatic SMS Detection
│   ├── Consent-Based SMS Query (`flutter_sms_inbox`)
│   ├── Indian Bank Regex Parser (HDFC, SBI, ICICI, Axis, Kotak, etc.)
│   ├── Non-Transaction & OTP Filter
│   ├── Merchant Extraction & Category Classifier Rules Engine
│   └── Two-Tier Duplicate Prevention (Reference ID & Temporal Fuzzy Matching)
├── 4. Budget & Salary Planning
│   ├── Monthly Salary & Additional Income Planning
│   ├── Zero-Based Category Budget Allocation
│   ├── Unallocated Savings Buffer Calculation
│   └── Visual Progress Bars with Dynamic Risk Coloring
├── 5. Bills, Reminders & Exact Alarms
│   ├── Bill Scheduling (Due Date, Remind X Days Before)
│   ├── Recurrence (One-Time, Weekly, Monthly, Yearly)
│   ├── Local Push Notification Scheduling (`flutter_local_notifications`)
│   └── One-Tap "Mark Paid" with Auto-Expense Transaction Creation
├── 6. Interactive Financial Calendar
│   ├── Monthly Calendar Grid with Multi-Color Cashflow Dots
│   ├── Continuous Date Range Selection (Start/End Pills & Connected Strip)
│   ├── Multi-Month & Cross-Year Range Support
│   └── Real-Time Period Financial Summary (Inflow, Outflow, Bills & Transactions)
├── 7. Analytics & Category Reports
│   ├── Monthly Cashflow Summary (Total Inflow, Outflow, Net Savings)
│   ├── Category Spending Breakdown Pie Chart (`fl_chart`)
│   └── Ranked Category Spending Progress Bars with Percentages
├── 8. Offline Backup & Data Portability
│   ├── Full SQLite JSON Database Export
│   ├── Formatted CSV Transaction Spreadsheet Export
│   ├── Pre-Restore Schema & Integrity Validation
│   ├── Pre-Restore Local Safety Backup (`safety_pre_restore_backup.json`)
│   └── Atomic SQLite Database Restoration inside Transactions
└── 9. Notification Center & App Settings
    ├── In-App History of Triggered Spending Alerts
    ├── SMS Auto-Tracking Toggle & Manual Rescan Trigger
    └── Permissions Status & Privacy Verification
```

---

## 7. Technology Stack Summary

| Layer | Technologies / Packages | Purpose |
| :--- | :--- | :--- |
| **Framework & Language** | Flutter 3.x / Dart 3.x | Cross-platform UI development, reactive rendering |
| **Local Database** | `sqflite` (2.4.2), `path` (1.9.1) | SQLite local persistence, transactions, indices |
| **Data Visualization** | `fl_chart` (1.0.0) | Interactive category spending pie charts |
| **Date & Currency Formatting** | `intl` (0.20.2) | ISO 8601 parsing, date formatting, INR currency format |
| **Push Notifications** | `flutter_local_notifications` (23.0.3) | Exact alarm scheduling for bills and warning alerts |
| **SMS Ingestion** | `flutter_sms_inbox` (1.0.5), `permission_handler` (13.0.2) | Querying Android SMS content provider with user consent |
| **Data Export & Sharing** | `share_plus` (13.3.1), `csv` (8.0.0) | Generating CSV/JSON and triggering Android Share Sheet |
| **Native Android Layer** | Kotlin, Android SDK 37 (Java 17, Desugaring) | Native Storage Access Framework (`ACTION_OPEN_DOCUMENT`) via `MethodChannel` |
| **Testing** | `flutter_test`, `sqflite_common_ffi` (2.4.7) | Unit and integration testing on SQLite memory databases |

---

## 8. High-Level Architecture Diagram

```mermaid
graph TD
    subgraph UI_Layer["Flutter Presentation Layer (UI)"]
        Dashboard["DashboardTab\n(Remaining Budget, Eye Mask, Cashflow)"]
        TxScreen["TransactionsScreen\n(Search, Filter, Sort, Tile)"]
        BudgetScreen["BudgetScreen\n(Salary Planning, Category Budgets)"]
        BillsScreen["BillsScreen\n(Bill Reminders, Mark Paid)"]
        CalendarScreen["FinancialCalendarScreen\n(Range Selection, Daily Cashflow)"]
        ReportsScreen["ReportsScreen\n(Category PieChart, Summary)"]
        SettingsScreen["SettingsScreen\n(JSON/CSV Backup, SMS Toggle)"]
    end

    subgraph Business_Layer["Business Logic & Service Layer"]
        AlertService["AlertAndNotificationService\n(Level 1-4 Alerts, Exact Alarms)"]
        SmsDetector["SmsDetectorService\n(Consent Verification, Inbox Scanning)"]
        SmsParser["SmsParser & CategoryClassifier\n(Regex Bank Parser, Merchant Rules)"]
        BackupService["BackupService\n(JSON Validation, Safety Backup, Restore)"]
    end

    subgraph Data_Layer["Data & Persistence Layer"]
        DatabaseService["DatabaseService (Singleton)\n(SQLite CRUD, Aggregations, Transactions)"]
        SQLiteDB[("SQLite Database\nexpense_tracker.db\n(8 Tables, 5 Indices)")]
    end

    subgraph Native_Android["Android Native OS Layer"]
        SMS_Provider["Android Telephony Provider\n(READ_SMS / RECEIVE_SMS)"]
        AlarmMgr["Android AlarmManager\n(SCHEDULE_EXACT_ALARM)"]
        SAF_Picker["Storage Access Framework\n(Intent.ACTION_OPEN_DOCUMENT)"]
    end

    %% UI to Service Calls
    Dashboard --> DatabaseService
    Dashboard --> AlertService
    Dashboard --> SmsDetector
    TxScreen --> DatabaseService
    BudgetScreen --> DatabaseService
    BudgetScreen --> AlertService
    BillsScreen --> DatabaseService
    BillsScreen --> AlertService
    CalendarScreen --> DatabaseService
    ReportsScreen --> DatabaseService
    SettingsScreen --> BackupService
    SettingsScreen --> SmsDetector

    %% Service to Service / Native Calls
    SmsDetector --> SMS_Provider
    SmsDetector --> SmsParser
    SmsDetector --> DatabaseService
    AlertService --> AlarmMgr
    AlertService --> DatabaseService
    BackupService --> SAF_Picker
    BackupService --> DatabaseService

    %% Database Service to SQLite
    DatabaseService --> SQLiteDB
```
