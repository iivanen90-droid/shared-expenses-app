import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/expense_category_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

const _builtInCategories = {
  'expenseCategoryAccommodation': '🛏️',
  'expenseCategoryEntertainment': '🎤',
  'expenseCategoryGroceries': '🛒',
  'expenseCategoryHealthcare': '🦷',
  'expenseCategoryInsurance': '📋',
  'expenseCategoryRent': '🏠',
  'expenseCategoryRestaurants': '🍔',
  'expenseCategoryShopping': '🛍️',
  'expenseCategoryTransport': '🚆',
  'expenseCategoryOther': '✋',
};

final class _CategoryInUseElsewhere implements Exception {
  const _CategoryInUseElsewhere();
}

final class _CategoryOrderChanged implements Exception {
  const _CategoryOrderChanged();
}

final class BoxExpenseCategoriesRepository implements ExpenseCategoriesRepository {
  const BoxExpenseCategoriesRepository({required this._groupsSource});

  final BoxHomeGroupsSource _groupsSource;

  ExpenseCategoriesFailure? _databaseFailure(Object error) => switch (error) {
    _CategoryInUseElsewhere() => ExpenseCategoriesFailure.storage,
    _CategoryOrderChanged() => ExpenseCategoriesFailure.orderChanged,
    ObjectBoxException() || IOException() || PlatformException() => ExpenseCategoriesFailure.storage,
    _ => null,
  };

  void _ensureBuiltInCategories(Box<ExpenseCategoryRecord> box) {
    if (!box.isEmpty()) return;

    final defaults = [
      for (final (position, entry) in _builtInCategories.entries.indexed)
        ExpenseCategoryRecord(name: entry.key, emoji: entry.value, position: position, isBuiltIn: true),
    ];
    box.putMany(defaults, mode: PutMode.insert);
  }

  List<ExpenseCategoryRecord> _loadActiveRecords(Box<ExpenseCategoryRecord> box) {
    final allRecords = box.getAll();
    final activeRecords = allRecords.where((record) => !record.isRemoved).toList();
    activeRecords.sort((first, second) => first.position.compareTo(second.position));
    return activeRecords;
  }

  @override
  Future<Either<ExpenseCategoriesFailure, List<ExpenseCategory>>> load() async {
    try {
      final database = await _groupsSource.openDatabase();
      final records = database.write(() {
        final box = database.box<ExpenseCategoryRecord>();
        _ensureBuiltInCategories(box);
        return _loadActiveRecords(box);
      });
      final categories = [
        for (final record in records)
          ExpenseCategory(id: record.id, name: record.name, emoji: record.emoji, isBuiltIn: record.isBuiltIn),
      ];
      return Right(categories);
    } on Object catch (error) {
      final failure = _databaseFailure(error);
      if (failure == null) rethrow;
      return Left(failure);
    }
  }

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> add({required String name, required String emoji}) async {
    final title = name.trim();
    if (title.isEmpty || emoji.trim().isEmpty) return const Left(ExpenseCategoriesFailure.invalidInput);

    try {
      final database = await _groupsSource.openDatabase();
      database.write(() {
        final box = database.box<ExpenseCategoryRecord>();
        _ensureBuiltInCategories(box);
        final records = _loadActiveRecords(box);
        final position = records.isEmpty ? 0 : records.last.position + 1;
        box.put(
          ExpenseCategoryRecord(name: title, emoji: emoji, position: position),
          mode: PutMode.insert,
        );
      });
      return const Right(unit);
    } on Object catch (error) {
      final failure = _databaseFailure(error);
      if (failure == null) rethrow;
      return Left(failure);
    }
  }

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> reorder(List<int> ids) async {
    try {
      final database = await _groupsSource.openDatabase();
      database.write(() {
        final box = database.box<ExpenseCategoryRecord>();
        _ensureBuiltInCategories(box);
        final activeRecords = _loadActiveRecords(box);
        final recordsById = {for (final record in activeRecords) record.id: record};

        final hasSameCount = ids.length == recordsById.length;
        final hasUniqueIds = ids.toSet().length == ids.length;
        final allCategoriesExist = ids.every(recordsById.containsKey);

        if (!hasSameCount || !hasUniqueIds || !allCategoriesExist) {
          throw const _CategoryOrderChanged();
        }

        final reordered = <ExpenseCategoryRecord>[];
        for (final (position, id) in ids.indexed) {
          final category = recordsById[id]!;
          category.position = position;
          reordered.add(category);
        }
        box.putMany(reordered, mode: PutMode.update);
      });
      return const Right(unit);
    } on Object catch (error) {
      final failure = _databaseFailure(error);
      if (failure == null) rethrow;
      return Left(failure);
    }
  }

