# 08. Technical Interview Preparation: 60+ Questions & Answers

This document serves as an exhaustive interview preparation handbook for the **Flutter Expense Tracker** project. The questions cover Flutter fundamentals, state management, SQLite internal architecture, Android native bridging, SMS parsing regex engines, security considerations, and production problem-solving.

---

## Category A: Flutter & Dart Fundamentals (10 Questions)

### Q1. What is the difference between `StatelessWidget` and `StatefulWidget` in Flutter, and where did you use each in this project?
**Answer:**
- A `StatelessWidget` is immutable. Its visual representation depends solely on configuration arguments passed to its constructor. It does not hold internal mutable state and builds only once unless rebuilt by its parent. In this project, stateless widgets are used for static components such as category badges, custom icon avatars, empty-state placeholder cards, and static list tiles.
- A `StatefulWidget` maintains a companion `State` object that persists across widget rebuilds. When `setState()` is invoked, the framework marks the element as dirty and schedules a frame to re-execute the `build()` method. In this project, `StatefulWidget` is used for screens with interactive lifecycles, such as [dashboard_tab.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/dashboard_tab.dart) (for privacy eye toggling and async data loading), [transactions_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/transactions_screen.dart) (for live search and category filtering), and [financial_calendar_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/financial_calendar_screen.dart) (for continuous date range selection).

---

### Q2. Can you explain the Flutter Widget Tree, Element Tree, and RenderObject Tree?
**Answer:**
Flutter maintains three distinct trees:
1. **Widget Tree**: Lightweight, immutable blueprint of the UI configuration. Created and destroyed frequently at near-zero CPU cost.
2. **Element Tree**: The structural skeleton and lifecycle manager that binds widgets to their rendered counterparts. Elements hold references to both the widget and its `RenderObject`. When a widget changes, Flutter uses `canUpdate(Widget old, Widget new)` (checking runtime type and key) to reuse elements instead of rebuilding them.
3. **RenderObject Tree**: The heavy rendering pipeline responsible for layout calculation (measuring sizes and constraints), painting pixels onto the canvas, and hit-testing gestures. By reusing elements and RenderObjects when widgets change, Flutter consistently achieves 60–120 FPS performance.

---

### Q3. Why did you use `WidgetsFlutterBinding.ensureInitialized()` in `main()`?
**Answer:**
`WidgetsFlutterBinding` is the concrete binding between the Flutter engine and the native platform host. Calling asynchronous operations (such as initializing SQLite database paths with `DatabaseService.instance.database` or setting up notification channels with `flutter_local_notifications`) before `runApp()` requires binary messaging across Flutter's platform channels. Calling `ensureInitialized()` ensures the binary communication channels with the underlying platform (Android) are fully established before executing asynchronous initialization code.

---

### Q4. What is the difference between `mainAxisAlignment` and `crossAxisAlignment` in a Flex widget (Row/Column)?
**Answer:**
- **Main Axis**: The primary direction of layout. For a `Row`, the main axis is horizontal ($X$ axis); for a `Column`, it is vertical ($Y$ axis). `mainAxisAlignment` controls spacing along this primary flow (e.g., `spaceBetween`, `center`, `start`).
- **Cross Axis**: The perpendicular axis. For a `Row`, it is vertical; for a `Column`, it is horizontal. `crossAxisAlignment` controls alignment across the opposite direction (e.g., `stretch`, `center`, `baseline`).

---

### Q5. How did you resolve the `RenderFlex overflowed by 5.8 pixels` issue on the Bills screen?
**Answer:**
The overflow was caused by an unconstrained horizontal `Row` in the bill reminder card containing:
1. A category icon avatar (`40px`).
2. A bill title and due date text column.
3. An amount text and a "Mark as Paid" action chip.

Because the title and amount strings had fixed constraints and did not allow flexible wrapping or shrinking, long titles combined with currency amounts pushed the rightmost action chip beyond the available screen width.
**The Fix:**
- Wrapped the middle text column in an `Expanded` widget with `flex: 1` and applied `TextOverflow.ellipsis` with `maxLines: 1` to the bill title.
- Used `MainAxisSize.min` on trailing action widgets.
- Ensured flexible sizing across different screen widths, resolving the overflow while preserving the layout design.

