final class NewGroupExpense {
  NewGroupExpense({
    required this.title,
    required this.categoryEmoji,
    required this.amountInMinorUnits,
    required this.payerIndex,
    required this.date,
    required List<int> splitIndices,
  }) : splitIndices = List<int>.unmodifiable(splitIndices);

  final String title;
  final String categoryEmoji;
  final int amountInMinorUnits;
  final int payerIndex;
  final DateTime date;
  final List<int> splitIndices;
}
