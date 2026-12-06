import 'package:easy_localization/easy_localization.dart';

int expenseFractionDigits(String currency) => NumberFormat.currency(name: currency).decimalDigits ?? 2;

String formatExpenseAmount(int amount, String currency, String locale) {
  final digits = expenseFractionDigits(currency);
  final format = NumberFormat.decimalPattern(locale);
  if (digits == 0) return '${format.format(amount)} $currency';
  final scale = int.parse('1${'0' * digits}');
  final whole = amount ~/ scale;
  final fraction = amount.remainder(scale).abs().toString().padLeft(digits, '0');
  final sign = amount < 0 && whole == 0 ? format.symbols.MINUS_SIGN : '';
  return '$sign${format.format(whole)}${format.symbols.DECIMAL_SEP}$fraction $currency';
}