---

### Q6. What is the purpose of `const` constructors in Flutter widgets?
**Answer:**
Marking a widget constructor as `const` allows Dart to instantiate the widget at compile time as a canonical instance stored in constant memory. During rebuilds, Flutter detects that the widget reference has not changed and short-circuits subtree diffing entirely, skipping rebuilding of that branch in the Element and RenderObject trees. In this project, `const` is used for icons, static paddings, borders, text styles, and spacer widgets.

---

### Q7. How does Dart's asynchronous event loop work (Microtasks vs Event Queue)?
**Answer:**
Dart is single-threaded and executes code using an event loop with two queues:
1. **Microtask Queue**: High-priority internal tasks (e.g., `scheduleMicrotask()`, immediate future completions). The event loop processes every item in the microtask queue before handling any item from the event queue.
2. **Event Queue**: External events, including I/O operations, disk reads (SQLite), native platform channel responses, timers, and user touch gestures.
When `await DatabaseService.instance.getTransactions()` is called, the current function pauses, yields execution back to the event loop, and resumes on the next cycle once SQLite returns its data.

---

### Q8. What is the difference between `ListView.builder` and a standard `SingleChildScrollView` with a `Column`?
**Answer:**
- `SingleChildScrollView` with a `Column` renders all child widgets in memory at once, regardless of whether they are visible on screen. With 500 transactions, this causes memory spikes and frame drops during scrolling.
- `ListView.builder` uses lazy loading (windowing/virtualization). It creates and measures only the widgets currently visible within the viewport (plus a small cache extent). As the user scrolls, off-screen items are disposed or recycled, maintaining a constant memory footprint ($O(1)$ visible items rather than $O(N)$).

---

### Q9. What are Keys in Flutter, and when are they necessary?
**Answer:**
A `Key` uniquely identifies a widget in the Element Tree. Keys are necessary when modifying, reordering, or removing elements from a collection of stateful widgets that share the same runtime type (e.g., swiping to dismiss a transaction item or reordering bills). Without keys, the Element tree may match widgets to the wrong state object based purely on index position, causing visual bugs. In this project, `ValueKey(transaction.id)` is used in list items.

---

### Q10. How does Flutter achieve 60-120 FPS performance compared to hybrid frameworks like React Native?
**Answer:**
- **React Native**: Uses a JavaScript bridge to translate JS code into native OEM widgets (e.g., `UIView` on iOS, `android.widget.TextView` on Android). Marshaling serialized JSON across this bridge can introduce overhead during heavy animations or fast scrolling.
- **Flutter**: Bypasses platform OEM widgets entirely. It compiles Dart code directly to native ARM machine code using an Ahead-of-Time (AOT) compiler. It renders every pixel directly onto an Android `SurfaceView` using Impeller/Skia graphics engines. Because there is no JavaScript runtime or serialization bridge, rendering overhead is minimized.

---

## Category B: State Management & Architecture (10 Questions)

### Q11. Which state management approach is used in this project and why?
**Answer:**
This project utilizes a pragmatic, low-overhead state management architecture combining:
1. **Scoped `StatefulWidget` & `setState()`**: Used for screen-specific local state (form inputs, filters, date pickers, tab switches).
2. **Service Singletons**: Centralized business logic in dedicated service classes (`DatabaseService`, `AlertAndNotificationService`, `BackupService`, `SmsDetectorService`).
3. **`ValueNotifier` & Asynchronous Callbacks**: For reactive updates where lightweight observables are needed without importing large third-party state frameworks.
This localizes rebuilds, keeps the dependency tree clean, and ensures fast app boot times.

---

### Q12. Why did you not use Provider, Riverpod, Bloc, or Redux?
**Answer:**
The project was designed around a clean, self-contained architecture with minimal third-party dependencies. For an offline-first expense tracker, the primary state layer is the **SQLite database**. Introducing heavy frameworks like BLoC or Redux would add boilerplate (events, states, reducers) without providing substantial benefits over clean service abstractions and scoped stateful widgets. However, because business logic is cleanly segregated into the `services/` layer, migrating to Riverpod or BLoC in the future would require updating only the presentation layer.

---

