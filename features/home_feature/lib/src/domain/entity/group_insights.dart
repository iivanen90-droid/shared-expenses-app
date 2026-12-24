import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';

final class GroupInsightsData {
  const GroupInsightsData({required this.currencyCode, required this.expenses, required this.categories});

  final String currencyCode;
  final List<GroupExpense> expenses;
  final List<ExpenseCategory> categories;
}

final class GroupCategoryTotal {
  const GroupCategoryTotal({required this.category, required this.amount});

  final ExpenseCategory? category;
  final int amount;
}

final class GroupInsights {
  const GroupInsights({required this.currencyCode, required this.total, required this.categories});

  final String currencyCode;
  final int total;
  final List<GroupCategoryTotal> categories;
}
