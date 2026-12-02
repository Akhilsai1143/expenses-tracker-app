import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'database_service.dart';

class BackupValidationResult {
  final bool isValid;
  final String? errorMessage;
  final DateTime? exportDate;
  final int schemaVersion;
  final Map<String, int> counts;
  final Map<String, dynamic>? data;

  const BackupValidationResult({
    required this.isValid,
    this.errorMessage,
    this.exportDate,
    this.schemaVersion = 3,
    this.counts = const {},
    this.data,
  });
}

class BackupPickResult {
  final BackupValidationResult validation;
  final String rawJson;

  const BackupPickResult({
    required this.validation,
    required this.rawJson,
  });
}

class RestoreResult {
  final bool success;
  final String message;
  final Map<String, int> restoredCounts;
  final String? safetyBackupPath;

  const RestoreResult({
    required this.success,
    required this.message,
    this.restoredCounts = const {},
    this.safetyBackupPath,
  });
}

class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  static const MethodChannel _filePickerChannel =
      MethodChannel('expense_tracker/file_picker');

  /// Exports all transactions to CSV format and triggers the system share sheet.
  Future<bool> exportToCsv() async {
    final transactions = await DatabaseService.instance.getTransactions();
    if (transactions.isEmpty) return false;

    final rows = <List<dynamic>>[
      [
        'ID',
        'Title',
        'Category',
        'Amount',
        'Type',
        'Date',
        'Payment Method',
        'Note',
        'Source',
        'Merchant',
        'Bank',
        'Reference ID',
      ],
      ...transactions.map((t) => [
            t.id ?? '',
            t.title,
            t.category,
            t.amount,
            t.type,
            DateFormat('yyyy-MM-dd HH:mm').format(t.date),
            t.paymentMethod,
            t.note,
            t.source,
            t.merchant ?? '',
            t.bankName ?? '',
            t.referenceId ?? '',
          ]),
    ];

    final csvString = csv.encode(rows);
    final filename =
        'Expense_Tracker_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';

    try {
      await _cleanupStaleTempExports();
      final tempDir = Directory.systemTemp;
      final file = File('${tempDir.path}/$filename');
      await file.writeAsString(csvString, flush: true);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv', name: filename)],
        subject: 'Expense Tracker CSV Export ($filename)',
      );
      return true;
    } catch (_) {
      // Fallback to text share if file sharing fails
      await Share.share(
        csvString,
        subject: 'Expense Tracker CSV Export ($filename)',
      );
      return true;
    }
  }

  /// Generates full database backup JSON string.
  Future<String> generateBackupJson() async {
    final data = await DatabaseService.instance.exportAllData();
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Exports full database backup as a JSON file and opens the system share/save sheet.
  Future<File?> exportJsonBackup() async {
    final jsonString = await generateBackupJson();
    final filename =
        'ExpenseTracker_Backup_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.json';

    try {
      await _cleanupStaleTempExports();
      final tempDir = Directory.systemTemp;
      final file = File('${tempDir.path}/$filename');
      await file.writeAsString(jsonString, flush: true);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json', name: filename)],
        subject: 'Expense Tracker Backup ($filename)',
      );
      return file;
    } catch (_) {
      // Fallback
      await Share.share(
        jsonString,
        subject: filename,
      );
      return null;
    }
  }

  Future<void> _cleanupStaleTempExports() async {
    try {
      final tempDir = Directory.systemTemp;
      final cutoff = DateTime.now().subtract(const Duration(hours: 1));
      await for (final entity in tempDir.list()) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          if (name.startsWith('ExpenseTracker_Backup_') || name.startsWith('Expense_Tracker_')) {
            final stat = await entity.stat();
            if (stat.modified.isBefore(cutoff)) {
              await entity.delete();
            }
          }
        }
      }
    } catch (_) {}
  }

  /// Validates a backup JSON string without modifying the database.
  BackupValidationResult validateBackup(String jsonContent) {
    if (jsonContent.trim().isEmpty) {
      return const BackupValidationResult(
        isValid: false,
        errorMessage: 'The selected backup file is completely empty.',
      );
    }

    try {
      final dynamic decoded = jsonDecode(jsonContent);
      if (decoded is! Map<String, dynamic>) {
        return const BackupValidationResult(
          isValid: false,
          errorMessage:
              'Invalid format: The backup file does not contain a valid JSON object.',
        );
      }

      // Check for expected structure
      final hasTransactions = decoded['transactions'] is List;
      final hasCategoryBudgets = decoded['category_budgets'] is List;
      final isExpenseTrackerApp = decoded['app'] == 'ExpenseTracker';

      if (!hasTransactions && !hasCategoryBudgets && !isExpenseTrackerApp) {
        return const BackupValidationResult(
          isValid: false,
          errorMessage:
              'This file does not appear to be an Expense Tracker backup file.',
        );
      }

      // Count records
      final txnCount = (decoded['transactions'] as List?)?.length ?? 0;
      final budgetCount = (decoded['category_budgets'] as List?)?.length ?? 0;
      final billCount = (decoded['bills'] as List?)?.length ?? 0;
      final goalCount = (decoded['financial_goals'] as List?)?.length ?? 0;
      final salaryCount = (decoded['salary_plans'] as List?)?.length ?? 0;
      final ruleCount = (decoded['merchant_rules'] as List?)?.length ?? 0;

      DateTime? exportDate;
      if (decoded['exported_at'] != null) {
        exportDate = DateTime.tryParse(decoded['exported_at'].toString());
      }

      final schemaVersion = (decoded['schema_version'] as num?)?.toInt() ?? 3;

      return BackupValidationResult(
        isValid: true,
        exportDate: exportDate,
        schemaVersion: schemaVersion,
        counts: {
          'transactions': txnCount,
          'category_budgets': budgetCount,
          'bills': billCount,
          'financial_goals': goalCount,
          'salary_plans': salaryCount,
          'merchant_rules': ruleCount,
        },
        data: decoded,
      );
    } catch (_) {
      return const BackupValidationResult(
        isValid: false,
        errorMessage: 'Corrupted backup file: Unable to read valid JSON data.',
      );
    }
  }

  /// Creates a local safety backup of the database before performing any restore operation.
  Future<String?> createSafetyBackup() async {
    try {
      final currentData = await DatabaseService.instance.exportAllData();
      final jsonString = jsonEncode(currentData);
      final tempDir = Directory.systemTemp;
      final safetyFile = File('${tempDir.path}/safety_pre_restore_backup.json');
      await safetyFile.writeAsString(jsonString, flush: true);
      return safetyFile.path;
    } catch (_) {
      return null;
    }
  }

  /// Restores the database from a pre-validated JSON content string.
  Future<RestoreResult> restoreFromContent(String jsonContent,
      {bool replaceExisting = true}) async {
    final validation = validateBackup(jsonContent);
    if (!validation.isValid || validation.data == null) {
      return RestoreResult(
        success: false,
        message: validation.errorMessage ?? 'Backup validation failed.',
      );
    }

    // 1. Create safety backup first
    final safetyPath = await createSafetyBackup();

    try {
      // 2. Perform atomic restore inside SQLite transaction
      final restoredCounts = await DatabaseService.instance.restoreAllData(
        validation.data!,
        replaceExisting: replaceExisting,
      );

      final txns = restoredCounts['transactions'] ?? 0;
      final budgets = restoredCounts['category_budgets'] ?? 0;
      final bills = restoredCounts['bills'] ?? 0;
      final goals = restoredCounts['financial_goals'] ?? 0;

      return RestoreResult(
        success: true,
        message:
            'Successfully restored $txns transactions, $budgets budgets, $bills bills, and $goals savings goals.',
        restoredCounts: restoredCounts,
        safetyBackupPath: safetyPath,
      );
    } catch (_) {
      return RestoreResult(
        success: false,
        message: 'Could not restore data from the backup file. Your previous data was left intact.',
        safetyBackupPath: safetyPath,
      );
    }
  }

  /// Opens the native file picker and validates the chosen backup WITHOUT modifying the database yet.
  Future<BackupPickResult?> pickAndValidateBackup() async {
    try {
      final String? jsonContent =
          await _filePickerChannel.invokeMethod<String>('pickJsonFile');

      if (jsonContent == null) {
        return null; // User cancelled
      }

      return BackupPickResult(
        validation: validateBackup(jsonContent),
        rawJson: jsonContent,
      );
    } catch (_) {
      return const BackupPickResult(
        validation: BackupValidationResult(
          isValid: false,
          errorMessage: 'Unable to open or read the selected file. Please choose a valid .json backup file.',
        ),
        rawJson: '',
      );
    }
  }

  /// Lets the user browse and pick a JSON file from local storage, validates it, and restores.
  Future<RestoreResult?> pickAndRestoreBackup(
      {bool replaceExisting = true}) async {
    try {
      final String? jsonContent =
          await _filePickerChannel.invokeMethod<String>('pickJsonFile');

      if (jsonContent == null) {
        return null; // User cancelled
      }

      return await restoreFromContent(jsonContent,
          replaceExisting: replaceExisting);
    } catch (_) {
      return const RestoreResult(
        success: false,
        message: 'Unable to open or read the selected backup file.',
      );
    }
  }
}
