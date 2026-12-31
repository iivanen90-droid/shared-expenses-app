import 'package:flutter/foundation.dart' show listEquals;
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/expense_category_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

abstract interface class GroupExpensesSource {
  Future<List<GroupExpenseRecord>> load(HomeGroup expectedGroup);
  Future<void> insert(HomeGroup expectedGroup, GroupExpenseRecord expense);
}

final class BoxGroupExpensesSource implements GroupExpensesSource {
  const BoxGroupExpensesSource({required this._groups});

  final BoxHomeGroupsSource _groups;

  @override
  Future<List<GroupExpenseRecord>> load(HomeGroup expectedGroup) async {
    final database = await _groups.openDatabase();
    final groups = database.box<HomeGroupRecord>();
    final group = groups.get(expectedGroup.id);
    if (group == null) throw StateError('Expense group changed');
    if (group.stableId != expectedGroup.stableId) throw StateError('Expense group changed');
    final accountId = _groups.currentAccount;
    final hasAccess = group.belongsTo(accountId);
    if (!hasAccess) {
      throw StateError('Group unavailable');
    }
    if (group.ownerId != expectedGroup.ownerId) throw StateError('Group account changed');
    if (group.isShared != expectedGroup.isShared) throw StateError('Group sharing changed');

    if (!listEquals(group.participantKeys, expectedGroup.participantKeys)) {
      throw StateError('Expense participants changed');
    }
    final expenses = database.box<GroupExpenseRecord>();
    final condition = GroupExpenseRecord_.groupStableId.equals(group.stableId);
    final queryBuilder = expenses.query(condition);
    queryBuilder.order(GroupExpenseRecord_.day, flags: Order.descending);
    queryBuilder.order(GroupExpenseRecord_.id, flags: Order.descending);
    final query = queryBuilder.build();
    try {
      return query.find();
    } finally {
      query.close();
    }
  }

  @override
  Future<void> insert(HomeGroup expectedGroup, GroupExpenseRecord expense) {
    return _save(expectedGroup, expense, PutMode.insert);
  }

  Future<void> update(HomeGroup expectedGroup, GroupExpenseRecord expense) {
    return _save(expectedGroup, expense, PutMode.update);
  }

  Future<void> remove(HomeGroup expected, GroupExpenseRecord expense) async {
    final database = await _groups.openDatabase();
    database.write(() {
      final groups = database.box<HomeGroupRecord>();
      final group = _personalGroup(groups, expected, expense);
      final expenses = database.box<GroupExpenseRecord>();
      _checkIdentity(expenses, expense);
      expenses.remove(expense.id);
      group.markPending();
      groups.put(group, mode: PutMode.update);
    });
  }

  void _checkIdentity(Box<GroupExpenseRecord> expenses, GroupExpenseRecord expense) {
    final stored = expenses.get(expense.id);
    if (stored == null) {
      throw StateError('Expense changed');
    }
    if (stored.stableId != expense.stableId) {
      throw StateError('Expense changed');
    }
    if (stored.groupStableId != expense.groupStableId) throw StateError('Expense moved');
  }

  HomeGroupRecord _personalGroup(Box<HomeGroupRecord> groups, HomeGroup expectedGroup, GroupExpenseRecord expense) {
    final participants = expectedGroup.participants;
    final group = groups.get(expectedGroup.id);
    if (group == null) throw StateError('Expense group changed');
    if (group.sharedAccountId.isNotEmpty) throw StateError('Expense group changed');
    final accountId = _groups.currentAccount;
    final hasAccess = group.belongsTo(accountId);
    if (!hasAccess) {
      throw StateError('Group unavailable');
    }
    if (group.ownerId != expectedGroup.ownerId) throw StateError('Group account changed');
    if (group.stableId != expectedGroup.stableId) throw StateError('Expense group changed');
    if (group.stableId != expense.groupStableId) throw StateError('Expense group changed');
    if (group.currencyCode != expense.currencyCode) throw StateError('Expense group changed');
    if (!listEquals(group.participants, participants)) throw StateError('Expense participants changed');
    if (!listEquals(group.participantKeys, expectedGroup.participantKeys)) {
      throw StateError('Expense participant identities changed');
    }
    return group;
  }

  Future<void> _save(HomeGroup expectedGroup, GroupExpenseRecord expense, PutMode mode) async {
    final database = await _groups.openDatabase();
    final participants = expectedGroup.participants;
    database.write(() {
      final groups = database.box<HomeGroupRecord>();
      final group = _personalGroup(groups, expectedGroup, expense);

      final recipient = expense.transferRecipientIndex;
      if (recipient != null) {
        final payer = expense.payerIndex;
        final amount = expense.amountInMinorUnits;
        final participantCount = participants.length;

        bool isValidParticipantIndex(int index) {
          if (index < 0) return false;
          return index < participantCount;
        }

        if (!isValidParticipantIndex(payer)) {
          throw StateError('Invalid transfer');
        }

        if (!isValidParticipantIndex(recipient)) {
          throw StateError('Invalid transfer');
        }

        if (payer == recipient) {
          throw StateError('Invalid transfer');
        }

        if (expense.splitParticipantIndices.isNotEmpty) {
          throw StateError('Invalid transfer');
        }

        if (amount <= 0) {
          throw StateError('Invalid transfer');
        }

        if (amount > maxExactMinorUnits) {
          throw StateError('Invalid transfer');
        }
      }
      final categoryId = expense.categoryId;
      if (categoryId != null) {
        final categories = database.box<ExpenseCategoryRecord>();
        final category = categories.get(categoryId);
        if (category == null || category.isRemoved) {
          expense.categoryId = null;
          expense.categoryEmoji = uncategorizedExpenseEmoji;
        } else {
          expense.categoryEmoji = category.emoji;
        }
      }
      final expenses = database.box<GroupExpenseRecord>();
      if (mode == PutMode.update) _checkIdentity(expenses, expense);
      expenses.put(expense, mode: mode);
      if (group.ownerId.isNotEmpty) {
        group.markPending();
        groups.put(group, mode: PutMode.update);
      }
    });
  }
}
