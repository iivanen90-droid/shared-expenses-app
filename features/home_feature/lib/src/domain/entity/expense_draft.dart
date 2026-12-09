typedef ExpenseDraft = ({
  String title,
  String categoryEmoji,
  int? categoryId,
  String amount,
  int? payerIndex,
  DateTime date,
  Set<int> splitIndices,
});

typedef NewGroupExpense = ({
  String title,
  String categoryEmoji,
  int? categoryId,
  int amountInMinorUnits,
  int payerIndex,
  DateTime date,
  List<int> splitIndices,
});