### Q13. What is the Service Pattern, and how is it used in this codebase?
**Answer:**
The Service Pattern encapsulates business logic, hardware interaction, and persistence into dedicated, domain-specific classes outside the UI layer. 
In this project:
- `DatabaseService` manages SQLite queries and connection lifecycles.
- `SmsParser` handles regex extraction of financial SMS data.
- `CategoryClassifier` encapsulates merchant categorization rules.
- `BackupService` handles JSON export, import, and safety snapshots.
Widgets only request and render data; they never execute raw SQL or parse strings directly.

---

### Q14. How does the Singleton Pattern benefit `DatabaseService`?
**Answer:**
SQLite allows a single connection pool per database file. If multiple instances of `DatabaseService` were created across screens, concurrent operations could lead to database locking (`sqlite3.OperationalError: database is locked`), race conditions, and memory leaks. By using `DatabaseService._init()` with a private constructor and a single static instance, all screens share one managed connection pool.

---

### Q15. How do you handle asynchronous data loading in the UI without freezing frames?
**Answer:**
1. Asynchronous operations run via Dart Futures (`async`/`await`), yielding execution back to the event loop so the UI rendering thread is not blocked.
2. In `StatefulWidget` classes, async operations are initiated in `initState()` or user-triggered event handlers, showing a progress indicator while waiting.
3. Database queries use selective `LIMIT` and indexed `WHERE` clauses to keep execution times under 5 milliseconds.

---

### Q16. How do you pass data between screens in this project?
**Answer:**
1. **Constructor Injection**: When opening [transaction_form_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/transaction_form_screen.dart) for editing, the existing `Transaction` entity is passed directly via the constructor.
2. **`Navigator.push` Return Values**: Forms return a boolean or updated object to the caller when popped (`Navigator.pop(context, true)`). The calling screen awaits this result and refreshes its state if changes occurred:
   ```dart
   final updated = await Navigator.push(...);
   if (updated == true) _loadTransactions();
   ```

---

### Q17. How does the app handle lifecycle states when returning from the background?
**Answer:**
When an external transaction occurs or the app is resumed after a user approves SMS permissions in Android Settings, the screen lifecycle triggers data reloads. In screens observing app lifecycle events via `WidgetsBindingObserver`, `didChangeAppLifecycleState(AppLifecycleState state)` detects `AppLifecycleState.resumed` and triggers a data refresh.

---

### Q18. How is the 50/30/20 budget state calculated and updated?
**Answer:**
The state calculation runs through a 4-step pipeline:
1. Fetch the user's monthly income $S$ from `salary_plans` in SQLite.
2. Calculate caps: Needs ($50\%$), Wants ($30\%$), Savings ($20\%$).
3. Aggregate actual expenses for the month grouped by category.
4. Sum spending into the three buckets based on category classification rules, calculating percentage consumed and remaining balance for each bucket.

---

### Q19. How did you resolve the "Black Screen" issue when navigating from the More Hub?
**Answer:**
The black screen occurred on pushed routes due to two factors:
1. **Missing Theme InheritedWidget Context**: A route was pushed using a detached context that lacked access to `Theme.of(context)` and `MaterialLocalizations`, resulting in an unrendered dark canvas.
2. **Uncaught Async Exceptions**: An asynchronous initialization method failed silently without a try-catch block, leaving the screen stuck before building its initial frame.
**The Fix:**
- Ensured all pushed routes are enclosed in standard `Scaffold` widgets with fallback background colors derived from `Theme.of(context).scaffoldBackgroundColor`.
- Added error boundary handling with fallback error widgets when async loading encounters exceptions.

---

### Q20. How do you ensure immutability in your data models?
**Answer:**
All model fields (e.g., in `Transaction`, `BillReminder`, `CategoryBudget`) are declared `final`. Once created, an instance cannot have its fields mutated directly. Updates are performed through the `copyWith()` method, which instantiates a new object with updated values while preserving unchanged properties:
```dart
Transaction copyWith({String? title, double? amount, ...}) {
  return Transaction(
    id: this.id,
    title: title ?? this.title,
    amount: amount ?? this.amount,
    ...
  );
}
```

---

## Category C: Local Database & SQLite (10 Questions)

