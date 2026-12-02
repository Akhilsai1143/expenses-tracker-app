# 09. Live Project Demo Script & Walkthrough

This document provides structured presentation scripts tailored for technical interviews, product demonstrations, and architectural walkthroughs of the **Flutter Expense Tracker** project. It includes elevator pitches of varying durations, a screen-by-screen talk track, and strategies for handling tough follow-up questions.

---

## 1. Time-Calibrated Elevator Pitches

### 30-Second Elevator Pitch
> *"I built a privacy-first, intelligent Expense Tracker app in Flutter that eliminates manual data entry through consent-based SMS transaction detection. It runs completely offline on an embedded SQLite database with zero cloud dependencies and no internet permission. It features automated expense classification, 50/30/20 envelope budgeting, multi-tier spending threshold alerts, recurring bill reminders with exact Android alarms, and interactive financial charts. It's fast, completely private, and gives users total visibility over their personal finances."*

---

### 1-Minute Technical Summary
> *"The problem with most expense trackers is that users stop updating them after a few days because manual logging is tedious. To solve this, I engineered an intelligent expense tracker in Flutter that automatically parses incoming bank transaction SMS messages using a multi-stage regex engine. It extracts amounts, merchant names, transaction types, and reference IDs, and classifies spending using a rule-based categorization pipeline.
> 
> Architecturally, it is 100% local-first: all financial records reside in an embedded SQLite database using `sqflite` across 8 normalized tables with 5 performance indices. For security, `android.permission.INTERNET` is omitted entirely, guaranteeing zero data leakage. The app also features 50/30/20 envelope budgeting, recurring bill reminders backed by exact Android alarms that survive phone reboots, interactive `fl_chart` analytics, and a native Kotlin Storage Access Framework bridge for secure backups."*

---

### 2-Minute Architecture & Feature Overview
> *"My goal for this project was to combine the convenience of automated expense tracking with strict user privacy.
> 
> **Architecture & Storage:** The app is built with Flutter (Dart 3) and follows a clean Service-Repository pattern. It uses an embedded SQLite database (Schema Version 3) with 5 B-tree indices optimizing query execution down to under 5 milliseconds. It deliberately avoids remote backends like Firebase or Node.js. This ensures instant performance, 100% offline functionality, zero hosting costs, and complete privacy.
> 
> **Automatic SMS Detection:** When the user initiates a scan, the app queries the Android SMS content provider. Our custom `SmsParser` evaluates messages: it discards OTPs and spam, extracts amounts and merchants, maps bank sender IDs, and captures reference numbers. It uses a two-tier duplicate prevention mechanism: Tier 1 matches reference IDs via an indexed SQLite query; Tier 2 performs temporal fuzzy matching within a 10-minute window for POS card swipes.
> 
> **Financial Intelligence:** The app includes a 50/30/20 envelope salary budgeting module that categorizes monthly spending into Needs, Wants, and Savings. It has a multi-tier alert engine that triggers local heads-up notifications when category spending crosses 75%, 90%, and 100% of defined limits.
> 
> **Polished Native UX:** The UI is built with Material 3, supporting dark and light themes, privacy amount masking, continuous multi-day calendar range filtering, interactive reports, and an Android Storage Access Framework bridge written in Kotlin for seamless JSON/CSV backup and restore."*

---

