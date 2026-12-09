import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/expense_category_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';

abstract interface class GroupExpensesSource {
  Future<List<GroupExpenseRecord>> load(String groupStableId);
  Future<void> insert(int groupId, List<String> participants, GroupExpenseRecord expense);
}

final class BoxGroupExpensesSource implements GroupExpensesSource {
  const BoxGroupExpensesSource({required this._openDatabase});

  final Future<ObjectBoxDatabase> Function() _openDatabase;

  @override
  Future<List<GroupExpenseRecord>> load(String groupStableId) async {
    final database = await _openDatabase();
    final query = database
        .box<GroupExpenseRecord>()
        .query(GroupExpenseRecord_.groupStableId.equals(groupStableId))
        .order(GroupExpenseRecord_.day, flags: Order.descending)
        .order(GroupExpenseRecord_.id, flags: Order.descending)
        .build();
    try {
      return query.find();
    } finally {
      query.close();
    }
  }

  @override
  Future<void> insert(int groupId, List<String> participants, GroupExpenseRecord expense) async {
    final database = await _openDatabase();
    database.write(() {
      final group = database.box<HomeGroupRecord>().get(groupId);
      if (group == null || group.stableId != expense.groupStableId || group.currencyCode != expense.currencyCode) {
        throw StateError('Expense group changed');
      }
      if (!listEquals(group.participants, participants)) {
        throw StateError('Expense participants changed');
      }
      final categoryId = expense.categoryId;
      if (categoryId != null) {
        final category = database.box<ExpenseCategoryRecord>().get(categoryId);
        if (category == null || category.isRemoved) {
          expense.categoryId = null;
          expense.categoryEmoji = uncategorizedExpenseEmoji;
        } else {
          expense.categoryEmoji = category.emoji;
        }
      }
      database.box<GroupExpenseRecord>().put(expense, mode: PutMode.insert);
    });
  }
}
