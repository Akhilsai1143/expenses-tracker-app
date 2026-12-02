# Part 2: Technologies Used

This document explains every technology, library, framework, and configuration used in the **Expense Tracker** project, based on actual source code and configuration files.

---

## 1. Core Framework & Language

### A. Flutter
* **What it is**: Google's open-source UI software development kit for building natively compiled applications from a single codebase.
* **Why it is used**: Provides a reactive framework, customizable widget catalog, fast development cycle, and high-performance graphics rendering without webview or OEM wrapper overhead.
* **Where it is used**: The entire application frontend ([lib/main.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/main.dart), all files in [lib/screens/](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/), [lib/widgets/](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/widgets/)).
* **How it interacts**: Communicates with the Dart VM, handles the widget tree lifecycle, paints UI frames, and uses platform channels (`MethodChannel`) to interact with native Android APIs.

### B. Dart (v3.4.0+)
* **What it is**: The client-optimized, object-oriented, strongly typed programming language powering Flutter.
* **Why it is used**: Provides sound null safety, pattern matching, records, mixins, ahead-of-time (AOT) compilation for production speed, and just-in-time (JIT) compilation for hot reload.
* **Where it is used**: All 22 Dart source files and 4 test files across the repository.
* **Key Language Features Utilized**:
  * Sound Null Safety (`String?`, `DateTime?`, `int?`).
  * Asynchronous Programming (`Future<T>`, `async`/`await`).
  * Functional Collection Operators (`.map()`, `.where()`, `.fold()`, `..sort()`).
  * Factory and Named Constructors (`fromMap()`, `toMap()`, `copyWith()`).

