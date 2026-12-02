# 07. Comprehensive Feature Explanation

This document provides an exhaustive, feature-by-feature technical analysis of all 9 primary modules comprising the **Flutter Expense Tracker** application. It details the mathematical formulas, algorithmic state changes, UI interactions, database operations, and edge-case handling for each component.

---

## 1. Dashboard & Financial Overview

The Dashboard is the central command center of the application, implemented in [dashboard_tab.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/dashboard_tab.dart).

```mermaid
flowchart TD
    DB[("SQLite Database")] -->|"getMonthlySummary(month, year)"| D["Dashboard State"]
    D --> BC["Balance Overview Card (Income, Expense, Net)"]
    D --> PM["Privacy Eye Toggle (Obscure sensitive amounts)"]
    D --> QA["Quick Actions (SMS Scan, Add Expense, Add Income)"]
    D --> BS["Budget Snapshot (Top category consumption bars)"]
    D --> RT["Recent Transactions List (5 latest entries)"]
```

### Core Technical Elements:
1. **Financial Metrics Calculation**:
   $$\text{Net Balance} = \sum \text{Income} - \sum \text{Expenses}$$
   The dashboard runs an aggregate query over the active calendar month:
   ```sql
   SELECT 
       SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END) AS total_income,
       SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END) AS total_expense
   FROM transactions
   WHERE date BETWEEN ? AND ?;
   ```
2. **Privacy Masking ("Privacy Eye")**:
   Users often open financial trackers in public spaces. A toggle icon in the top header switches a boolean state flag `_isAmountHidden`. When active, all sensitive financial amounts across the balance card and transaction lists are masked with `••••••`, preventing shoulder-surfing.
3. **Budget Snapshot Card**:
   Displays the top 3 highest-spending categories for the current month alongside a progress bar comparing total spent against `monthlyLimit`.
4. **Quick Action Hub**:
   Immediate access buttons for:
   - **Scan SMS**: Triggers background inbox scan with a loading indicator.
   - **Add Expense**: Pre-populates the transaction form in 'Expense' mode.
   - **Add Income**: Pre-populates the transaction form in 'Income' mode.

---

## 2. Transaction Management (CRUD, Search, Filter & Pagination)

Implemented across [transactions_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/transactions_screen.dart) and [transaction_form_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/transaction_form_screen.dart).

### Form Capabilities & Smart Fallbacks:
- **Required Fields**: Amount and Category.
- **Optional Title with Fallback**: If the user leaves the title field blank, the system automatically uses the selected Category name (e.g., `"Food & Dining"`), allowing fast one-handed entry in under 3 seconds.
- **Payment Method Selection**: Chips for Cash, UPI, Credit Card, Debit Card, and Net Banking.
- **Budget Exclusion Toggle**: A checkbox (`isExcludedFromBudget`) allowing users to record one-time outliers (such as an asset purchase or reimbursed business cost) without skewing monthly category budget limits.

### Listing, Filtering & Performance:
- **Search Engine**: Real-time filtering by title, merchant name, or notes.
- **Multi-Dimensional Filters**: Filter transactions by:
  1. Transaction Type: All, Income Only, Expense Only.
  2. Category: Food, Groceries, Transport, Bills, etc.
  3. Date Range: Pre-set chips (This Month, Last Month, Custom Range).
- **Smooth Scrolling Virtualization**: Uses `ListView.builder` for on-demand widget recycling, ensuring 60-120 FPS performance even when rendering thousands of transaction rows.

---

## 3. 50/30/20 Envelope Salary Budgeting

Implemented in [budget_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/budget_screen.dart) and backed by the `salary_plans` table.

```mermaid
pie title 50/30/20 Salary Budget Allocation
    "Needs (50%)" : 50
    "Wants (30%)" : 30
    "Savings (20%)" : 20
```

### Mathematical Model:
Given the user's monthly take-home salary $S$:
$$\text{Needs Cap} = S \times 0.50$$
$$\text{Wants Cap} = S \times 0.30$$
$$\text{Savings Target} = S \times 0.20$$

### Category Grouping & Allocation:
The app automatically maps individual expense categories into the three macro-envelopes:
- **Needs (50%)**: `Rent`, `Groceries`, `Bills & Utilities`, `Transport & Fuel`, `Health & Medical`, `Education`.
- **Wants (30%)**: `Food & Dining`, `Entertainment`, `Shopping`, `Travel`, `Personal Care`, `Subscriptions`.
- **Savings (20%)**: `Investments`, `Emergency Fund`, `Goal Deposits`.

### Real-Time Envelope Progress Tracking:
The screen computes total spent within each bucket for the active month:
$$\text{Consumption Ratio} = \frac{\text{Actual Spending in Bucket}}{\text{Allocated Bucket Cap}} \times 100\%$$
- **Color Feedback**:
  - Green: $< 80\%$ of envelope consumed.
  - Orange: $80\% - 99\%$ consumed.
  - Red: $\ge 100\%$ envelope exhausted (displays warning banner indicating overspending).

---

## 4. Category Budgets & Multi-Tier Spending Alerts

Implemented in [budget_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/budget_screen.dart) and monitored by [alert_and_notification_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/alert_and_notification_service.dart).

### The Multi-Tier Alerting Threshold Engine:
When an expense transaction is inserted into SQLite, the system automatically checks the updated total spent for that category against its `monthlyLimit`:

| Threshold Level | Spending Percentage | System Action | Notification Message |
| :--- | :--- | :--- | :--- |
| **Tier 1: Caution** | **75%** of Budget | Logs alert in database | *"Approaching Limit: You have spent 75% of your [Category] budget."* |
| **Tier 2: Critical** | **90%** of Budget | Triggers Android notification + database log | *"Critical Warning: 90% of your [Category] budget consumed! Only ₹X remaining."* |
| **Tier 3: Exceeded** | **$\ge$ 100%** of Budget | High-priority heads-up notification + database log | *"Budget Exceeded: You have exceeded your [Category] budget by ₹X!"* |

