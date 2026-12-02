# 10. Technical Challenges Faced & Future Roadmap

Engineering a reliable, privacy-first mobile financial application requires overcoming numerous platform constraints, OS permission restrictions, and edge cases. This document details **5 significant technical challenges** encountered and resolved during development, followed by an actionable **Future Scope & Production Roadmap**.

---

## 1. Five Technical Challenges Faced & Solved

### Challenge 1: Android 11+ Scoped Storage Restrictions & File Picker Failures
- **The Problem**:
  On Android 11 (API level 30) and above, Google strictly enforces **Scoped Storage**. Applications are prohibited from creating or writing arbitrary files directly to external storage directories (e.g., `/sdcard/Download/` or `/storage/emulated/0/`). Generic Flutter file picker plugins either failed with silent permission denials or crashed with `SecurityException: Permission Denial` when attempting to write JSON backup files.
- **The Root Cause**:
  Requesting `WRITE_EXTERNAL_STORAGE` has no effect on API 30+, and requesting `MANAGE_EXTERNAL_STORAGE` violates Google Play Store policies for standard productivity apps.
- **The Technical Solution**:
  Implemented a custom Android native bridge using Kotlin in [MainActivity.kt](file:///c:/Users/Conquerors/Desktop/expense_tracker/android/app/src/main/kotlin/com/example/expense_tracker/MainActivity.kt) using Android's native **Storage Access Framework (SAF)**:
  ```kotlin
  // Opens system Document Provider UI for saving files
  val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
      addCategory(Intent.CATEGORY_OPENABLE)
      type = "application/json"
      putExtra(Intent.EXTRA_TITLE, "expense_tracker_backup.json")
  }
  startActivityForResult(intent, CREATE_DOCUMENT_REQUEST_CODE)
  ```
  In Flutter Dart code ([backup_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/backup_service.dart)), a `MethodChannel` (`com.example.expense_tracker/saf`) communicates with Kotlin. The user picks their preferred destination (Internal Storage, SD Card, or Google Drive) using the OS system picker, which returns a scoped `content://` URI. The app streams the backup payload into this URI, achieving 100% compatibility across Android 11, 12, 13, 14, and 15 without requesting broad storage permissions.

---

### Challenge 2: The 5.8-Pixel `RenderFlex` Horizontal Overflow on the Bills Screen
- **The Problem**:
  On certain Android devices with narrower screen widths (e.g., 360dp) or when users increased their system display font scaling, the Bills & Reminders screen threw a runtime Flutter error:
  `A RenderFlex overflowed by 5.8 pixels on the right.`
- **The Root Cause**:
  The bill list item was structured as an unconstrained horizontal `Row` containing:
  1. A leading category avatar icon (`40px`).
  2. A `Column` displaying the bill title, category name, and due date.
  3. A trailing `Row` displaying the bill amount and a "Mark as Paid" action button.
  Because the text column was not wrapped in an `Expanded` widget and the trailing action widgets lacked flexible sizing, longer bill titles or larger currency strings pushed the rightmost edge beyond screen bounds.
- **The Technical Solution**:
  - Wrapped the title and date column in an `Expanded` widget (`flex: 1`).
  - Added `overflow: TextOverflow.ellipsis` and `maxLines: 1` to prevent text expansion from forcing sibling widgets off-screen.
  - Set `mainAxisSize: MainAxisSize.min` on the trailing action container.
  - Verified layout responsiveness across various device widths (320dp, 360dp, 400dp, 440dp), completely resolving the overflow while preserving the UI design.

---

### Challenge 3: "Black Screen" on Pushed Routes in More Hub Navigation
- **The Problem**:
  When users opened the **More Hub** and navigated to secondary screens (such as Analytics, Financial Calendar, or Goals), the destination screens occasionally rendered as a solid black screen with no content or navigation bar.
- **The Root Cause**:
  Investigation revealed two contributing factors:
  1. **Missing Scaffold / Detached Theme**: Certain sub-screens were pushed via `Navigator.push` using an asynchronous context where the parent `ThemeData` was temporarily unresolved, causing the rendering pipeline to paint default black background pixels.
  2. **Uncaught Asynchronous Exception**: In the destination screen's `initState`, a database future threw an unhandled null exception when accessing a newly added column before migration, causing the Flutter framework to halt widget building before painting the first frame.
- **The Technical Solution**:
  - Enclosed all secondary screens in robust top-level `Scaffold` widgets with explicit background colors linked to `Theme.of(context).scaffoldBackgroundColor`.
  - Added `try-catch` blocks and `ConnectionState` checks inside asynchronous data fetchers, displaying an informative loading spinner or error fallback card if an exception occurs during data retrieval.
  - Implemented database migrations with default column values to guarantee non-null data initialization.

---

### Challenge 4: Indian Bank SMS Parsing Diversity & Duplicate Prevention
- **The Problem**:
  Unlike international standards, Indian banks do not follow a unified SMS template. Words for debit vary widely (`debited`, `spent`, `paid to`, `withdrawn`, `purchase at`, `transferred`), and merchant names are formatted differently across institutions (e.g., `POS 4521 SWIGGY BANGALORE`, `VPA swiggy@icici`, `Info*Zomato Order`). Furthermore, users scanning their inbox multiple times risked creating duplicate transaction records.
- **The Root Cause**:
  A single generic regex pattern could not handle the phrasing variations across 10+ major banking networks (HDFC, SBI, ICICI, Axis, Kotak, etc.).
- **The Technical Solution**:
  - Built a multi-stage regex pipeline in `SmsParser`:
    1. Early spam gate checking for OTPs and marketing phrases.
    2. Multi-currency regex matching `Rs.`, `INR`, and `₹`.
    3. Separate regex sets for debit and credit identification.
    4. Merchant cleaner stripping POS codes, VPA prefixes, and trailing reference strings.
  - Engineered a **two-tier duplicate detection system**:
    - **Tier 1 (Exact Reference Match)**: Uses indexed `referenceId` (UPI RRN, UTR, Txn ID) with an $O(\log N)$ SQLite seek.
    - **Tier 2 (Temporal Fuzzy Match)**: If reference ID is absent (common in POS card swipes), matches against existing records with identical amount, matching category, and a timestamp within a $\pm 10$-minute window.

---

### Challenge 5: Continuous Multi-Day Date Range Highlighting in Custom Calendar
- **The Problem**:
  Standard calendar components in Flutter support single-date selection out of the box, but financial tracking requires multi-day period analysis (e.g., viewing cash flow from the 5th to the 20th). Standard implementations often rendered disconnected circular highlights on each day rather than a smooth, continuous highlight bar across the selected date range.
- **The Root Cause**:
  `table_calendar`'s default `CalendarBuilders` render individual square or circular cells without awareness of whether adjacent cells belong to the same active selection range.
- **The Technical Solution**:
  Implemented custom calendar day builders that inspect `_rangeStart`, `_rangeEnd`, and intermediate dates:
  - **Start Date**: Decorated with rounded left corners (`BorderRadius.horizontal(left: Radius.circular(20))`).
  - **Intermediate Dates**: Decorated with rectangular background fills without corner rounding.
  - **End Date**: Decorated with rounded right corners (`BorderRadius.horizontal(right: Radius.circular(20))`).
  - The calendar dynamically recalculates total income, expenses, and net cash flow for the selected range, updating the summary header and filtered transaction list below.

---

## 2. Production Roadmap & Future Scope

Below is the structured roadmap for future enhancements, designed to guide architectural discussions in technical reviews:

```mermaid
flowchart TD
    Current["Current: Offline SQLite v3 + Regex SMS Detection"] --> Phase1["Phase 1: Advanced Intelligence & Security"]
    Current --> Phase2["Phase 2: Data Portability & Reporting"]
    Current --> Phase3["Phase 3: Optional Zero-Knowledge Cloud Sync"]

    Phase1 --> P1A["On-Device ML Categorization (TensorFlow Lite)"]
    Phase1 --> P1B["Biometric Authentication (Fingerprint / Face ID)"]

    Phase2 --> P2A["PDF & Excel Financial Statement Generation"]
    Phase2 --> P2B["Splitwise-Style Group Bill Splitting"]

    Phase3 --> P3A["E2E Encrypted Sync (AES-256-GCM)"]
    Phase3 --> P3B["CRDT Conflict Resolution Engine"]
```

### 1. On-Device Machine Learning Categorization (TensorFlow Lite)
- **Current State**: Rule-based heuristic classification matching merchant keywords against categorized dictionaries.
- **Planned Upgrade**: Train an on-device NLP text classification model using TensorFlow Lite (`tflite_flutter`). The model will run locally on the phone's Neural Processing Unit (NPU) to classify ambiguous or unseen merchant names with over 95% accuracy, without sending transaction text to external cloud APIs.

### 2. Biometric Authentication (`local_auth`)
- **Current State**: Privacy eye toggle to mask monetary figures in public.
- **Planned Upgrade**: Integrate the `local_auth` package to require Fingerprint or Face ID authentication upon application launch and before accessing sensitive areas like Backup/Restore or Settings.

### 3. PDF & Excel Financial Statement Export
- **Current State**: Structured JSON backups and standard CSV exports.
- **Planned Upgrade**: Implement formatted PDF generation using the `pdf` and `printing` packages. Reports will include monthly executive summaries, category pie chart graphics, and itemized transaction tables for tax filing and personal accounting.

### 4. Splitwise-Style Shared Expense Splitting
- **Current State**: Individual personal expense tracking.
- **Planned Upgrade**: Add a shared expense ledger allowing users to split restaurant bills, rent, or group trip expenses with contacts. The module will track who owes whom, calculate settled balances, and generate reminder notifications.

### 5. Optional Zero-Knowledge End-to-End Encrypted Cloud Sync
- **Current State**: 100% offline local SQLite storage.
- **Planned Upgrade**: For users desiring multi-device synchronization (e.g., across a phone and tablet), implement a cloud synchronization layer:
  - Data encrypted client-side using **AES-256-GCM** with a key derived from the user's master passphrase via `Argon2id`.
  - The remote server stores only encrypted ciphertext blobs.
  - Conflict resolution managed using **Conflict-Free Replicated Data Types (CRDTs)** or vector clocks to guarantee consistent state across devices without data loss.
