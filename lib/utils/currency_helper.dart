import 'package:intl/intl.dart';

class CurrencyHelper {
  static String format(double value, {String symbol = '₹'}) {
    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '$symbol ',
      decimalDigits: 2,
    );
    return formatter.format(value);
  }

  static String formatCompact(double value, {String symbol = '₹'}) {
    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '$symbol ',
      decimalDigits: 0,
    );
    return formatter.format(value);
  }

  static String formatShort(double value, {String symbol = '₹'}) {
    final formatted = NumberFormat('#,##,##0.##', 'en_IN').format(value);
    return '$symbol$formatted';
  }

  static String formatMasked(
    double value, {
    bool hide = false,
    bool compact = false,
    String symbol = '₹',
  }) {
    if (hide) return '••••••';
    return compact ? formatCompact(value, symbol: symbol) : format(value, symbol: symbol);
  }
}
