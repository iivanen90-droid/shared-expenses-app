// Keep amounts within the exact integer range supported on every Dart target.
const maxExactMinorUnits = 9007199254740991;

int? parseExpenseAmount(String input, int fractionDigits) {
  final text = input.trim();
  if (!RegExp(r'^[0-9]+(?:[.,][0-9]+)?$').hasMatch(text)) return null;
  final parts = text.split(RegExp(r'[.,]'));
  final fraction = parts.length == 2 ? parts.last : '';
  if (fraction.length > fractionDigits) return null;
  final paddedFraction = fraction.padRight(fractionDigits, '0');
  final units = int.tryParse('${parts.first}$paddedFraction');
  if (units == null) return null;

  if (units <= 0 || units > maxExactMinorUnits) return null;
  return units;
}

/// Input order is the group participant order. Give spare minor units to its first entries.
List<int> equalExpenseShares(int amount, int count) {
  if (count == 0) return const [];
  final base = amount ~/ count;
  final remainder = amount % count;
  return List.generate(count, (index) => base + (index < remainder ? 1 : 0));
}
