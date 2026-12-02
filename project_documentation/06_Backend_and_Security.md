# 06. Backend Architecture & Security Model

A central talking point for this project during technical reviews is its architectural paradigm: **Why does this application operate without a remote backend, and how does its security model compare to traditional cloud-backed applications?**

This document details the local-first architecture, the Android OS-level security boundaries protecting financial data, the backup/restore mechanism, and the architectural roadmap for introducing optional end-to-end encrypted cloud synchronization.

---

## 1. Architectural Paradigm: Local-First (Zero Remote Backend)

When asked: *"Does this application have a backend?"*, the technically precise answer is:

> *"The application uses a **Local-First, Embedded Relational Architecture**. It does not use a remote server (such as Node.js, Django, or Firebase). Instead, the full data persistence, query optimization, business logic, analytics aggregation, and threshold alerting engines run locally on the client device using an embedded SQLite database (`sqflite`)."*

### Local SQLite vs Remote API Architecture

```mermaid
flowchart LR
    subgraph Traditional Cloud Architecture
        A1["Flutter Client"] <-->|"HTTPS (JSON REST/GraphQL)"| B1["API Gateway / Node.js"]
        B1 <-->|"SQL / TCP"| C1[("Remote Cloud Database")]
    end

    subgraph Local-First Architecture (This App)
        A2["Flutter Client UI"] <-->|"In-Memory FFI / Direct C-Bindings"| B2["SQLite Engine (On-Device)"]
        B2 <-->|"Direct Block I/O"| C2[("Internal Flash Storage")]
    end
```

### Architectural Comparison

| Dimension | Remote Backend (Node.js/Firebase) | Local-First SQLite (This App) |
| :--- | :--- | :--- |
| **Network Latency** | 100ms – 1,500ms depending on cellular connection. | **< 2ms** direct memory-to-disk execution. |
| **Offline Availability** | Broken or degraded without active internet. | **100% functional offline**; never fails in transit or remote areas. |
| **Privacy & Data Sovereignty** | Sensitive bank SMS, account numbers, and spend history reside on a third-party server. | **Zero data leakage**; sensitive financial data never leaves the user's physical hardware. |
| **Infrastructure Cost** | Recurring monthly server, database hosting, and bandwidth costs. | **$0.00** infrastructure overhead. Scalable to millions of users without backend bills. |
| **Security Attack Surface** | Vulnerable to SQL injection on APIs, compromised cloud credentials, DDoS, and man-in-the-middle (MitM) attacks. | No exposed network ports or remote endpoints; protected by the host OS kernel. |

---

## 2. Android Security Model & Sandbox Enforcement

Because financial records and parsed SMS texts contain sensitive personal data, the application leverages multiple Android security mechanisms.

### 2.1 The Linux Process UID Sandbox
Android assigns a unique Linux User ID (UID) to every installed application upon installation:
- The app's database (`/data/data/com.example.expense_tracker/databases/expense_tracker.db`) is written with permissions `0600` (`-rw-------`), owned exclusively by the app's UID.
- The Linux kernel enforces this boundary at the operating system level. Even if malicious apps are installed on the device, they cannot read, write, or inspect this database on non-rooted devices.

### 2.2 Complete Omission of `INTERNET` Permission
In `android/app/src/main/AndroidManifest.xml`, the following permission is **deliberately absent**:
```xml
<!-- NOT PRESENT IN THE APP -->
<uses-permission android:name="android.permission.INTERNET" />
```

**Why this is a key architectural feature:**
- Even if a malicious third-party dependency were introduced via `pubspec.yaml`, it would be physically impossible for that library to exfiltrate financial data, transmit parsed SMS text, or communicate with an external command-and-control server.
- The Android OS enforces network socket denial at the kernel level.
- This provides verifiable proof of user privacy during technical and security audits.

### 2.3 Android Scoped Storage & Storage Access Framework (SAF)
On Android 10+ (API 29+) and Android 11+ (API 30+), Google introduced Scoped Storage, restricting apps from directly accessing arbitrary directories on shared storage (`/sdcard/`).