---

## 5. Bill Reminders & Notification Scheduling

Implemented in [bills_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/bills_screen.dart) and scheduled via `flutter_local_notifications`.

### Recurrence Rules & Lifecycle:
- **Recurrence Types**: `One-Time`, `Weekly`, `Monthly`, `Yearly`.
- **Exact Alarms (`SCHEDULE_EXACT_ALARM`)**:
  - Reminders are scheduled using Android's `AlarmManager` via `zonedSchedule(..., androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle)`.
  - Ensures notifications trigger at the exact user-specified time (e.g., 9:00 AM on the due date), even when Android is in deep battery-saving **Doze Mode**.
- **Reboot Resilience (`RECEIVE_BOOT_COMPLETED`)**:
  - Android clears all pending `AlarmManager` alarms when the device reboots.
  - The app registers a broadcast receiver in `AndroidManifest.xml` to re-read pending bills from SQLite and reschedule alarms whenever the phone restarts.
- **Mark as Paid Workflow**:
  - Tapping **"Mark as Paid"** updates `isPaid = 1` in SQLite and cancels the pending notification ID.
  - If the bill is recurring (e.g., Monthly), the system advances `dueDate` to the next cycle and reschedules the alarm.

---

## 6. Financial Calendar & Continuous Date Range Filtering

Implemented in [financial_calendar_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/financial_calendar_screen.dart) using `table_calendar`.

### Interactive Calendar Features:
1. **Daily Cash Flow Dots**:
   - Each calendar day cell displays custom indicator dots:
     - **Red Dot**: Expense transactions occurred on this day.
     - **Green Dot**: Income was credited on this day.
2. **Continuous Multi-Day Range Selector**:
   - Allows users to select any start date and end date (e.g., 14th to 28th).
   - Dynamically highlights all intermediate dates in continuous primary-tinted styling.
   - Calculates aggregated metrics for the selected period:
     - Total Income in range.
     - Total Expense in range.
     - Net Cash Flow for the selected days.
   - Displays a filtered transaction list below the calendar matching the selected range.

---

## 7. Financial Reports & Interactive Analytics

Implemented in [reports_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/reports_screen.dart) powered by `fl_chart`.

```mermaid
flowchart LR
    A["Raw Transaction Table"] --> B["Group by Month"] & C["Group by Category"]
    B --> D["Monthly Cash Flow Bar Chart (Income vs Expense)"]
    C --> E["Category Breakdown Donut / Pie Chart"]
    C --> F["Ranked Expense Category List with % Shares"]
    B --> G["Month-over-Month Delta Comparison"]
```

### Key Analytics Components:
1. **Interactive Bar Chart**:
   - Displays paired bars for each of the last 6 months (Green = Income, Red = Expense).
   - Tapping any bar displays a tooltip with exact numerical figures.
2. **Category Donut / Pie Chart**:
   - Renders proportional spending slices for each active category.
   - Touch interactions expand the selected slice and display category name, spent amount, and percentage of total expenditure.
3. **Month-over-Month (MoM) Trend Analysis**:
   - Compares current month spending against the immediate previous month:
     $$\text{MoM \% Change} = \frac{\text{Spending}_{\text{current}} - \text{Spending}_{\text{previous}}}{\text{Spending}_{\text{previous}}} \times 100\%$$
   - Displays whether user spending has increased or decreased, helping identify trend reversals.

---

## 8. Financial Goals & Target Tracking

Implemented in [financial_goals_screen.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/screens/financial_goals_screen.dart) and backed by the `financial_goals` table.

### Goal Calculation Engine:
For any savings goal (e.g., *"Emergency Fund"*, Target: ₹1,00,000, Current: ₹45,000, Due: 6 months):
$$\text{Progress \%} = \min\left(100.0, \frac{\text{Current Amount}}{\text{Target Amount}} \times 100\right)$$
$$\text{Remaining Balance} = \max(0.0, \text{Target Amount} - \text{Current Amount})$$
$$\text{Days Remaining} = \text{Target Date} - \text{Current Date}$$
$$\text{Recommended Daily Savings} = \frac{\text{Remaining Balance}}{\text{Days Remaining}}$$

### Interactivity:
- **Add Deposit Dialog**: Allows users to log incremental savings deposits, updating `currentAmount` in SQLite and animating the progress bar.
- **Completion Milestone**: When `currentAmount >= targetAmount`, the card visually transitions to completed status with a celebration badge.

---

## 9. Data Backup, Restore & SAF File Export

Implemented in [backup_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/backup_service.dart) and [MainActivity.kt](file:///c:/Users/Conquerors/Desktop/expense_tracker/android/app/src/main/kotlin/com/example/expense_tracker/MainActivity.kt).

### Architecture Highlights:
- **Format**: Structured JSON containing all 8 SQLite database tables, along with schema version numbers and export timestamps.
- **CSV Export**: Also supports exporting transactions as standard comma-separated `.csv` files for analysis in Excel or Google Sheets.
- **Scoped Storage & SAF Integration**: Uses Android's Storage Access Framework via Kotlin MethodChannel (`com.example.expense_tracker/saf`) so users can export directly to cloud storage, internal memory, or external SD cards without needing broad storage permissions.
- **Safety Rollback Engine**: Before any backup restoration begins, the active SQLite file is duplicated to `expense_tracker_pre_restore_safety.db`. If the restore file is corrupted or validation fails, the active database is rolled back to its pre-restore state.
