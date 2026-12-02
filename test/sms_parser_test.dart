import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/models/merchant_rule.dart';
import 'package:expense_tracker/services/sms_parser.dart';
import 'package:expense_tracker/services/category_classifier.dart';

void main() {
  group('SMS Automatic Tracking & Smart Categorization Tests (15 Scenarios)', () {
    // 1. Bank account credited message
    test('Scenario 1: Bank account credited message (Salary/NEFT)', () {
      const sms = 'INR 50,000.00 credited to A/C **1234 on 24-NOV-26 by NEFT-Infosys Salary. Avl bal: INR 65,000.00';
      final parsed = SmsParser.parse(body: sms, sender: 'VM-HDFCBK');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 50000.0);
      expect(parsed.type, 'income');
      expect(parsed.isRefund, false);
      expect(parsed.bankName, contains('HDFC'));
    });

    // 2. UPI money received message
    test('Scenario 2: UPI money received message', () {
      const sms = 'Dear UPI user, you have received Rs. 2,500.00 in your A/c XX4321 from Priya Sharma on 24-11-2024. UPI Ref no 432198765432.';
      final parsed = SmsParser.parse(body: sms, sender: 'SBIINB');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 2500.0);
      expect(parsed.type, 'income');
      expect(parsed.isRefund, false);
      expect(parsed.referenceId, '432198765432');
    });

    // 3. Bank debit message
    test('Scenario 3: Bank debit message', () {
      const sms = 'Rs. 850.00 debited from A/C XX7890 on 24-Nov-24 to Dominos Pizza. Avl Bal: Rs 14,200.00. Ref 987654.';
      final parsed = SmsParser.parse(body: sms, sender: 'ICICIB');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 850.0);
      expect(parsed.type, 'expense');
      expect(parsed.merchant?.toLowerCase(), contains('dominos'));
      expect(parsed.bankName, contains('ICICI'));
      expect(parsed.referenceId, '987654');
    });

    // 4. UPI payment to a retail shop (categorized as Shopping)
    test('Scenario 4: UPI payment to a retail shop (Shopping)', () async {
      const sms = 'Paid Rs. 1,499.00 to Trends Garments Bazaar via UPI Ref 412398567432 on 24-11-24.';
      final parsed = SmsParser.parse(body: sms, sender: 'KOTAKB');

      expect(parsed, isNotNull);
      expect(parsed!.type, 'expense');
      expect(parsed.amount, 1499.0);

      final result = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );

      expect(result.category, 'Shopping');
      expect(result.isConfident, true);
    });

    // 5. Payment to a grocery store (categorized as Groceries)
    test('Scenario 5: Payment to a grocery store (Groceries)', () async {
      const sms = 'Debited INR 430.00 from A/C *5544 to Sharma Kirana Stores via UPI 432109876543 on 24-Nov-2024.';
      final parsed = SmsParser.parse(body: sms, sender: 'AXISBK');

      expect(parsed, isNotNull);
      expect(parsed!.type, 'expense');
      expect(parsed.amount, 430.0);

      final result = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );

      expect(result.category, 'Groceries');
      expect(result.isConfident, true);
    });

    // 6. Payment to a restaurant (categorized as Food & Dining)
    test('Scenario 6: Payment to a restaurant (Food & Dining)', () async {
      const sms = 'Paid Rs. 720.00 at Royal Dhaba and Sweets Restaurant on 24-11-2024 using HDFC Bank Card.';
      final parsed = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed, isNotNull);
      expect(parsed!.type, 'expense');
      expect(parsed.amount, 720.0);

      final result = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );

      expect(result.category, 'Food & Dining');
      expect(result.isConfident, true);
    });

    // 7. Payment to a petrol pump (categorized as Fuel)
    test('Scenario 7: Payment to a petrol pump (Fuel)', () async {
      const sms = 'Debited Rs 500.00 from A/C *1122 on 24-Nov-24 to Indian Oil Petrol Pump. Avl Bal Rs 3,400.';
      final parsed = SmsParser.parse(body: sms, sender: 'PNBSMS');

      expect(parsed, isNotNull);
      expect(parsed!.type, 'expense');
      expect(parsed.amount, 500.0);

      final result = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );

      expect(result.category, 'Fuel');
      expect(result.isConfident, true);
    });

    // 8. Payment to an unknown small shop (categorized as Other Expenses, flagged Needs Review)
    test('Scenario 8: Payment to an unknown small shop (Other Expenses, Needs Review)', () async {
      const sms = 'Paid Rs. 350.00 to Apex Unregistered Biz via UPI Ref 498761234567 on 24-11-2024.';
      final parsed = SmsParser.parse(body: sms, sender: 'YESBNK');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 350.0);

      final result = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );

      expect(result.category, 'Other Expenses');
      expect(result.isConfident, false); // Low confidence flagged for review
    });

    // 9. Refund message (income / refund)
    test('Scenario 9: Refund message (income / refund)', () {
      const sms = 'Refund of Rs. 699.00 received from Myntra on A/C XX8899 on 24-Nov-2024. UPI Ref 334455667788.';
      final parsed = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed, isNotNull);
      expect(parsed!.type, 'income');
      expect(parsed.isRefund, true);
      expect(parsed.amount, 699.0);
      expect(parsed.merchant?.toLowerCase(), contains('myntra'));
    });

    // 10. OTP message (ignored/null)
    test('Scenario 10: Strictly ignores OTP message', () {
      const sms = 'Your OTP for online purchase of Rs 1,500.00 at Flipkart is 738291. Do not share this OTP.';
      final parsed = SmsParser.parse(body: sms, sender: 'SBIINB');

      expect(parsed, isNull);
    });

    // 11. Promotional message (ignored/null)
    test('Scenario 11: Strictly ignores promotional/loan message', () {
      const sms = 'Get pre-approved personal loan up to Rs 10,00,000 at zero processing fee. Click here to claim: https://bank.loan';
      final parsed = SmsParser.parse(body: sms, sender: 'AXISBK');

      expect(parsed, isNull);
    });

    // 12. Failed transaction message (ignored/null)
    test('Scenario 12: Strictly ignores failed/declined transaction message', () {
      const sms = 'Transaction of Rs 1,200.00 failed at Reliance Retail due to bank server timeout. Amount has not been debited.';
      final parsed = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed, isNull);
    });

    // 13. Balance-only message (ignored/null)
    test('Scenario 13: Strictly ignores balance-only inquiry message', () {
      const sms = 'Dear Customer, your available balance in A/C ending 3456 as of 24-Nov-2024 is Rs 45,210.50.';
      final parsed = SmsParser.parse(body: sms, sender: 'ICICIB');

      expect(parsed, isNull);
    });

    // 14. Duplicate SMS processing (same SMS generates identical fingerprint/referenceId)
    test('Scenario 14: Duplicate SMS produces identical referenceId and raw fingerprint', () {
      const sms = 'Paid Rs. 250.00 to Chai Point on 24-Nov-2024.';
      final parsed1 = SmsParser.parse(body: sms, sender: 'HDFCBK');
      final parsed2 = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed1, isNotNull);
      expect(parsed2, isNotNull);
      expect(parsed1!.referenceId, equals(parsed2!.referenceId));
      expect(parsed1.rawBody, equals(parsed2.rawBody));
      expect(parsed1.referenceId, startsWith('FP-'));
    });

    // 15. SMS with unclear merchant details
    test('Scenario 15: SMS with unclear merchant details falls back gracefully', () async {
      const sms = 'INR 500.00 debited from A/C XX1234 on 24-NOV-26. Avl bal: INR 5,200.00.';
      final parsed = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 500.0);
      expect(parsed.type, 'expense');
      expect(parsed.merchant == null || parsed.merchant!.isEmpty, true);

      final result = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );

      expect(result.category, 'Other Expenses');
      expect(result.isConfident, false); // Tagged for review
    });

    // Bonus: User-Learned Rule Precedence Test (Task 4 verification)
    test('User-learned merchant rule overrides default classification', () async {
      final customRules = [
        MerchantRule(
          keyword: 'Apex Unregistered Biz',
          category: 'Health & Medical',
          createdAt: DateTime.now(),
        ),
      ];

      final result = await CategoryClassifier.classifyWithConfidence(
        text: 'Paid Rs. 350.00 to Apex Unregistered Biz',
        type: 'expense',
        merchant: 'Apex Unregistered Biz',
        preloadedRules: customRules,
      );

      expect(result.category, 'Health & Medical');
      expect(result.isConfident, true);
    });

    test('Account digits XX7890 do not hijack parsed date', () {
      const sms = 'Rs. 850.00 debited from A/C XX7890 on 24-Nov-24 to Dominos Pizza.';
      final parsed = SmsParser.parse(body: sms, sender: 'ICICIB');

      expect(parsed, isNotNull);
      expect(parsed!.date.year, 2024);
      expect(parsed.date.month, 11);
      expect(parsed.date.day, 24);
    });

    test('Ignores credit card billing statement / minimum due reminders', () {
      const sms = 'Statement for Card XX1234 generated. Total Amount Due: Rs 12,450.00. Min Due: Rs 650.00. Pay by 15-Dec-26.';
      final parsed = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed, isNull);
    });

    test('Skips leading balance figure when picking transaction amount', () {
      const sms = 'Avl Bal: Rs 25,000.00. Rs 350.00 debited from A/C XX1234 at Cafe Coffee Day on 24-Nov-24.';
      final parsed = SmsParser.parse(body: sms, sender: 'HDFCBK');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 350.0);
    });

    test('Extracts merchant cleanly from Sent from Bank to Merchant format', () async {
      const sms = 'Sent Rs. 500.00 from Kotak Bank AC 7890 to Rajesh Traders on 24-Nov-24 Ref 409823145678.';
      final parsed = SmsParser.parse(body: sms, sender: 'KOTAKB');

      expect(parsed, isNotNull);
      expect(parsed!.amount, 500.0);
      expect(parsed.type, 'expense');
      expect(parsed.merchant?.toLowerCase(), contains('rajesh traders'));

      final res = await CategoryClassifier.classifyWithConfidence(
        text: '${parsed.merchant ?? ''} ${parsed.rawBody}',
        type: parsed.type,
        merchant: parsed.merchant,
        preloadedRules: [],
      );
      expect(res.category, 'Shopping');
    });

    test('Detects incoming "your account was credited" and "A/C XX... credited for" messages', () {
      const sms1 = 'Your account was credited with Rs. 4,500.00 by NEFT Ref 123456 on 15-Nov-24.';
      final p1 = SmsParser.parse(body: sms1, sender: 'ALERTS');
      expect(p1, isNotNull);
      expect(p1!.type, 'income');
      expect(p1.amount, 4500.0);

      const sms2 = 'A/C XX1234 credited for Rs 650.00 against purchase return at Metro Mart on 15-Nov-24.';
      final p2 = SmsParser.parse(body: sms2, sender: 'METROBK');
      expect(p2, isNotNull);
      expect(p2!.type, 'income');
      expect(p2.amount, 650.0);
    });

    test('Detects "money received" and "deposited" incoming transactions', () {
      const sms1 = 'Money received: Rs 1,200.00 in A/c X9012 from Priya Sharma via UPI.';
      final p1 = SmsParser.parse(body: sms1, sender: 'SAMPLBK');
      expect(p1, isNotNull);
      expect(p1!.type, 'income');
      expect(p1.amount, 1200.0);

      const sms2 = 'Rs 10,000.00 deposited in your A/c no. XX4567 on 15-Nov-24.';
      final p2 = SmsParser.parse(body: sms2, sender: 'SAMPLBK');
      expect(p2, isNotNull);
      expect(p2!.type, 'income');
      expect(p2.amount, 10000.0);
    });

    test('Detects outgoing "your account was debited" and "payment sent" messages', () {
      const sms1 = 'Your account was debited by Rs. 750.00 for UPI payment to VPA cafe@ybl on 15-Nov-24.';
      final p1 = SmsParser.parse(body: sms1, sender: 'SAMPLBK');
      expect(p1, isNotNull);
      expect(p1!.type, 'expense');
      expect(p1.amount, 750.0);

      const sms2 = 'Payment sent of Rs 320.00 from A/C XX1234 to Fresh Bakery on 15-Nov-24.';
      final p2 = SmsParser.parse(body: sms2, sender: 'SAMPLBK');
      expect(p2, isNotNull);
      expect(p2!.type, 'expense');
      expect(p2.amount, 320.0);
    });

    test('Interprets dual credit/debit clause using user account context', () {
      const sms = 'Your A/c XX1234 is credited with Rs 2,500.00 from A/c XX9999 debited on 15-Nov-24.';
      final parsed = SmsParser.parse(body: sms, sender: 'SAMPLBK');

      expect(parsed, isNotNull);
      expect(parsed!.type, 'income');
      expect(parsed.amount, 2500.0);
    });

    test('Ignores closing balance-only notification', () {
      const sms = 'Closing balance for A/C XX1234 as on 24-Nov-24 is Rs. 18,450.00.';
      final parsed = SmsParser.parse(body: sms, sender: 'SAMPLBK');

      expect(parsed, isNull);
    });

    test('Expense merchant rule does not misclassify incoming credit into Shopping', () async {
      final customRules = [
        MerchantRule(
          keyword: 'rahul@oksbi',
          category: 'Shopping',
          createdAt: DateTime.now(),
        ),
      ];

      final result = await CategoryClassifier.classifyWithConfidence(
        text: 'A/c XX1234 credited with Rs. 1,500.00 from rahul@oksbi',
        type: 'income',
        merchant: 'rahul@oksbi',
        preloadedRules: customRules,
      );

      expect(result.category, 'Income');
      expect(result.isConfident, isTrue);
    });
  });
}
