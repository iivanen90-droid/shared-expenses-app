import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';

final class ExpensesStorageFailure extends Failure {
  const ExpensesStorageFailure() : operationConflict = false;
  const ExpensesStorageFailure.operationConflict() : operationConflict = true;

  final bool operationConflict;
}

abstract interface class GroupExpensesRepository {
  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> load(HomeGroup group, {bool localOnly = false});
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense);
}
