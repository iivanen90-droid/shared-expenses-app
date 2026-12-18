import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';

final class GroupExpensesRepositoryImpl implements GroupExpensesRepository {
  const GroupExpensesRepositoryImpl({required this._source, required this._mapper});

  final GroupExpensesSource _source;
  final GroupExpenseMapper _mapper;

  @override
  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> load(HomeGroup group) async {
    if (group.stableId.isEmpty) return const Right([]);
    try {
      final records = await _source.load(group.stableId);
      final expenses = records.map((record) => _mapper.toDomain(group, record));
      return Right(List<GroupExpense>.unmodifiable(expenses));
    } on Object {
      return const Left(ExpensesStorageFailure());
    }
  }

  @override
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense) async {
    if (group.stableId.isEmpty) return const Left(ExpensesStorageFailure());
    try {
      final record = _mapper.toRecord(group, expense);
      await _source.insert(group, record);
      return const Right(unit);
    } on Object {
      return const Left(ExpensesStorageFailure());
    }
  }
}
