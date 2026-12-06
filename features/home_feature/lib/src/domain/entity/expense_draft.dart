typedef ExpenseDraft = ({
  String title,
  String categoryEmoji,
  String amount,
  int? payerIndex,
  DateTime date,
  Set<int> splitIndices,
});

typedef NewGroupExpense = ({
  String title,
  String categoryEmoji,
  int amountInMinorUnits,
  int payerIndex,
  DateTime date,
  List<int> splitIndices,
});
