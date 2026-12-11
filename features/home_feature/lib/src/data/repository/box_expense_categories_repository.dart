import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/expense_category_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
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

final class _CategoryOrderChanged implements Exception {
  const _CategoryOrderChanged();
}

final class BoxExpenseCategoriesRepository implements ExpenseCategoriesRepository {
  const BoxExpenseCategoriesRepository({required this._openDatabase});

  final Future<ObjectBoxDatabase> Function() _openDatabase;

  Future<Either<ExpenseCategoriesFailure, T>> _withDatabase<T>(T Function(ObjectBoxDatabase) operation) async {
    try {
      final database = await _openDatabase();
      final result = operation(database);
      return Right(result);
    } on _CategoryOrderChanged {
      return const Left(ExpenseCategoriesFailure.orderChanged);
    } on ObjectBoxException {
      return const Left(ExpenseCategoriesFailure.storage);
    } on IOException {
      return const Left(ExpenseCategoriesFailure.storage);
    } on PlatformException {
      return const Left(ExpenseCategoriesFailure.storage);
    }
  }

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
  Future<Either<ExpenseCategoriesFailure, List<ExpenseCategory>>> load() => _withDatabase((database) {
    final records = database.write(() {
      final box = database.box<ExpenseCategoryRecord>();
      _ensureBuiltInCategories(box);
      return _loadActiveRecords(box);
    });
    return [
      for (final record in records)
        ExpenseCategory(id: record.id, name: record.name, emoji: record.emoji, isBuiltIn: record.isBuiltIn),
    ];
  });

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> add({required String name, required String emoji}) async {
    final title = name.trim();
    if (title.isEmpty || emoji.trim().isEmpty) return const Left(ExpenseCategoriesFailure.invalidInput);

    return _withDatabase((database) {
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
      return unit;
    });
  }

  @override
  Future<Either<ExpenseCategoriesFailure, Unit>> reorder(List<int> ids) => _withDatabase((database) {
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
    return unit;
  });

  @override
  Future<Either<ExpenseCategoriesFailure, CategoryRemovalResult>> remove(int id, {required bool confirmUsed}) =>
      _withDatabase((database) {
        return database.write(() {
          final categories = database.box<ExpenseCategoryRecord>();
          final category = categories.get(id);
          if (category == null || category.isRemoved) {
            return CategoryRemovalResult.removed;
          }

          final expenses = database.box<GroupExpenseRecord>();
          final query = expenses.query(GroupExpenseRecord_.categoryId.equals(id)).build();
          try {
            if (!confirmUsed && query.count() > 0) {
              return CategoryRemovalResult.confirmationRequired;
            }
            if (confirmUsed) {
              _clearCategoryFromExpenses(expenses, query.find());
            }
          } finally {
            query.close();
          }

          _removeCategoryRecord(categories, category);
          return CategoryRemovalResult.removed;
        });
      });

  void _clearCategoryFromExpenses(Box<GroupExpenseRecord> expenses, List<GroupExpenseRecord> linkedExpenses) {
    for (final expense in linkedExpenses) {
      expense.categoryId = null;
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
