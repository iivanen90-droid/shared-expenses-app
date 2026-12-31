final class NewGroupExpense {
  NewGroupExpense({
    required this.title,
    required this.categoryEmoji,
    required this.amountInMinorUnits,
    required this.payerIndex,
    required this.date,
    required List<int> splitIndices,
    this.categoryId,
    this.operationId,
    this.transferRecipientIndex,
  }) : splitIndices = List<int>.unmodifiable(splitIndices);

  final String title;
  final String categoryEmoji;
  final int? categoryId;
  final String? operationId;
  final int amountInMinorUnits;
  final int payerIndex;
  final DateTime date;
  final List<int> splitIndices;
  final int? transferRecipientIndex;
}
