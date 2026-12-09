import 'package:home_feature/src/domain/entity/expense_category.dart';

abstract interface class ExpenseCategoriesRepository {
  Future<List<ExpenseCategory>> load();
  Future<void> add({required String name, required String emoji});
  Future<void> reorder(List<int> ids);

  /// Returns false if expenses use the category and removal needs confirmation.
  Future<bool> remove(int id, {required bool confirmUsed});
}
