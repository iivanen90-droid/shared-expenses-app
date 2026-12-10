import 'package:home_feature/src/domain/entity/expense_category.dart';

enum CategoryRemovalResult { removed, confirmationRequired }

abstract interface class ExpenseCategoriesRepository {
  Future<List<ExpenseCategory>> load();
  Future<void> add({required String name, required String emoji});
  Future<void> reorder(List<int> ids);

  Future<CategoryRemovalResult> remove(int id, {required bool confirmUsed});
}
