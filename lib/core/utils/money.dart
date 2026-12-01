import 'package:intl/intl.dart';

/// All money is stored as an integer number of minor units (cents).
/// 1250.50 is stored as 125050. This avoids floating point rounding errors,
/// which matter a lot in accounting.
class Money {
  Money._();

  /// Change this (or load it from business settings) to your currency.
  static String symbol = 'Rs';

  static String format(int minor, {bool compact = false}) {
    final value = minor / 100;
    if (compact) return '$symbol${NumberFormat.compact().format(value)}';
    return '$symbol ${NumberFormat('#,##0.00').format(value)}';
  }

  /// Converts text typed by the user ("1,250.5") into minor units.
  /// Returns null when the text is not a valid non-negative amount.
  static int? parseMinor(String input) {
    final cleaned = input.replaceAll(',', '').trim();
    final value = double.tryParse(cleaned);
    if (value == null || value < 0) return null;
    return (value * 100).round();
  }
}

String deltaLabel(double pct) => '${pct >= 0 ? '+' : ''}${pct.round()}%';