### Q21. Why did you choose SQLite over NoSQL alternatives like Hive or Isar?
**Answer:**
Financial data is relational and aggregation-heavy. Operations such as:
- Calculating monthly cash flows (`SUM(amount) WHERE date BETWEEN ...`),
- Grouping expenses by category for pie charts,
- Verifying category budget caps upon transaction insertion,
are native, highly optimized $O(\log N)$ relational operations in SQL. NoSQL object stores require loading entire datasets into Dart memory and iterating through them manually, which increases RAM usage and introduces potential data inconsistencies.

---

### Q22. How does the `onUpgrade` database migration mechanism work in `DatabaseService`?
**Answer:**
`sqflite` tracks database versions in the SQLite user-version pragma (`PRAGMA user_version`).
When `openDatabase()` is called with a version number higher than the file's current version, `onUpgrade(Database db, int oldVersion, int newVersion)` executes:
- Incremental `if (oldVersion < 2)` blocks add new tables (e.g., `salary_plans`, `financial_goals`).
- `if (oldVersion < 3)` blocks add new columns using `ALTER TABLE` and create performance indices.
This sequential migration strategy preserves existing user data across app updates.

---

### Q23. What are the 5 database indices in this project, and why were they chosen?
**Answer:**
In Schema Version 3, five B-tree indices were added:
1. `idx_transactions_date ON transactions(date)`: Accelerates monthly summaries and calendar range queries.
2. `idx_transactions_category ON transactions(category)`: Speeds up category-specific spending calculations.
3. `idx_transactions_ref_id ON transactions(referenceId)`: Optimizes SMS duplicate detection from $O(N)$ table scans to $O(\log N)$ seeks.
4. `idx_budgets_month_year ON category_budgets(month, year)`: Fast lookup of active monthly category limits.
5. `idx_bills_due_date ON bill_reminders(dueDate)`: Accelerates querying upcoming unpaid bills in chronological order.

---

### Q24. How do you prevent SQL injection in SQLite within Flutter?
**Answer:**
Never concatenate raw strings into SQL statements (e.g., avoiding `'WHERE category = ' + input`). Instead, use parameterized queries with positional `?` placeholders provided by `sqflite`:
```dart
await db.rawQuery(
  'SELECT * FROM transactions WHERE category = ? AND amount > ?',
  [categoryName, minAmount],
);
```
The SQLite engine handles escaping and treats parameters strictly as data values, preventing SQL injection vulnerabilities.

---

### Q25. How do you handle database transactions (ACID) during backup restoration?
**Answer:**
Restoring a backup involves truncating multiple tables and inserting hundreds of records. If an app crash or error occurs mid-way, the database could be left in an inconsistent state. To prevent this, the entire restore process is wrapped in an atomic transaction:
```dart
await db.transaction((txn) async {
  await txn.delete('transactions');
  await txn.delete('category_budgets');
  // insert all records...
});
```
If any error occurs, SQLite automatically triggers a `ROLLBACK`, leaving the pre-restore state intact.

---

### Q26. How are `DateTime` and `bool` types stored in SQLite?
**Answer:**
SQLite does not have dedicated `DATETIME` or `BOOLEAN` types:
- **DateTime**: Stored as `TEXT` using ISO-8601 UTC strings (`2026-11-23T14:30:00.000Z`). This allows chronological sorting and filtering using standard SQL string comparisons and `BETWEEN` operators.
- **Boolean**: Stored as `INTEGER` where `0 = false` and `1 = true`. In Dart models, conversion is handled in `fromMap` (`map['isPaid'] == 1`) and `toMap` (`isPaid ? 1 : 0`).

---

### Q27. What is the execution flow when a new transaction is inserted?
**Answer:**
1. The UI passes a `Transaction` object to `DatabaseService.instance.insertTransaction(transaction)`.
2. The model's `toMap()` serializes fields into a SQLite map.
3. The row is inserted into the `transactions` table.
4. If the record is an expense and not excluded from budgets, `AlertAndNotificationService().checkBudgetThresholds(category, amount)` is triggered.
5. The service queries the category's monthly limit and spending to evaluate alert thresholds ($75\%$, $90\%$, $100\%$).
6. If a threshold is crossed, a local notification is dispatched and logged.
7. The database row ID is returned to the UI.

---

