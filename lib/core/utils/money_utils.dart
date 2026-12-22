import 'package:intl/intl.dart';

final _amountPattern = RegExp(r'^\d+(?:\.\d{1,2})?$');
final _percentPattern = RegExp(r'^\d+(?:\.\d{1,2})?$');

/// Parses a yuan string (e.g. "12.50", "12") into integer cents.
///
/// Rejects malformed strings, >2 decimal places, values above 12 integer
/// digits (to stay well within JS safe integer precision on Web), and values
/// <= 0 unless [allowZero] is true.
int? parseAmountToCents(String input, {bool allowZero = false}) {
  final value = input.trim();
  if (!_amountPattern.hasMatch(value)) return null;
  final parts = value.split('.');
  if (parts[0].length > 12) return null;
  final yuan = int.parse(parts[0]);
  final cents = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
  final total = yuan * 100 + cents;
  if (!allowZero && total <= 0) return null;
  return total;
}

/// Formats integer cents into currency string, e.g. "¥1,234.50".
String formatAmount(int cents, {bool signed = false}) {
  final sign = signed
      ? (cents > 0 ? '+' : (cents < 0 ? '-' : ''))
      : (cents < 0 ? '-' : '');
  final absolute = cents.abs();
  final yuan = NumberFormat.decimalPattern().format(absolute ~/ 100);
  return '$sign¥$yuan.${(absolute % 100).toString().padLeft(2, '0')}';
}

/// Formats non-negative cents into plain editable yuan text, e.g. "12.50".
String formatCentsPlain(int cents) {
  final sign = cents < 0 ? '-' : '';
  final absolute = cents.abs();
  return '$sign${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}';
}

/// Converts an annual percentage string (e.g. "2.15" or "2.15%") into basis
/// points (bps), e.g. 215.
int? parsePercentToBps(String input, {bool allowZero = true}) {
  final value = input.trim().replaceAll('%', '').trim();
  if (!_percentPattern.hasMatch(value)) return null;
  final parts = value.split('.');
  if (parts[0].length > 4) return null;
  final whole = int.parse(parts[0]);
  final frac = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
  final bps = whole * 100 + frac;
  if (!allowZero && bps <= 0) return null;
  return bps;
}

/// Formats basis points into percentage text, e.g. 215 -> "2.15%".
String formatBpsAsPercent(int bps) {
  final sign = bps < 0 ? '-' : '';
  final absolute = bps.abs();
  return '$sign${absolute ~/ 100}.${(absolute % 100).toString().padLeft(2, '0')}%';
}

/// Estimates accrued simple interest for fixed deposits / CDs in integer cents.
///
/// Uses calendar days in UTC to avoid DST shifts and clamps elapsed days to
/// `[0, totalDays]` when [maturityDate] is provided.
int calculateAccruedInterestCents({
  required int principalCents,
  required int annualRateBps,
  required DateTime startDate,
  DateTime? maturityDate,
  DateTime? asOf,
}) {
  if (principalCents <= 0 || annualRateBps <= 0) return 0;
  final start = DateTime.utc(startDate.year, startDate.month, startDate.day);
  final ref = asOf ?? DateTime.now();
  final today = DateTime.utc(ref.year, ref.month, ref.day);
  var elapsedDays = today.difference(start).inDays;
  if (elapsedDays <= 0) return 0;
  if (maturityDate != null) {
    final maturity = DateTime.utc(
      maturityDate.year,
      maturityDate.month,
      maturityDate.day,
    );
    final totalDays = maturity.difference(start).inDays;
    if (totalDays <= 0) return 0;
    if (elapsedDays > totalDays) elapsedDays = totalDays;
  }
  return (principalCents * annualRateBps * elapsedDays / 10000 / 365).round();
}

String formatDateTime(DateTime value) =>
    DateFormat('yyyy-MM-dd HH:mm').format(value);

String formatDate(DateTime value) => DateFormat('yyyy-MM-dd').format(value);