### 5-Minute Comprehensive Deep-Dive Walkthrough
> *(Use this when an interviewer says: "Walk me through your project from start to finish—the problem, architecture, code organization, and key challenges you solved.")*
> 
> 1. **Problem Statement & Motivation (45s)**:
>    - Explain the drop-off rate of manual budgeting apps.
>    - Discuss privacy concerns with cloud-based trackers that upload sensitive financial SMS data to remote servers.
>    - Introduce the solution: a local-first, privacy-guaranteed, automated Flutter application.
> 
> 2. **Technical Architecture & Data Layer (1m 15s)**:
>    - Walk through the directory structure (`models/`, `services/`, `screens/`, `theme/`).
>    - Explain the SQLite database schema (8 tables, 5 indices, migration history from v1 to v3).
>    - Highlight the intentional omission of `INTERNET` permission and explain how the Linux UID sandbox protects user data on Android.
> 
> 3. **The SMS Detection & Classification Pipeline (1m 15s)**:
>    - Detail the `SmsParser` regex engine (currency extraction, debit/credit classification, merchant extraction, bank sender mapping).
>    - Explain the two-tier duplicate prevention strategy (indexed reference ID seek + temporal fuzzy check).
>    - Walk through the `CategoryClassifier` hierarchy: user-defined rules in SQLite override built-in keyword dictionaries.
> 
> 4. **Key Features & User Experience (1m)**:
>    - Dashboard: Balance card, privacy eye toggle, quick actions, budget snapshot.
>    - Transactions: Add/edit form with optional title fallback, category selection, and budget exclusion.
>    - Budgeting: 50/30/20 envelope model and multi-tier spending warning alerts (75%, 90%, 100%).
>    - Bills: Recurrence calculation and exact alarms via `AlarmManager` with `RECEIVE_BOOT_COMPLETED` rescheduling.
>    - Reports & Calendar: `fl_chart` interactive visuals, MoM trend badges, and continuous date range filtering.
> 
> 5. **Technical Challenges Solved & Lessons Learned (45s)**:
>    - Resolving Android 11+ Scoped Storage crashes via a custom Kotlin SAF MethodChannel.
>    - Fixing a 5.8px `RenderFlex` overflow using responsive constraints.
>    - Resolving route push black screens in the More Hub.
>    - Summarize future enhancements: On-device TFLite model, biometric unlock, and E2E encrypted cloud sync.

---

## 2. Screen-by-Screen Live Demo Script

When presenting a live demo on a physical Android device or emulator, follow this sequence:

```mermaid
flowchart LR
    S1["1. Dashboard Tab"] --> S2["2. Quick SMS Scan"]
    S2 --> S3["3. Transactions Screen & Add Form"]
    S3 --> S4["4. 50/30/20 Budgeting"]
    S4 --> S5["5. Bills & Reminders"]
    S5 --> S6["6. Financial Calendar"]
    S6 --> S7["7. Analytics Reports"]
    S7 --> S8["8. More Hub & Backup/Restore"]
```

### Screen 1: Dashboard (`DashboardTab`)
- **Action**: Open the app. Point out the top header, the Balance Card, and the Quick Action buttons.
- **Talk Track**:
  > *"When the user launches the app, they see the Dashboard. The top card shows their Total Balance, Monthly Income, and Monthly Expenses calculated in real-time from SQLite. Notice this eye icon in the corner: tapping it activates our **Privacy Masking** feature, replacing all amounts with dots so users can safely check their finances in public without revealing sensitive figures."*
- **Action**: Tap the eye icon to mask amounts, then tap it again to unmask.

---

### Screen 2: Automatic SMS Detection (`Quick Scan`)
- **Action**: Tap the **"Scan SMS"** button on the dashboard.
- **Talk Track**:
  > *"Now I'll demonstrate the automatic transaction tracking. When I tap 'Scan SMS', the app queries the Android SMS content provider. Our `SmsParser` filters out non-financial messages like OTPs and marketing alerts, extracts transaction amounts, identifies the bank header, extracts the merchant name, and runs our two-tier duplicate check. Within milliseconds, newly detected expenses are categorized and saved to SQLite with full duplicate protection."*
- **Action**: Show the scan summary snackbar indicating scanned messages and imported records.

---

### Screen 3: Transaction Management (`TransactionsScreen` & `TransactionFormScreen`)
- **Action**: Switch to the Transactions tab and tap the central Floating Action Button (+).
- **Talk Track**:
  > *"Here on the Transactions screen, users can search and filter transactions by type, category, or date range using a virtualized `ListView.builder`. When adding a manual transaction, we focused on speed: the user enters the amount and chooses a category. Notice the Title field is completely optional—if left blank, the app automatically defaults the title to the category name, allowing an expense to be recorded in under three seconds. Users can also select payment methods and toggle whether the transaction should be excluded from monthly budget caps."*
- **Action**: Enter `₹250`, select `Food & Dining`, leave title blank, and tap Save. Show it appearing at the top of the list.

---

### Screen 4: 50/30/20 Envelope Budgeting (`BudgetScreen`)
- **Action**: Switch to the Budget tab.
- **Talk Track**:
  > *"On the Budget screen, we implement the 50/30/20 envelope budgeting rule. The user enters their monthly salary, and the system automatically establishes three macro envelopes: 50% for Needs, 30% for Wants, and 20% for Savings. As transactions are logged, the app maps categories to their respective envelopes and displays real-time consumption progress bars.
  > 
  > Below the salary envelopes, users can set specific category limits. Our alert engine monitors these limits and triggers notifications at 75% caution, 90% critical warning, and 100% budget exceeded."*