### C. Material Design 3
* **What it is**: Google’s design system for modern, accessible interfaces.
* **Why it is used**: Enabled via `useMaterial3: true` in [main.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/main.dart#L23) to provide modern elevation, tonal color schemes, rounded cards, and standardized navigation bars.
* **Custom Palette**: Uses an emerald seed (`Color(0xFF0D9488)`), primary slate (`Color(0xFF0F172A)`), and clean light background (`Color(0xFFF8FAFC)`).

---

## 2. Local Database & Persistence

### A. `sqflite: ^2.4.2`
* **What it is**: The official SQLite plugin for Flutter, providing an embedded relational database engine.
* **Why it is used**: Financial applications require structured schemas, fast relational queries, ACID transaction guarantees, and reliable local offline storage.
* **Where it is used**: [lib/services/database_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/database_service.dart).
* **Key Operations Implemented**:
  * Database creation (`openDatabase`, `onCreate`).
  * Incremental database migrations (`onUpgrade` with versioning up to v3).
  * CRUD queries (`db.insert`, `db.query`, `db.update`, `db.delete`).
  * Raw aggregation queries (`db.rawQuery` for monthly totals, category spending, daily cashflow).
  * Atomic transactions (`db.transaction(...)`) for atomic multi-table backup restorations.
  * Performance indexing (`CREATE INDEX IF NOT EXISTS`).

### B. `path: ^1.9.1`
* **What it is**: A cross-platform path manipulation library for Dart.
* **Why it is used**: Safely joins folder paths across different operating systems (Windows backslashes vs. Linux/Android forward slashes) without hardcoding separators.
* **Where it is used**: [lib/services/database_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/database_service.dart#L24) (`p.join(dbPath, 'expense_tracker.db')`).

---

## 3. Data Visualization & UI Enhancements

### A. `fl_chart: ^1.0.0`
* **What it is**: A powerful, customizable Flutter chart library.
* **Why it is used**: Visualizes monthly financial category breakdowns as interactive pie charts.
* **Where it is used**: [lib/screens/reports_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/reports_screen.dart#L240).
* **Implementation Details**:
  * Renders `PieChart` using `PieChartData`.
  * Dynamically maps positive category spending into `PieChartSectionData`.
  * Guards against zero and negative values to prevent rendering assertion failures.
  * Colors each slice according to the category's distinct palette in [AppCategory](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/models/app_category.dart).

### B. `intl: ^0.20.2`
* **What it is**: Internationalization and localization package providing date and number formatting.
* **Why it is used**: Standardizes date representation across screens and handles Indian Rupee currency formatting.
* **Where it is used**:
  * [lib/utils/currency_helper.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/utils/currency_helper.dart): Formats amounts (`NumberFormat.currency(symbol: '₹', decimalDigits: 2)`).
  * [lib/screens/financial_calendar_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/financial_calendar_screen.dart): Formats dates (`DateFormat('d MMM yyyy')`, `DateFormat('MMMM yyyy')`).
  * [lib/services/sms_parser.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/sms_parser.dart): Parses incoming bank SMS date strings (`dd-MM-yy`, `dd/MM/yyyy`).

---

## 4. Hardware & Operating System Integration

### A. `permission_handler: ^13.0.2`
* **What it is**: The standard Flutter plugin for checking and requesting Android and iOS runtime permissions.
* **Why it is used**: Android 6.0+ requires explicit runtime consent before reading SMS messages or posting notifications.
* **Where it is used**: [lib/services/sms_detector_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/sms_detector_service.dart#L42-L76).
* **Permissions Checked**:
  * `Permission.sms`: Checks whether the user granted SMS inbox access before triggering the scanner.

### B. `flutter_sms_inbox: ^1.0.5`
* **What it is**: A Flutter plugin to query the device's SMS inbox content provider on Android.
* **Why it is used**: Retrieves the most recent incoming SMS messages from the Android `Telephony.Sms.Inbox` database for parsing.
* **Where it is used**: [lib/services/sms_detector_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/sms_detector_service.dart#L79).
* **Usage**: `_smsQuery.querySms(kinds: [SmsQueryKind.inbox], count: limit)`.

### C. `flutter_local_notifications: ^23.0.3`
* **What it is**: Cross-platform plugin for displaying and scheduling local push notifications.
* **Why it is used**: Delivers bill due reminders and smart budget limit warnings without requiring a backend server or Firebase Cloud Messaging.
* **Where it is used**: [lib/services/alert_and_notification_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/alert_and_notification_service.dart).
* **Capabilities**:
  * Creates Android notification channels (`importance: Importance.high`, `priority: Priority.high`).
  * Schedules exact alarms (`zonedSchedule` with `AndroidScheduleMode.exactAllowWhileIdle`).
  * Reschedules alarms after device reboot via `RECEIVE_BOOT_COMPLETED`.

---

## 5. Data Export & Native Platform Channels

### A. `share_plus: ^13.3.1`
* **What it is**: Flutter community plugin for sharing content via the platform's native share sheet.
* **Why it is used**: Allows users to export their database backup JSON and transaction CSV files directly to Google Drive, WhatsApp, Gmail, or save them locally on their device.
* **Where it is used**: [lib/services/backup_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/backup_service.dart#L90-L125).

### B. `csv: ^8.0.0`
* **What it is**: A fast Dart CSV converter library.
* **Why it is used**: Encodes structured SQLite transaction rows into comma-separated value strings for opening in Excel or Google Sheets.
* **Where it is used**: [lib/services/backup_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/backup_service.dart#L84).

### C. Native Storage Access Framework (Kotlin `MethodChannel`)
* **What it is**: A custom 50-line platform channel implemented directly in [android/app/src/main/kotlin/com/example/expense_tracker/MainActivity.kt](file:///c:/Users/Conquerors/Desktop/expense_tracker/android/app/src/main/kotlin/com/example/expense_tracker/MainActivity.kt).
* **Channel Name**: `expense_tracker/file_picker`.
* **Method**: `pickJsonFile`.
* **Why it is used**: Third-party file picker packages (`file_picker 13.x`) pull heavy native dependencies (`jni`, `jni_flutter`, C++ CMake build scripts) that fail on Windows due to `MAX_PATH` limitations and AGP 8.3 resource bugs. By invoking Android's built-in `Intent.ACTION_OPEN_DOCUMENT`, the app picks and reads backup JSON streams natively with **zero third-party bloat**.

---

## 6. Android Platform & Gradle Configuration

* **Android Gradle Plugin (AGP)**: 8.x with Kotlin DSL (`build.gradle.kts`).
* **Java Compatibility**: Java 17 (`JavaVersion.VERSION_17`).
* **Kotlin JVM Target**: JVM 17 (`JvmTarget.JVM_17`).
* **Compile SDK**: 37 (Android 16 compatibility).
* **Core Library Desugaring**: `com.android.tools:desugar_jdk_libs:2.1.4` (enabled in `build.gradle.kts` to allow modern `java.time` APIs on older Android devices for notifications).
* **Android Manifest Permissions**:
  * `android.permission.READ_SMS`: Required to read bank transaction SMS messages upon user consent.
  * `android.permission.RECEIVE_SMS`: Enables SMS reception handling.
  * `android.permission.POST_NOTIFICATIONS`: Android 13+ requirement to display push notifications.
  * `android.permission.SCHEDULE_EXACT_ALARM`: Required for precise bill due notifications.
  * `android.permission.RECEIVE_BOOT_COMPLETED`: Reschedules active bill reminders when the device restarts.
  * **Zero Internet**: `android.permission.INTERNET` is intentionally omitted for privacy.

---

## 7. Testing & Quality Assurance Dependencies

* **`flutter_test`**: Unit and widget testing framework.
* **`flutter_lints: ^5.0.0`**: Recommended lint rules for Flutter code quality.
* **`sqflite_common_ffi: ^2.4.7`**: SQLite FFI implementation allowing unit tests to run SQLite in-memory databases on desktop development machines without an Android emulator.