To allow users to export backups to their chosen storage location (e.g., Google Drive, Downloads, external SD card) without requiring dangerous storage permissions (`MANAGE_EXTERNAL_STORAGE`), the app implements a native Kotlin bridge in [MainActivity.kt](file:///c:/Users/Conquerors/Desktop/expense_tracker/android/app/src/main/kotlin/com/example/expense_tracker/MainActivity.kt):

```kotlin
// Native SAF integration using system Document Providers
val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
    addCategory(Intent.CATEGORY_OPENABLE)
    type = "application/json"
    putExtra(Intent.EXTRA_TITLE, fileName)
}
startActivityForResult(intent, CREATE_DOCUMENT_REQUEST_CODE)
```
- The user selects the target destination via Android's native system picker.
- The system returns a secure `content://` URI with temporary write permissions scoped strictly to that specific file.
- The app streams the backup payload to the URI without ever accessing unauthorized storage sectors.

---

## 3. Data Integrity & Disaster Recovery (Backup & Restore)

The `BackupService` ([lib/services/backup_service.dart](file:///c:/Users/Conquerors/Desktop/expense_tracker/lib/services/backup_service.dart)) provides robust data portability and protection against database corruption.

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant UI as SettingsScreen
    participant BS as BackupService
    participant SAF as Kotlin SAF / System
    participant DB as SQLite Engine

    User->>UI: Tap "Restore Backup"
    UI->>SAF: Open System File Picker (ACTION_OPEN_DOCUMENT)
    SAF-->>UI: Return Backup File URI / JSON Content
    UI->>BS: restoreFromBackup(jsonString)
    BS->>BS: Validate JSON Schema & Version
    alt Schema Invalid or Corrupt
        BS-->>UI: Return Validation Failure (Database Unchanged)
    else Schema Valid
        BS->>DB: Copy current DB to "expense_tracker_pre_restore_safety.db"
        BS->>DB: Begin SQLite Atomic Transaction
        BS->>DB: Truncate existing tables
        BS->>DB: Insert restored records across all 8 tables
        alt Insertion Succeeds
            BS->>DB: COMMIT Transaction
            BS-->>UI: Return Success
        else Insertion Fails
            BS->>DB: ROLLBACK Transaction
            BS->>DB: Revert DB file from safety copy
            BS-->>UI: Return Error & Restore Original State
        end
    end
```

### Safety Features:
1. **Schema Validation**: Restored files must contain a valid metadata header with version information, timestamp, and array payloads for all expected tables.
2. **Pre-Restore Safety Snapshot**: Before modifying the live database, the service creates a physical copy (`expense_tracker_pre_restore_safety.db`). If a crash, power loss, or parsing failure occurs during restoration, the safety backup is restored automatically.
3. **Atomic SQLite Transactions**: Table truncations and record insertions are executed inside `db.transaction(...)`. SQLite guarantees all-or-nothing execution (ACID properties).

---

## 4. Production Roadmap: Adding Cloud Synchronization

When interviewers ask: *"How would you scale this application to support multi-device cloud synchronization while preserving its offline-first strengths?"*, here is the recommended architectural plan:

```mermaid
flowchart TD
    subgraph Device A
        UA["User Action"] --> LA[("Local SQLite DB")]
        LA --> QA["Sync Queue (Change Log)"]
    end

    subgraph Sync Engine
        QA -->|"End-to-End Encrypted (AES-GCM)"| AGW["API Gateway (Go / Node.js)"]
        AGW --> CR["Conflict Resolution (Vector Clocks / CRDTs)"]
        CR --> RDB[("Remote Postgres DB")]
    end

    subgraph Device B
        RDB -->|"WebSocket / Push Event"| AGW
        AGW -->|"Encrypted Delta Payload"| QB["Sync Receiver"]
        QB --> LB[("Local SQLite DB")]
    end
```

### Key Technical Strategies for Cloud Sync:
1. **Zero-Knowledge End-to-End Encryption (E2EE)**:
   - Derive an encryption key on-device from the user's master password using `Argon2id` or `PBKDF2`.
   - Encrypt transaction amounts, titles, and SMS bodies using `AES-256-GCM` before transmission.
   - The remote server stores only ciphertext blobs and metadata, preventing server-side data exposure.
2. **Change-Data Capture (CDC) & Sync Queue**:
   - Maintain a `sync_queue` table tracking every `INSERT`, `UPDATE`, and `DELETE` with a local monotonic counter and client UUID.
   - When network connectivity is established, push the delta queue to the backend.
3. **Conflict Resolution Strategy**:
   - **Financial Ledger (Transactions)**: Handled via Append-Only semantics (transactions have unique UUIDs; deletes are soft-deletes with `is_deleted = 1`).
   - **Budgets & Goals**: Handled using **Last-Write-Wins (LWW)** with UTC timestamps, or state-based **Conflict-Free Replicated Data Types (CRDTs)** for concurrent goal deposit updates.