---

### Screen 5: Bills & Reminders (`BillsScreen`)
- **Action**: Navigate to the Bills & Reminders page from the More Hub.
- **Talk Track**:
  > *"The Bills section manages recurring commitments like rent, electricity, and subscriptions. Each bill can be scheduled with One-Time, Weekly, Monthly, or Yearly recurrence. We schedule exact alarms using Android's `AlarmManager` via `flutter_local_notifications`. By using `SCHEDULE_EXACT_ALARM` and `exactAllowWhileIdle`, alarms fire reliably even when Android is in Doze Mode. Furthermore, we handle `RECEIVE_BOOT_COMPLETED` so pending alarms are automatically rescheduled after a device restart. When a user marks a bill as paid, the app advances the due date to the next cycle and reschedules the alarm."*

---

### Screen 6: Financial Calendar (`FinancialCalendarScreen`)
- **Action**: Open the Financial Calendar from the More Hub.
- **Talk Track**:
  > *"The Financial Calendar provides day-by-day cash flow visibility. Notice the colored dot markers on each date: green for income credits and red for expense debits. A standout feature here is our **continuous date range selection**: tapping a start date and an end date highlights the entire range and recalculates total income, expenses, and net cash flow for that specific period, filtering the transaction list below."*
- **Action**: Select a 7-day range to show the dynamic highlighting and instant summary updates.

---

### Screen 7: Analytics & Reports (`ReportsScreen`)
- **Action**: Switch to the Reports tab.
- **Talk Track**:
  > *"The Reports tab provides visual spending analytics powered by `fl_chart`. It features an interactive monthly cash flow bar chart comparing income versus expenses over the past six months, alongside an interactive category distribution donut chart. Tapping any chart segment displays detailed tooltips. It also computes Month-over-Month (MoM) spending comparisons, showing whether the user's spending is trending upward or downward compared to the previous month."*

---

### Screen 8: Data Backup, Restore & Settings (`SettingsScreen`)
- **Action**: Navigate to Settings and scroll to Backup & Restore.
- **Talk Track**:
  > *"Finally, in Settings, we provide a complete offline backup and restore system. Backups export all 8 SQLite database tables into a structured JSON file. To ensure compliance with Android 11+ Scoped Storage restrictions, we implemented a custom Kotlin `MethodChannel` in `MainActivity.kt` that interfaces with Android's Storage Access Framework (SAF). This allows users to save backups to Google Drive, SD cards, or Downloads. Before any restore executes, the app creates an automatic safety snapshot of the active database, preventing data loss if an invalid file is selected."*

---

## 3. Tough Follow-Up Interview Questions & Perfect Answers

### Q: "Why didn't you build a background service that continuously intercepts incoming SMS in real-time?"
**Answer:**
> *"Modern Android versions (Android 10+) impose strict background execution limits. Persistent background services drain battery, consume RAM, and are frequently killed by aggressive OEM battery managers (like Samsung's OneUI and Xiaomi's MIUI). More importantly, continuously running background SMS interceptors raises user privacy concerns.
> 
> By utilizing on-demand querying via `SmsQuery` combined with our two-tier duplicate detection, the user has full transparency over when their inbox is scanned. It executes in milliseconds, uses zero background battery, and reliably captures all transactions across the last 30+ days."*

---

### Q: "How does your app prevent duplicate expenses if a user pays via UPI, enters it manually, and then runs an SMS scan?"
**Answer:**
> *"This is handled by our **two-tier duplicate detection engine**:
> - **Tier 1**: If the SMS contains a bank reference number (UPI RRN, UTR, or Txn ID), it checks our indexed `referenceId` column.
> - **Tier 2**: For transactions where reference IDs might differ or be absent in manual entries, the system runs a **temporal fuzzy check**. It looks for an existing record with the exact same amount, matching category, and a timestamp within a $\pm 10$-minute window. If found, the incoming SMS transaction is recognized as a duplicate and skipped."*

---

### Q: "If there's no internet permission, how can users transfer their data to a new phone?"
**Answer:**
> *"Through our **Storage Access Framework (SAF) Backup & Restore** feature. The user exports a complete JSON backup to their local Downloads folder, SD card, or Google Drive via Android's native file picker. On their new phone, they install the app, select 'Restore Backup', choose the JSON file via SAF, and our atomic database transaction restores all transactions, budgets, categories, and settings in seconds."*
