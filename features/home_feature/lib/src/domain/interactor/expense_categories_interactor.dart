import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

final class ExpenseCategoriesInteractor {
  const ExpenseCategoriesInteractor({required this._repository});

  final ExpenseCategoriesRepository _repository;

  Future<Either<ExpenseCategoriesFailure, List<ExpenseCategory>>> load() => _repository.load();

  Future<Either<ExpenseCategoriesFailure, Unit>> add({required String name, required String emoji}) =>
      _repository.add(name: name, emoji: emoji);

  Future<Either<ExpenseCategoriesFailure, Unit>> reorder(List<int> ids) => _repository.reorder(ids);

  Future<Either<ExpenseCategoriesFailure, CategoryRemovalResult>> remove(int id, {required bool confirmUsed}) =>
      _repository.remove(id, confirmUsed: confirmUsed);
}
