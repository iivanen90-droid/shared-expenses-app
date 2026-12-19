final class GroupExpense {
  const GroupExpense({
    required this.stableId,
    required this.categoryEmoji,
    this.categoryId,
    required this.title,
    required this.payer,
    required this.payerIndex,
    required this.splitParticipantIndices,
    required this.occurredAt,
    required this.amountInMinorUnits,
    required this.currencyCode,
    this.transferRecipientIndex,
    this.transferRecipientName,
  });

  final String stableId;
  final String categoryEmoji;
  final int? categoryId;
  final String title;
  final String payer;
  final int payerIndex;
  final List<int> splitParticipantIndices;
  final DateTime occurredAt;
  final int amountInMinorUnits;
  final String currencyCode;
  final int? transferRecipientIndex;
  final String? transferRecipientName;
}
