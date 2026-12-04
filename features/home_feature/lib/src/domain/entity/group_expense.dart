final class GroupExpense {
  const GroupExpense({
    required this.categoryEmoji,
    required this.title,
    required this.payer,
    required this.occurredAt,
    required this.amountInMinorUnits,
    required this.currencyCode,
  });

  final String categoryEmoji;
  final String title;
  final String payer;
  final DateTime occurredAt;
  final int amountInMinorUnits;
  final String currencyCode;
}
