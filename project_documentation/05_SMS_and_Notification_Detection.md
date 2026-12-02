# 05. SMS & Notification Detection Deep-Dive

This document provides a comprehensive technical breakdown of the **Automatic SMS Transaction Detection System** implemented in the Flutter Expense Tracker. It details the Android permission model, the regular expression extraction engine, merchant categorization heuristics, two-tier duplicate detection, and a technical comparison between SMS inbox querying and notification listening.

---

## 1. Android SMS Architecture & Permissions

Financial institutions in India and many international regions transmit real-time transactional alerts via SMS. The Android operating system regulates access to the SMS content provider using runtime permissions.

### Declared Permissions in `AndroidManifest.xml`
```xml
<!-- Required to read historical SMS messages from the device inbox -->
<uses-permission android:name="android.permission.READ_SMS" />

<!-- Required for broadcast receivers to detect newly arriving SMS in real time -->
<uses-permission android:name="android.permission.RECEIVE_SMS" />
```

### Runtime Consent Workflow
1. When the user taps **"Scan SMS"** on the Dashboard or in Settings, `SmsDetectorService` invokes `Permission.sms.request()`.
2. The Android OS presents the system permissions dialog requesting permission to read SMS messages.
3. If granted, the application queries the SMS Telephony Content Provider (`content://sms/inbox`) via the `flutter_sms_inbox` plugin.
4. If denied or permanently denied, the application shows an informative snackbar explaining that automatic expense tracking requires SMS permission and directs the user to app settings.

### Google Play Store Policy Considerations
Google Play enforces strict policies regarding `READ_SMS` and `RECEIVE_SMS`:
- **Default SMS Handler Policy**: Apps requesting SMS permissions generally must be declared as the default SMS app, **unless** they qualify for specific exceptions (such as enterprise device management or financial/banking applications in certain regional markets).
- **Privacy Compliance**: Because this application has **no internet permission** (`android.permission.INTERNET` is omitted), user SMS content cannot leave the physical device. This offline architecture satisfies strict data minimization and user privacy standards.

---

## 2. The Regex Extraction Engine (`SmsParser`)

Unstructured SMS messages from Indian banks vary significantly in phrasing, syntax, and formatting. The `SmsParser` class ([lib/services/sms_parser.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/sms_parser.dart)) utilizes a multi-stage regex pipeline to parse structured financial data.

### 2.1 Stage 1: Spam & Non-Financial Filtering
Before running expensive extraction logic, the parser evaluates whether the message is a non-financial or promotional notification:

```dart
// Check for OTP messages, balance inquiries, and spam
final lower = body.toLowerCase();
final otpKeywords = ['otp', 'one time password', 'verification code', 'secret code', 'security code'];
if (otpKeywords.any((k) => lower.contains(k))) {
  return ParsedSmsResult.nonFinancial();
}
```
**Ignored Message Types:**
- OTP authentication messages (e.g., *"Your OTP for txn of Rs 500 is 123456"*).
- Balance inquiry alerts without a transaction (e.g., *"Available balance in A/C XX1234 is Rs 5,420"*).
- Promotional loan offers and credit card marketing.

---

### 2.2 Stage 2: Transaction Amount Parsing
The parser handles various currency notations (`Rs.`, `Rs`, `INR`, `₹`), comma-separated thousand separators, and decimal amounts:

```dart
// Regex pattern matching Indian Rupee currency formats:
// Matches: Rs. 1,450.00 | INR 250 | ₹99.50 | Rs 10000
final amountRegex = RegExp(
  r'(?:rs\.?|inr|₹)\s*([\d,]+(?:\.\d{1,2})?)',
  caseSensitive: false,
);
```

**Normalization:**
Extracted string values (e.g., `"1,450.50"`) are stripped of commas (`value.replaceAll(',', '')`) and parsed using `double.tryParse()`.

---

### 2.3 Stage 3: Transaction Type (Debit vs Credit)
The parser checks for strong affirmative keywords indicating debit (expense) or credit (income):

```dart
// Debit (Expense) triggers:
final debitPatterns = [
  r'\bdebited\b',
  r'\bspent\b',
  r'\bpaid\b',
  r'\bwithdrawn\b',
  r'\bpurchase\s+at\b',
  r'\btransferred\s+to\b',
];

// Credit (Income) triggers:
final creditPatterns = [
  r'\bcredited\b',
  r'\bdeposited\b',
  r'\breceived\b',
  r'\brefunded\b',
  r'\bsalary\b',
];
```

If a message contains conflicting or ambiguous keywords, the parser defaults to `'expense'`, as the overwhelming majority of SMS transactions represent consumer spending.

---

### 2.4 Stage 4: Merchant & Beneficiary Extraction
Extracting the recipient or merchant name requires regex lookaround patterns tailored to Indian bank SMS phrasing:

```dart
final merchantPatterns = [
  // "paid to Swiggy" or "transferred to Ramesh"
  RegExp(r'(?:paid\s+to|transferred\s+to|trf\s+to)\s+([A-Za-z0-9\s&._-]+?)(?:\s+on|\s+ref|\s+upi|\s+avl|\.|,|$)', caseSensitive: false),
  
  // "purchase at Zomato" or "spent at Starbucks"
  RegExp(r'(?:at|info[*:]|vpa)\s+([A-Za-z0-9\s&._-]+?)(?:\s+on|\s+ref|\s+upi|\s+avl|\.|,|$)', caseSensitive: false),
  
  // UPI VPA addresses: "swiggy@icici" or "merchant.paytm@okaxis"
  RegExp(r'([a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64})'),
];
```

**Post-Processing & Sanitization:**
Extracted strings are cleaned by removing trailing punctuation, redundant spaces, and common bank prefixes (e.g., stripping `"POS*"` or `"INFO/"`).

---

### 2.5 Stage 5: Bank Sender Header Identification
Indian SMS headers adhere to Telecom Regulatory Authority of India (TRAI) standards, consisting of a 2-letter operator prefix followed by a hyphen and a 6-character sender ID (e.g., `VM-HDFCBK`, `AD-SBIINB`, `BZ-AXISBK`, `VK-ICICIB`).

The parser extracts the sender ID and maps it to the corresponding bank:

```dart
static const Map<String, String> _bankSenderMap = {
  'HDFCBK': 'HDFC Bank',
  'SBIINB': 'State Bank of India',
  'SBIPAY': 'State Bank of India',
  'ICICIB': 'ICICI Bank',
  'AXISBK': 'Axis Bank',
  'KOTAKB': 'Kotak Mahindra Bank',
  'PNBSMS': 'Punjab National Bank',
  'YESBNK': 'Yes Bank',
  'INDUSB': 'IndusInd Bank',
  'BOBTXN': 'Bank of Baroda',
  'CANBNK': 'Canara Bank',
};
```

---

### 2.6 Stage 6: Reference ID Extraction
To identify each transaction uniquely, the parser extracts bank reference numbers:
- **UPI Reference / RRN (Retrieval Reference Number)**: 12-digit numeric identifier.
- **UTR (Unique Transaction Reference)**: Used in NEFT/RTGS.
- **Txn ID**: Alpha-numeric reference issued by payment gateways.

```dart
final refRegex = RegExp(
  r'(?:ref(?:\s+no\.?|\s+id)?|rrn|utr|txn\s+id)[:\s]*([A-Za-z0-9]+)',
  caseSensitive: false,
);
```

---

## 3. Intelligent Category Classification Engine

Once a merchant string is extracted (e.g., `"Swiggy"`), it is passed to the `CategoryClassifier` ([lib/services/category_classifier.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/category_classifier.dart)).

### Classification Hierarchy

```mermaid
flowchart TD
    A["Raw Extracted Merchant String"] --> B{"Check User Defined Rules (merchant_rules table)"}
    B -- "Match Found" --> C["Apply User Custom Category"]
    B -- "No Match" --> D{"Match Built-in Keyword Dictionaries"}
    D -- "Food & Dining" --> E["Category: Food & Dining"]
    D -- "Groceries" --> F["Category: Groceries"]
    D -- "Transport & Fuel" --> G["Category: Transport & Fuel"]
    D -- "Shopping" --> H["Category: Shopping"]
    D -- "Bills & Utilities" --> I["Category: Bills & Utilities"]
    D -- "Entertainment & OTT" --> J["Category: Entertainment"]
    D -- "Health & Medical" --> K["Category: Health"]
    D -- "No Keyword Match" --> L["Default Fallback: Other"]
```

### Keyword Dictionary Mapping

| Category | Targeted Keywords |
| :--- | :--- |
| **Food & Dining** | `swiggy`, `zomato`, `mcdonalds`, `starbucks`, `kfc`, `burger king`, `domino`, `pizza`, `restaurant`, `cafe`, `bar`, `eatery`, `subway`, `haldiram` |
| **Groceries** | `blinkit`, `zepto`, `instamart`, `bigbasket`, `dmart`, `spencer`, `nature basket`, `super market`, `kirana`, `provision`, `vegetables` |
| **Transport & Fuel** | `uber`, `ola`, `rapido`, `metro`, `irctc`, `petrol`, `fuel`, `hpcl`, `bpcl`, `iocl`, `shell`, `parking`, `fastag`, `toll` |
| **Shopping** | `amazon`, `flipkart`, `myntra`, `ajio`, `zara`, `h&m`, `meesho`, `nykaa`, `croma`, `reliance`, `tata cliq`, `decathlon`, `uniqlo` |
| **Bills & Utilities** | `electricity`, `bescom`, `tatapower`, `airtel`, `jio`, `vi`, `vodafone`, `gas`, `cylinder`, `indane`, `bharatgas`, `water`, `broadband`, `act fibernet` |
| **Entertainment** | `netflix`, `spotify`, `hotstar`, `prime video`, `bookmyshow`, `pvr`, `inox`, `youtube`, `playstation`, `cinema` |
| **Health** | `apollo`, `pharmeasy`, `1mg`, `netmeds`, `hospital`, `clinic`, `pharmacy`, `diagnostics`, `medplus`, `dr lal` |

