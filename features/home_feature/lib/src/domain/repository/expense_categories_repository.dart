import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';

enum ExpenseCategoriesFailure { storage, invalidInput, orderChanged }

enum CategoryRemovalResult { removed, confirmationRequired }

abstract interface class ExpenseCategoriesRepository {
  Future<Either<ExpenseCategoriesFailure, List<ExpenseCategory>>> load();
  Future<Either<ExpenseCategoriesFailure, Unit>> add({required String name, required String emoji});
  Future<Either<ExpenseCategoriesFailure, Unit>> reorder(List<int> ids);

  Future<Either<ExpenseCategoriesFailure, CategoryRemovalResult>> remove(int id, {required bool confirmUsed});
}