### Q28. How does the app handle database corruption or recovery?
**Answer:**
Before running destructive operations (such as restoring from a JSON backup), `BackupService` creates a safety copy of the database file: `expense_tracker_pre_restore_safety.db`. If restoration encounters an unrecoverable parsing error, the system restores the safety copy, preventing data loss.

---

### Q29. How does SQLite perform when the transaction history grows to tens of thousands of records?
**Answer:**
SQLite is designed to handle gigabytes of data. With the 5 B-tree indices in place, index seeks execute in $O(\log N)$ time. At 50,000 transactions, a date-range query takes less than 10 milliseconds on modern mobile storage. UI rendering remains fast because `ListView.builder` virtualizes on-screen widgets rather than loading the entire dataset into memory.

---

### Q30. Where is the SQLite database file located physically on an Android device?
**Answer:**
The file is stored at:
```text
/data/data/com.example.expense_tracker/databases/expense_tracker.db
```
This directory is protected by Android's Linux UID sandbox and is accessible only to the application.

---

## Category D: Android Native Integration & SMS (10 Questions)

### Q31. How does the SMS parsing engine detect financial transactions?
**Answer:**
The pipeline in `SmsParser` evaluates messages in stages:
1. **Spam & OTP Gate**: Discards non-financial messages containing keywords like `otp`, `verification code`, `one time password`, or `loan offer`.
2. **Amount Regex**: Extracts currency values preceded by `Rs.`, `INR`, or `₹`.
3. **Debit vs Credit Classifier**: Identifies spending (`debited`, `spent`, `paid`) vs income (`credited`, `received`, `salary`).
4. **Merchant Extraction**: Extracts beneficiary names following markers like `paid to`, `at`, `vpa`, or UPI handles (`@`).
5. **Bank Header Mapping**: Identifies the sending institution by matching SMS sender prefixes (e.g., `HDFCBK`, `SBIINB`) against known bank sender dictionaries.
6. **Reference ID Extraction**: Extracts UPI reference numbers, RRNs, or UTRs for duplicate prevention.

---

### Q32. How do you prevent duplicate transactions when scanning the SMS inbox multiple times?
**Answer:**
The system uses a **two-tier duplicate detection strategy**:
- **Tier 1 (Exact Reference Match)**: When an SMS contains an extracted reference number (UPI RRN, UTR, or Txn ID), the system queries `SELECT id FROM transactions WHERE referenceId = ?`. If a match is found, the transaction is skipped.
- **Tier 2 (Temporal Fuzzy Match)**: If no reference ID is present (e.g., some POS card swipe alerts), the system checks for existing records with the same amount, matching category, and a timestamp within a $\pm 10$-minute window.

---

### Q33. Why did you use on-demand SMS inbox scanning instead of an unkillable background service?
**Answer:**
1. **Battery & System Health**: Persistent background services consume RAM and battery, and modern Android versions frequently terminate background daemons.
2. **User Transparency & Privacy**: On-demand scanning gives users explicit control over when their inbox is checked.
3. **Reliability**: Querying the SMS content provider via `SmsQuery` on demand reliably recovers transactions across the last 30+ days without depending on background service uptime.

---

### Q34. What Android permissions are declared, and why?
**Answer:**
- `READ_SMS`: To query the device SMS content provider for financial transaction alerts.
- `RECEIVE_SMS`: For real-time detection of incoming transaction alerts.
- `POST_NOTIFICATIONS`: Required on Android 13+ (API 33+) to display budget warning notifications.
- `SCHEDULE_EXACT_ALARM`: Required on Android 12+ (API 31+) to trigger bill reminders at exact user-specified times.
- `RECEIVE_BOOT_COMPLETED`: To reschedule pending bill reminder alarms after the device restarts.

---

### Q35. Why is `android.permission.INTERNET` omitted from `AndroidManifest.xml`?
**Answer:**
Omission of the internet permission is a deliberate privacy feature. Without this permission, the application cannot establish network sockets, guaranteeing that sensitive financial data and SMS text cannot be transmitted off the device.

---

