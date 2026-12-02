import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/services/backup_service.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Backup Validation Tests', () {
    test('Rejects completely empty backup string', () {
      final res = BackupService.instance.validateBackup('');
      expect(res.isValid, isFalse);
      expect(res.errorMessage, contains('empty'));
    });

    test('Rejects malformed JSON syntax', () {
      final res = BackupService.instance.validateBackup('{ invalid json: true, ');
      expect(res.isValid, isFalse);
      expect(res.errorMessage, contains('Corrupted backup file'));
    });

    test('Rejects non-expense tracker JSON array or unrelated object', () {
      final res = BackupService.instance.validateBackup(jsonEncode({'random_key': 'hello'}));
      expect(res.isValid, isFalse);
      expect(res.errorMessage, contains('does not appear to be an Expense Tracker backup'));
    });

    test('Successfully validates a genuine Expense Tracker backup JSON', () {
      final sampleBackup = {
        'app': 'ExpenseTracker',
        'schema_version': 3,
        'exported_at': '2026-11-23T12:00:00.000Z',
        'transactions': [
          {
            'title': 'Dinner at BBQ Nation',
            'category': 'Food & Dining',
            'amount': 1850.0,
            'type': 'expense',
            'date': '2026-11-20T20:30:00.000Z',
            'payment_method': 'Credit Card',
            'note': 'Celebration dinner',
            'source': 'manual',
          },
          {
            'title': 'Monthly Salary',
            'category': 'Salary',
            'amount': 55000.0,
            'type': 'income',
            'date': '2026-11-01T10:00:00.000Z',
            'payment_method': 'Bank Transfer',
            'note': 'Tech Corp',
            'source': 'manual',
          }
        ],
        'category_budgets': [
          {'category': 'Food & Dining', 'budget_amount': 6000.0},
          {'category': 'Groceries', 'budget_amount': 4500.0},
        ],
        'bills': [
          {
            'name': 'Airtel Broadband',
            'amount': 999.0,
            'category': 'Bills & Utilities',
            'due_date': '2026-11-28T00:00:00.000Z',
            'reminder_days_before': 3,
            'recurrence': 'monthly',
            'is_paid': 0,
          }
        ],
        'financial_goals': [
          {
            'name': 'Emergency Reserve',
            'target_amount': 50000.0,
            'current_amount': 25000.0,
            'start_date': '2026-01-01T00:00:00.000Z',
            'target_date': '2026-12-31T00:00:00.000Z',
            'status': 'in_progress',
          }
        ],
        'salary_plans': [
          {
            'month': 11,
            'year': 2026,
            'monthly_salary': 55000.0,
            'additional_income': 0.0,
          }
        ],
        'settings': {
          'monthly_budget': '35000',
          'currency_symbol': '₹',
        }
      };

      final jsonStr = jsonEncode(sampleBackup);
      final res = BackupService.instance.validateBackup(jsonStr);

      expect(res.isValid, isTrue);
      expect(res.counts['transactions'], 2);
      expect(res.counts['category_budgets'], 2);
      expect(res.counts['bills'], 1);
      expect(res.counts['financial_goals'], 1);
      expect(res.counts['salary_plans'], 1);
      expect(res.exportDate, isNotNull);
    });
  });

  group('Database Restore Integration Tests', () {
    test('Atomically restores full backup dataset into SQLite', () async {
      final sampleBackup = {
        'app': 'ExpenseTracker',
        'schema_version': 3,
        'exported_at': '2026-11-23T12:00:00.000Z',
        'transactions': [
          {
            'title': 'Coffee Shop',
            'category': 'Food & Dining',
            'amount': 250.0,
            'type': 'expense',
            'date': '2026-11-22T15:00:00.000Z',
            'payment_method': 'UPI',
            'note': 'Cold brew',
            'source': 'manual',
          }
        ],
        'category_budgets': [
          {'category': 'Food & Dining', 'budget_amount': 3000.0}
        ],
        'bills': [
          {
            'name': 'Electricity Bill',
            'amount': 1400.0,
            'category': 'Bills & Utilities',
            'due_date': '2026-11-25T00:00:00.000Z',
            'reminder_days_before': 3,
            'recurrence': 'monthly',
            'is_paid': 0,
          }
        ],
        'financial_goals': [
          {
            'name': 'New Phone',
            'target_amount': 30000.0,
            'current_amount': 15000.0,
            'start_date': '2026-06-01T00:00:00.000Z',
            'target_date': '2026-12-01T00:00:00.000Z',
            'status': 'in_progress',
          }
        ],
        'salary_plans': [
          {
            'month': 11,
            'year': 2026,
            'monthly_salary': 40000.0,
            'additional_income': 2000.0,
          }
        ],
        'settings': {
          'monthly_budget': '28000',
        }
      };

      final counts = await DatabaseService.instance.restoreAllData(sampleBackup, replaceExisting: true);

      expect(counts['transactions'], 1);
      expect(counts['category_budgets'], 1);
      expect(counts['bills'], 1);
      expect(counts['financial_goals'], 1);
      expect(counts['salary_plans'], 1);

      // Verify records are readable via normal database methods
      final txns = await DatabaseService.instance.getTransactions();
      expect(txns.length, 1);
      expect(txns.first.title, 'Coffee Shop');
      expect(txns.first.amount, 250.0);

      final budgets = await DatabaseService.instance.getCategoryBudgets();
      expect(budgets.length, 1);
      expect(budgets.first.category, 'Food & Dining');
      expect(budgets.first.budgetAmount, 3000.0);

      final exported = await DatabaseService.instance.exportAllData();
      expect(exported['app'], 'ExpenseTracker');
      expect(exported['counts']['transactions'], 1);
    });

    test('Sanitizes unknown columns and skips invalid transaction rows during restore', () async {
      final tamperedBackup = {
        'app': 'ExpenseTracker',
        'schema_version': 3,
        'transactions': [
          {
            'title': 'Valid Item',
            'category': 'Groceries',
            'amount': 120.0,
            'type': 'expense',
            'date': '2026-11-22T15:00:00.000Z',
            'payment_method': 'UPI',
            'note': '',
            'source': 'manual',
            'unknown_injected_col': 'malicious_value',
          },
          {
            'title': 'Negative Amount',
            'category': 'Groceries',
            'amount': -50.0,
            'type': 'expense',
          },
          {
            'title': 'Invalid Type',
            'category': 'Groceries',
            'amount': 100.0,
            'type': 'hacked',
          },
        ],
      };

      final counts = await DatabaseService.instance.restoreAllData(tamperedBackup, replaceExisting: true);
      expect(counts['transactions'], 1);

      final txns = await DatabaseService.instance.getTransactions();
      expect(txns.length, 1);
      expect(txns.first.title, 'Valid Item');
    });
  });
}
