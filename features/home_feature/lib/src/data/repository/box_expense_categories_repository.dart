import 'package:core/core.dart';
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

final class BoxExpenseCategoriesRepository implements ExpenseCategoriesRepository {
  const BoxExpenseCategoriesRepository({required this._openDatabase});

  final Future<ObjectBoxDatabase> Function() _openDatabase;

  List<ExpenseCategoryRecord> _activeRecords(Box<ExpenseCategoryRecord> box) {
    if (box.isEmpty()) {
      final defaults = [
        for (final entry in _builtInCategories.entries.indexed)
          ExpenseCategoryRecord(name: entry.$2.key, emoji: entry.$2.value, position: entry.$1, isBuiltIn: true),
      ];
      box.putMany(defaults, mode: PutMode.insert);
      return defaults;
    }

    final records = box.getAll().where((record) => !record.isRemoved).toList();
    records.sort((first, second) => first.position.compareTo(second.position));
    return records;
  }

  @override
  Future<List<ExpenseCategory>> load() async {
    final database = await _openDatabase();
    final records = database.write(() => _activeRecords(database.box<ExpenseCategoryRecord>()));
    return [
      for (final record in records)
        ExpenseCategory(id: record.id, name: record.name, emoji: record.emoji, isBuiltIn: record.isBuiltIn),
    ];
  }

  @override
  Future<void> add({required String name, required String emoji}) async {
    final title = name.trim();
    if (title.isEmpty || emoji.trim().isEmpty) throw ArgumentError('Category needs a name and emoji');

    final database = await _openDatabase();
    database.write(() {
      final box = database.box<ExpenseCategoryRecord>();
      final records = _activeRecords(box);
      final position = records.isEmpty ? 0 : records.last.position + 1;
      box.put(
        ExpenseCategoryRecord(name: title, emoji: emoji, position: position),
        mode: PutMode.insert,
      );
    });
  }

  @override
  Future<void> reorder(List<int> ids) async {
    final database = await _openDatabase();
    database.write(() {
      final box = database.box<ExpenseCategoryRecord>();
      final records = {for (final record in _activeRecords(box)) record.id: record};
      if (ids.length != records.length || ids.toSet().length != records.length || !ids.every(records.containsKey)) {
        throw StateError('Categories changed while reordering');
      }
      final reordered = [for (final (position, id) in ids.indexed) records[id]!..position = position];
      box.putMany(reordered, mode: PutMode.update);
    });
  }

  @override
  Future<bool> remove(int id, {required bool confirmUsed}) async {
    final database = await _openDatabase();
    return database.write(() {
      final categories = database.box<ExpenseCategoryRecord>();
      final category = categories.get(id);
      if (category == null || category.isRemoved) return true;

      final expenses = database.box<GroupExpenseRecord>();
      final query = expenses.query(GroupExpenseRecord_.categoryId.equals(id)).build();
      try {
        if (!confirmUsed && query.count() > 0) return false;
        if (confirmUsed) {
          final linkedExpenses = query.find();
          for (final expense in linkedExpenses) {
            expense.categoryId = null;
            expense.categoryEmoji = uncategorizedExpenseEmoji;
          }
          expenses.putMany(linkedExpenses, mode: PutMode.update);
        }
      } finally {
        query.close();
      }

      if (category.isBuiltIn) {
        // Retain the removal so the initial catalog cannot reappear.
        category.isRemoved = true;
        categories.put(category, mode: PutMode.update);
      } else {
        categories.remove(id);
      }
      return true;
    });
  }
}
