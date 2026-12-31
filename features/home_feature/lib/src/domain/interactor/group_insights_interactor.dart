import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_insights.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';

enum GroupInsightsFailure { load, invalidAmounts }

abstract interface class GroupInsightsInteractor {
  Future<Either<GroupInsightsFailure, GroupInsightsData>> load(int groupId, {bool localOnly = false});
  Either<GroupInsightsFailure, GroupInsights> calculate(GroupInsightsData data, GroupInsightsPeriod period);
}

final class GroupInsightsInteractorImpl implements GroupInsightsInteractor {
  const GroupInsightsInteractorImpl({required this._groups, required this._expenses, required this._categories});

  final HomeGroupsRepository _groups;
  final GroupExpensesRepository _expenses;
  final ExpenseCategoriesRepository _categories;

  @override
  Future<Either<GroupInsightsFailure, GroupInsightsData>> load(int groupId, {bool localOnly = false}) async {
    final groupResult = await _groups.getGroupById(groupId, localOnly: localOnly);
    final group = groupResult.getOrElse((_) => null);
    if (group == null) return const Left(GroupInsightsFailure.load);

    final expensesResult = await _expenses.load(group, localOnly: localOnly);
    if (expensesResult.isLeft()) return const Left(GroupInsightsFailure.load);

    if (group.isShared) {
      final expenses = expensesResult.getOrElse((_) => const []);
      final categories = <int, ExpenseCategory>{};

      for (final expense in expenses) {
        final category = expense.sharedCategory;
        if (category != null) {
          categories[category.id] = category;
        }
      }

      final categoryList = categories.values.toList();
      final insightsData = GroupInsightsData(
        currencyCode: group.currencyCode,
        expenses: expenses,
        categories: categoryList,
      );

      return Right(insightsData);
    }

    final categoriesResult = await _categories.load();
    if (categoriesResult.isLeft()) return const Left(GroupInsightsFailure.load);

    final expenses = expensesResult.getOrElse((_) => const []);
    final categories = categoriesResult.getOrElse((_) => const []);

    final data = GroupInsightsData(currencyCode: group.currencyCode, expenses: expenses, categories: categories);

    return Right(data);
  }

  @override
  Either<GroupInsightsFailure, GroupInsights> calculate(GroupInsightsData data, GroupInsightsPeriod period) {
    final categoriesById = <int, ExpenseCategory>{};

    for (final category in data.categories) {
      categoriesById[category.id] = category;
    }

    final amounts = <int?, int>{};
    var total = 0;

    for (final expense in data.expenses) {
      if (expense.transferRecipientIndex != null) continue;
      if (!period.contains(expense.occurredAt)) continue;
      if (expense.currencyCode != data.currencyCode) return const Left(GroupInsightsFailure.invalidAmounts);

      final amount = expense.amountInMinorUnits;
      final remainingLimit = maxExactMinorUnits - total;

      if (amount <= 0 || amount > remainingLimit) {
        return const Left(GroupInsightsFailure.invalidAmounts);
      }

      final imported = expense.sharedCategory;
      if (imported != null) categoriesById[imported.id] = imported;
      final category = categoriesById[expense.categoryId];
      final categoryId = category?.id;
      final previousAmount = amounts[categoryId] ?? 0;
      amounts[categoryId] = previousAmount + amount;
      total += amount;
    }

    final categories = <GroupCategoryTotal>[];

    for (final entry in amounts.entries) {
      final category = categoriesById[entry.key];
      final categoryTotal = GroupCategoryTotal(category: category, amount: entry.value);

      categories.add(categoryTotal);
    }
    categories.sort(_compareTotals);

    final categoryTotals = List<GroupCategoryTotal>.unmodifiable(categories);

    final summary = GroupInsights(currencyCode: data.currencyCode, total: total, categories: categoryTotals);

    return Right(summary);
  }

  int _compareTotals(GroupCategoryTotal first, GroupCategoryTotal second) {
    final byAmount = second.amount.compareTo(first.amount);
    if (byAmount != 0) return byAmount;

    final firstId = first.category?.id ?? 0;
    final secondId = second.category?.id ?? 0;
    return firstId.compareTo(secondId);
  }
}
