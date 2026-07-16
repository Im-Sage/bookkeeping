import 'package:intl/intl.dart';

final _amountPattern = RegExp(r'^\d+(?:\.\d{1,2})?$');

int? parseAmountToCents(String input) {
  final value = input.trim();
  if (!_amountPattern.hasMatch(value)) return null;
  final parts = value.split('.');
  final yuan = int.parse(parts[0]);
  final cents = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
  return yuan * 100 + cents;
}

String formatAmount(int cents, {bool signed = false}) {
  final sign = signed ? (cents < 0 ? '-' : '+') : (cents < 0 ? '-' : '');
  final absolute = cents.abs();
  final yuan = NumberFormat.decimalPattern().format(absolute ~/ 100);
  return '$sign¥$yuan.${(absolute % 100).toString().padLeft(2, '0')}';
}

String formatDateTime(DateTime value) =>
    DateFormat('yyyy-MM-dd HH:mm').format(value);