### Q36. What is a Flutter `MethodChannel`, and why was it implemented in `MainActivity.kt`?
**Answer:**
A `MethodChannel` provides bi-directional asynchronous communication between Flutter Dart code and platform-specific native code (Kotlin/Java on Android).
In this project, a custom channel named `com.example.expense_tracker/saf` was implemented in `MainActivity.kt` to trigger Android's Storage Access Framework (SAF) file pickers (`ACTION_CREATE_DOCUMENT` and `ACTION_OPEN_DOCUMENT`). This allows users to select external backup locations while complying with Android 11+ Scoped Storage restrictions.

---

### Q37. What is Android Scoped Storage, and how does it affect local file operations?
**Answer:**
Introduced in Android 10 (API 29) and enforced in Android 11 (API 30+), Scoped Storage isolates app file storage. Apps can freely read and write only within their internal sandbox directories (`/data/data/<package>/`). Direct access to arbitrary shared storage paths (`/sdcard/`) is prohibited. By using the Storage Access Framework (SAF) via native Kotlin channels, the app requests user-granted URIs (`content://...`) to save and restore backup files cleanly.

---

### Q38. How does `flutter_local_notifications` schedule alarms that fire while the phone is in Doze Mode?
**Answer:**
Standard Android timers (`Handler`, `postDelayed`) are paused when the device enters deep sleep (Doze Mode). `flutter_local_notifications` uses Android's `AlarmManager.setExactAndAllowWhileIdle()` via `androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle`. This grants a temporary system wake-lock, allowing the alarm to trigger at the exact scheduled time even when the screen is off and the device is idle.

---

### Q39. Can this app read transaction data directly from Google Pay, PhonePe, or Paytm?
**Answer:**
**No, that is technically impossible.** Android's Linux kernel enforces application sandbox isolation. Each app runs under its own distinct Linux UID. A third-party app cannot read another app's private SQLite databases, shared preferences, or memory space. The only supported mechanism for detecting transactions from UPI apps is parsing the official SMS alerts generated by the underlying banks.

---

### Q40. What is Core Library Desugaring, and why is it configured in `build.gradle.kts`?
**Answer:**
Modern Java features (such as `java.time` Instant, ZonedDateTime) were introduced in Java 8 and Android API 26. Devices running older Android versions (API 24 or 25) lack these native system classes. Core Library Desugaring (`desugar_jdk_libs:2.1.4`) backports these modern Java APIs into the application APK during Gradle compilation, ensuring plugins that rely on `java.time` (such as `flutter_local_notifications`) run reliably on older devices.

---

## Category E: Security, Privacy & Offline Architecture (10 Questions)

### Q41. How does this application protect user privacy compared to cloud-based expense apps?
**Answer:**
1. **Local-First Persistence**: Financial records are stored exclusively in an on-device SQLite database.
2. **Zero Network Egress**: The application does not declare `android.permission.INTERNET`, preventing any data transmission off the device.
3. **No Cloud Analytics / Trackers**: The app includes no third-party tracking or advertising SDKs.
4. **UI Privacy Masking**: A privacy toggle masks sensitive balance and transaction figures when the app is used in public environments.

---

### Q42. How are backup files protected during export and restore?
**Answer:**
1. **User-Controlled Destinations**: Backups are written directly to user-chosen storage locations via the Storage Access Framework (SAF).
2. **Pre-Restore Safety Snapshots**: Before overwriting the database during a restore, a complete snapshot is created (`expense_tracker_pre_restore_safety.db`). If parsing fails, the snapshot is restored.
3. **Format Validation**: The backup parser verifies metadata headers, version tags, and schema structure before modifying the database.

---

### Q43. What happens to the user's financial data if the application is uninstalled?
**Answer:**
Because SQLite data resides within Android's private internal storage (`/data/data/com.example.expense_tracker/`), uninstalling the app causes the operating system to delete the internal directory and its database file. Users are encouraged to export periodic backups via the Settings screen to preserve their data across uninstalls or device transfers.

---

### Q44. If you were required to implement cloud sync in a future version, how would you maintain security?
**Answer:**
By implementing a **Zero-Knowledge End-to-End Encrypted (E2EE) architecture**:
1. Derive an AES-256-GCM encryption key on the device using a master passphrase passed through `Argon2id` with a local salt.
2. Encrypt transaction details, amounts, and metadata on the device prior to transmission.
3. The cloud backend (e.g., PostgreSQL / Go / Node.js) would receive and store only encrypted ciphertext blobs. Even in the event of a server breach, user financial records remain unreadable without the on-device key.

