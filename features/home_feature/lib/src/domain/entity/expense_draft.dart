final class ExpenseDraft {
  ExpenseDraft({
    required this.title,
    required this.categoryEmoji,
    required this.amount,
    required this.payerIndex,
    required this.date,
    required Set<int> splitIndices,
    this.categoryId,
  }) : splitIndices = Set<int>.unmodifiable(splitIndices);

  final String title;
  final String categoryEmoji;
  final int? categoryId;
  final String amount;
  final int? payerIndex;
  final DateTime date;
  final Set<int> splitIndices;
}
