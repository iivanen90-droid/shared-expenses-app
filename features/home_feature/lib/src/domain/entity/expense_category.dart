const uncategorizedExpenseEmoji = '🧾';

final class ExpenseCategory {
  const ExpenseCategory({required this.id, required this.name, required this.emoji, required this.isBuiltIn});

  final int id;
  final String name;
  final String emoji;
  final bool isBuiltIn;
}