---

### Q45. How does the app prevent unauthorized viewing when lending a phone to a friend?
**Answer:**
The dashboard includes an **eye toggle button** that activates privacy masking. When toggled, all balance totals, cash flows, and transaction list amounts are masked with `••••••`. In addition, biometric authentication (Fingerprint / Face Unlock via `local_auth`) is planned as an upcoming security enhancement.

---

### Q46. Can a malicious app on the same device steal the `expense_tracker.db` file?
**Answer:**
On standard, non-rooted Android devices, **no**. Android's Linux kernel isolates each application within its own sandbox. A process running under UID `u0_a150` cannot access directory `/data/data/com.example.expense_tracker/` owned by UID `u0_a142`. Only on rooted devices where root privileges are granted to unauthorized apps could the sandbox boundary be bypassed.

---

### Q47. How are user-defined categorization rules secured?
**Answer:**
User-defined rules are stored locally in the `merchant_rules` table within the encrypted app sandbox. They are never shared externally, and they can be cleared, modified, or exported at any time via the Settings and Backup interfaces.

---

### Q48. How are bank account numbers handled in parsed SMS messages?
**Answer:**
The `SmsParser` avoids storing full account numbers. Bank alerts typically contain only masked numbers (e.g., `A/C ending XX4521`). The parser stores only this masked string for identification purposes and discards all non-transactional metadata.

---

### Q49. What is the security advantage of using JSON over binary binary formats for backups?
**Answer:**
JSON is human-readable and transparent. Users can open their exported backup in any text editor to verify that it contains only their transaction records, budgets, and categories. It introduces no proprietary binary blobs, facilitating easy inspection and auditing.

---

### Q50. How does the app handle Android 13+ notification permissions?
**Answer:**
On Android 13 (API 33) and above, notification display requires the runtime permission `POST_NOTIFICATIONS`. The app requests this permission gracefully when the user first schedules a bill reminder or configures a category budget, explaining that notifications are used solely for local budget warnings and bill due-date alerts.

---

## Category F: Project-Specific Implementation & Problem Solving (10+ Questions)

### Q51. Explain the 50/30/20 salary envelope budgeting logic implemented in `budget_screen.dart`.
**Answer:**
1. The user inputs their monthly salary into a dedicated configuration sheet.
2. The model allocates the salary into three macro buckets:
   - **50% Needs**: Housing, utilities, groceries, healthcare.
   - **30% Wants**: Dining out, entertainment, shopping, subscriptions.
   - **20% Savings**: Investments, emergency funds, debt repayment.
3. When transactions are logged, the app maps each category to its respective envelope and calculates:
   - Total spent per envelope.
   - Percentage of envelope consumed.
   - Remaining balance for the month.
4. Visual indicators alert the user if discretionary spending ("Wants") exceeds its 30% allocation.

---

### Q52. How does the Category Classifier prioritize between user rules and default dictionaries?
**Answer:**
The classifier follows a two-tier hierarchy:
1. **Tier 1 (User Defined Rules)**: Queries the `merchant_rules` table in SQLite for the merchant string. If the user previously classified a merchant (e.g., mapping "Swiggy" to "Work Expense" instead of "Food & Dining"), the user rule takes precedence.
2. **Tier 2 (Built-in Dictionaries)**: If no user rule exists, the classifier matches against built-in keyword dictionaries covering food, groceries, fuel, shopping, bills, entertainment, and healthcare.
3. **Fallback**: If no match is found, the transaction is categorized as `"Other"`, allowing the user to assign a category manually.

---

### Q53. How did you implement continuous multi-day range selection on the Financial Calendar screen?
**Answer:**
Using `table_calendar`, the screen configures range selection parameters:
- Maintains two state variables: `_rangeStart` and `_rangeEnd`.
- When a user taps a date, it sets `_rangeStart`. When a second date is tapped, it sets `_rangeEnd`.
- A custom calendar builder highlights all intermediate dates with a continuous rounded background pill.
- The UI filters the transaction list below to show transactions where `date >= _rangeStart` and `date <= _rangeEnd`, computing total income, expense, and net cash flow for the selected window.

---

