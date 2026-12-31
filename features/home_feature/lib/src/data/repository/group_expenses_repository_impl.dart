import 'package:core/core.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';

final class GroupExpensesRepositoryImpl implements GroupExpensesRepository {
  const GroupExpensesRepositoryImpl({required this._source, required this._mapper, this._sharing});

  final GroupExpensesSource _source;
  final GroupExpenseMapper _mapper;
  final GroupSharingRepositoryImpl? _sharing;

  @override
  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> load(HomeGroup group) async {
    final sharing = _sharing;
    final accountId = sharing?.currentUserId;
    final hasAccess = group.belongsTo(accountId);
    if (!hasAccess) {
      return const Left(ExpensesStorageFailure());
    }

    if (group.isShared) {
      if (sharing == null) return const Left(ExpensesStorageFailure());
      return sharing.loadExpenses(group);
    }
    if (group.stableId.isEmpty) return const Right([]);
    try {
      final records = await _source.load(group);
      final currentAccountId = sharing?.currentUserId;
      final stillHasAccess = group.belongsTo(currentAccountId);
      if (!stillHasAccess) {
        return const Left(ExpensesStorageFailure());
      }
      final mappedExpenses = records.map((record) => _mapper.toDomain(group, record));
      final expenses = List<GroupExpense>.unmodifiable(mappedExpenses);
      return Right(expenses);
    } on Object {
      return const Left(ExpensesStorageFailure());
    }
  }

  @override
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense) async {
    final accountId = _sharing?.currentUserId;
    final hasAccess = group.belongsTo(accountId);
    if (!hasAccess) {
      return const Left(ExpensesStorageFailure());
    }
    if (group.sharingPending) return const Left(ExpensesStorageFailure());
    if (group.isShared) {
      final sharing = _sharing;
      if (sharing == null) return const Left(ExpensesStorageFailure());
      return sharing.addExpense(group, expense);
    }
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