---

## 4. Two-Tier Duplicate Detection System

A critical requirement of automated financial tracking is preventing duplicate entries when the user triggers multiple scans or receives multiple SMS notifications for the same transaction.

```mermaid
flowchart TD
    A["Parsed Financial Transaction"] --> B{"Tier 1: Does referenceId exist?"}
    B -- "Yes" --> C{"SELECT id FROM transactions WHERE referenceId = ?"}
    C -- "Record Exists" --> D["SKIP (Duplicate Identified by Reference ID)"]
    C -- "No Record" --> E["INSERT Transaction into SQLite"]
    B -- "No / Null" --> F{"Tier 2: Temporal Fuzzy Check"}
    F --> G{"SELECT id FROM transactions WHERE amount = ? AND category = ? AND date BETWEEN [date - 10m] AND [date + 10m]"}
    G -- "Record Exists" --> D
    G -- "No Match" --> E
```

### Tier 1: Exact Reference ID Matching
Bank reference numbers (UPI RRN, IMPS reference, UTR) are globally unique per transaction.
- When an SMS contains a reference ID, the app runs:
  ```sql
  SELECT id FROM transactions WHERE referenceId = ? LIMIT 1;
  ```
- Because `referenceId` is indexed (`idx_transactions_ref_id`), this query runs in `O(log N)` time. If a match is found, the message is skipped.

### Tier 2: Temporal Fuzzy Matching
Some bank SMS messages omit reference numbers (e.g., standard POS card swipe alerts). In such cases, the system uses temporal fuzzy matching:
- Looks for an existing transaction with:
  1. Identical `amount`.
  2. Matching `category`.
  3. A transaction timestamp within a **10-minute window** ($\pm 10$ minutes) of the SMS date.
- This prevents duplicate entries when a user manually enters an expense and subsequently runs an SMS scan.

---

## 5. Technical Comparison: SMS Querying vs NotificationListenerService

Interviewers frequently ask why an expense tracker uses SMS inbox scanning rather than an Android `NotificationListenerService`. Below is a technical comparison:

| Criteria | SMS Querying (`flutter_sms_inbox`) | Android `NotificationListenerService` |
| :--- | :--- | :--- |
| **Data Completeness** | **High**: SMS text contains full account numbers, available balance, exact timestamps, and 12-digit UPI RRN / UTR reference IDs. | **Low**: Push notifications often truncate text (e.g., *"Payment of ₹450 to..."*) and omit reference IDs. |
| **Historical Data Recovery** | **Yes**: Can retroactively scan the past 30, 60, or 90 days of transactions upon initial app install. | **No**: Captures notifications only from the moment the listener service starts; cannot recover historical spend. |
| **Battery & Memory Overhead** | **Zero**: Runs on-demand only when initiated by user or scheduled batch. No persistent background process. | **High**: Persistent background daemon must stay resident in RAM to intercept notifications from all apps. |
| **Privacy Footprint** | **Scoped**: The app accesses only the SMS content provider. | **Broad**: Intercepts notifications from *all* applications on the device (WhatsApp, Gmail, messaging), raising user privacy concerns. |
| **Android OS Lifecycle Restrictions** | Reliable across aggressive OEM battery managers (MIUI, OneUI, ColorOS). | Aggressive OEM battery managers frequently kill background notification listener services. |

---

## 6. Technical Limitations & Security Sandbox Boundaries

When discussing automatic tracking in technical interviews, it is crucial to understand what is technically impossible due to Android security boundaries:

1. **Direct Database Access to UPI Apps**: The app **cannot** directly inspect the internal SQLite databases of Google Pay, PhonePe, or Paytm. Android's Linux UID isolation and App Sandbox architecture strictly prevent any app from reading another app's private data directory (`/data/data/<package_name>`).
2. **Accessing UPI PINs or Sensitive Credentials**: Hardware-backed Keystore security and National Payments Corporation of India (NPCI) library isolation prevent any third-party app from intercepting or accessing UPI credentials.
3. **Background Scanning without User Interaction**: Modern Android versions (Android 10+) strictly throttle background execution and require explicit runtime permissions, foreground service notifications, or WorkManager schedules for background tasks.