### Q54. How did you optimize `fl_chart` rendering in the Reports screen?
**Answer:**
1. **Pre-Aggregated Data**: The UI never passes raw transaction lists to chart widgets. It executes SQL `GROUP BY` aggregate queries, supplying the chart with small, pre-computed summary lists (e.g., 6 monthly bar values or 8 category slices).
2. **Constrained Sizing**: Chart widgets are wrapped in fixed-aspect-ratio containers (`AspectRatio(aspectRatio: 1.5)`) to prevent unnecessary layout recalculations.
3. **Efficient Touch Callbacks**: Touch event handlers update a single integer state variable (`touchedIndex`), minimizing rebuild scope during touch interactions.

---

### Q55. How does the app calculate Month-over-Month (MoM) spending comparisons?
**Answer:**
1. Queries the database for total expenses in the current month ($E_{\text{current}}$).
2. Queries for total expenses in the previous calendar month ($E_{\text{prev}}$).
3. Evaluates percentage change:
   $$\Delta\% = \frac{E_{\text{current}} - E_{\text{prev}}}{E_{\text{prev}}} \times 100$$
4. If $E_{\text{prev}} == 0$, it handles the edge case gracefully by displaying `+100%` or `N/A`.
5. Renders a trend badge (green with down arrow if spending decreased; red with up arrow if spending increased).

---

### Q56. How do recurring bill reminders update when marked as paid?
**Answer:**
When the user taps **"Mark as Paid"**:
1. The app marks the current reminder record as paid (`isPaid = 1`).
2. If `recurrence == 'monthly'`, the system computes the next due date by advancing the month by 1 (handling year transitions from December to January).
3. It inserts a new `BillReminder` record for the upcoming cycle with `isPaid = 0`.
4. It reschedules the exact notification alarm with Android's `AlarmManager` for the new due date.

---

### Q57. What happens if an SMS format from a new or unlisted bank is encountered?
**Answer:**
The regex engine in `SmsParser` is written using general syntactic patterns rather than bank-specific hardcoded strings:
- The currency pattern detects any amount preceded by standard symbols (`Rs.`, `INR`, `₹`).
- Debit/credit classifications look for universal banking terminology (`debited`, `spent`, `credited`).
- If the bank header is unlisted, the parser assigns `"Unknown Bank"` while still successfully extracting the amount, date, and transaction type.
- The user can adjust or confirm the extracted details in the UI.

---

### Q58. How did you test the SMS parsing engine to ensure reliability?
**Answer:**
In [test/sms_parser_test.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/test/sms_parser_test.dart), a dedicated unit test suite evaluates the parser against real-world SMS templates from major Indian banks:
- HDFC Bank debit card and UPI messages.
- State Bank of India (SBI) YONO and UPI alerts.
- ICICI Bank credit card and ATM withdrawal texts.
- Axis Bank and Kotak Mahindra alerts.
- Negative test cases: OTP messages, promotional texts, balance inquiries.
All 37 project unit and integration tests pass cleanly.

---

### Q59. What design patterns are demonstrated across this project?
**Answer:**
1. **Singleton Pattern**: In `DatabaseService`, `SmsDetectorService`, and `AlertAndNotificationService` to guarantee single-instance resource management.
2. **Factory Method Pattern**: In all data models via `fromMap()` factory constructors.
3. **Repository / Service Pattern**: Decoupling database queries and business logic from UI widgets.
4. **Strategy Pattern**: In `CategoryClassifier` for rule-based categorization.
5. **Platform Channel Pattern**: In `MainActivity.kt` for native Kotlin SAF integration.

---

### Q60. If you had 3 more weeks to work on this app, what key enhancements would you prioritize?
**Answer:**
1. **On-Device Machine Learning (TFLite)**: Replace keyword-based classification with an on-device NLP model trained on Indian transaction datasets.
2. **Biometric App Lock**: Integrate `local_auth` for fingerprint and Face ID protection on app launch.
3. **PDF / Excel Financial Statement Export**: Generate formatted PDF reports with embedded charts for tax preparation.
4. **End-to-End Encrypted Cloud Backup**: Provide optional encrypted cloud synchronization to Google Drive or a private server.
5. **Splitwise-Style Bill Splitting**: Allow users to split shared expenses with friends and track settled balances.