  @override
  Future<Either<ExpenseCategoriesFailure, CategoryRemovalResult>> remove(int id, {required bool confirmUsed}) async {
    try {
      final database = await _groupsSource.openDatabase();
      final outcome = database.write(() {
        final categories = database.box<ExpenseCategoryRecord>();
        final category = categories.get(id);
        if (category == null || category.isRemoved) {
          return CategoryRemovalResult.removed;
        }

        final expenses = database.box<GroupExpenseRecord>();
        final condition = GroupExpenseRecord_.categoryId.equals(id);
        final queryBuilder = expenses.query(condition);
        final query = queryBuilder.build();
        try {
          final linked = query.find();
          if (linked.isNotEmpty) {
            final groups = database.box<HomeGroupRecord>();
            final affected = _affectedGroups(groups, linked);
            if (!confirmUsed) return CategoryRemovalResult.confirmationRequired;

            _clearCategoryFromExpenses(expenses, linked);
            for (final group in affected) {
              group.markPending();
            }
            groups.putMany(affected, mode: PutMode.update);
          }
        } finally {
          query.close();
        }

        _removeCategoryRecord(categories, category);
        return CategoryRemovalResult.removed;
      });
      return Right(outcome);
    } on Object catch (error) {
      final failure = _databaseFailure(error);
      if (failure == null) rethrow;
      return Left(failure);
    }
  }

  List<HomeGroupRecord> _affectedGroups(Box<HomeGroupRecord> groups, List<GroupExpenseRecord> expenses) {
    final ids = expenses.map((expense) => expense.groupStableId).toSet();
    final groupIds = ids.toList();
    final condition = HomeGroupRecord_.stableId.oneOf(groupIds, caseSensitive: true);
    final queryBuilder = groups.query(condition);
    final query = queryBuilder.build();
    final List<HomeGroupRecord> affected;
    try {
      affected = query.find();
    } finally {
      query.close();
    }

    if (affected.length != ids.length) throw const _CategoryInUseElsewhere();
    for (final group in affected) {
      // A duplicate ID must not hide a missing group.
      final removed = ids.remove(group.stableId);
      if (!removed) {
        throw const _CategoryInUseElsewhere();
      }
      // Keep the snapshot frozen until publication finishes.
      final publicationPending = group.sharedAccountId.isNotEmpty && !group.isShared;
      if (publicationPending) throw const _CategoryInUseElsewhere();
      final accountId = _groupsSource.currentAccount;
      final hasAccess = group.belongsTo(accountId);
      if (!hasAccess) {
        throw const _CategoryInUseElsewhere();
      }
    }
    return affected;
  }

  void _clearCategoryFromExpenses(Box<GroupExpenseRecord> expenses, List<GroupExpenseRecord> linkedExpenses) {
    for (final expense in linkedExpenses) {
      expense.categoryId = null;
      expense.categoryKey = null;
      expense.categoryName = null;
      expense.categoryBuiltIn = null;
      expense.categoryEmoji = uncategorizedExpenseEmoji;
    }
    expenses.putMany(linkedExpenses, mode: PutMode.update);
  }

  void _removeCategoryRecord(Box<ExpenseCategoryRecord> categories, ExpenseCategoryRecord category) {
    if (category.isBuiltIn) {
      // Retain the removal so the initial catalog cannot reappear.
      category.isRemoved = true;
      categories.put(category, mode: PutMode.update);
      return;
    }
    categories.remove(category.id);
  }
}
