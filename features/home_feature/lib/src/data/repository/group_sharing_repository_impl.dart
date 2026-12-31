import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/shared_groups_local_source.dart';
import 'package:home_feature/src/data/source/shared_groups_remote_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';

final class GroupSharingRepositoryImpl implements GroupSharingRepository {
  const GroupSharingRepositoryImpl({
    required this._local,
    required this._remote,
    required this._categories,
    required this._groupsMapper,
    required this._expensesMapper,
    required this._mapper,
    required this._links,
  });

  final SharedGroupsLocalSource _local;
  final SharedGroupsRemoteSource _remote;
  final ExpenseCategoriesRepository _categories;
  final HomeGroupMapper _groupsMapper;
  final GroupExpenseMapper _expensesMapper;
  final SharedGroupMapper _mapper;
  final GroupInviteLink _links;

  @override
  String? get currentUserId => _remote.currentUserId;

  @override
  bool get isSignedIn => currentUserId != null;

  String? _accountForGroup(HomeGroup group) {
    final account = currentUserId;
    if (account == null) return null;
    if (group.sharedAccountId != account) return null;

    return account;
  }

  Future<Map<int, ExpenseCategory>> _categoryCatalog() async {
    final result = await _categories.load();
    final categories = result.getOrElse((_) {
      throw StateError('Categories unavailable');
    });

    final categoriesById = <int, ExpenseCategory>{};
    for (final category in categories) {
      categoriesById[category.id] = category;
    }

    return categoriesById;
  }

  Future<HomeGroup> _cache(DatabaseRow row, String account) async {
    bool isCurrentAccount() => currentUserId == account;

    if (!isCurrentAccount()) {
      throw StateError('Account changed');
    }

    final record = _mapper.fromGroup(row, account);
    final stored = await _local.cache(record, isCurrentAccount: isCurrentAccount);

    if (!isCurrentAccount()) {
      throw StateError('Account changed');
    }

    return _groupsMapper.toDomain(stored);
  }

  Future<void> refreshGroups() async {
    final account = currentUserId;
    if (account == null) return;
    final result = await _remote.groups();
    final rows = result.getOrElse((_) => const []);
    for (final row in rows) {
      if (account != currentUserId) return;
      try {
        await _cache(row, account);
      } on Object {
        // A malformed or stale remote group must not hide the remaining local groups.
        continue;
      }
    }
  }

  Future<HomeGroup?> refreshGroup(HomeGroupRecord record) async {
    final account = currentUserId;
    if (account == null) return null;
    if (record.sharedAccountId != account) return null;

    final result = await _remote.group(record.stableId);
    return result.match<Future<HomeGroup?>>(
      (_) async {
        if (record.isShared) return null;

        // Initial publication may have failed before creating the server group.
        return _groupsMapper.toDomain(record);
      },
      (row) {
        return _cache(row, account);
      },
    );
  }

  @override
  SharingResult<CreatedGroupInvitation> createInvitation(HomeGroup group, int? targetKey) async {
    final account = currentUserId;
    if (account == null) return const Left(GroupSharingFailure.signedOut);
    if (!_links.configuration.isValid) return const Left(GroupSharingFailure.invalidData);
    if (group.isShared && !group.sharedAdmin) return const Left(GroupSharingFailure.permission);
    try {
      Map<int, ExpenseCategory> categories = const {};
      if (!group.isShared) {
        categories = await _categoryCatalog();
      }

      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      final publication = await _local.beginPublication(group.id, account);
      final snapshot = _groupsMapper.toDomain(publication.group);
      final payload = _mapper.groupPayload(publication.group);

      final operations = _mapper.operationsPayload(
        group: snapshot,
        operations: publication.operations,
        categories: categories,
        account: account,
      );

      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      final result = await _remote.createInvitation(
        groupId: snapshot.stableId,
        group: payload,
        operations: operations,
        targetKey: targetKey,
      );
      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      return await result.match(
        (failure) async {
          return Left(failure);
        },
        (row) async {
          final groupData = row['group'] as DatabaseRow;
          final updatedGroup = await _cache(groupData, account);
          final invitation = _buildInvitation(row);

          final created = CreatedGroupInvitation(group: updatedGroup, invitation: invitation);
          return Right(created);
        },
      );
    } on PublicationPermissionFailure {
      return const Left(GroupSharingFailure.permission);
    } on Object {
      return const Left(GroupSharingFailure.storage);
    }
  }

  GroupInvitation _buildInvitation(DatabaseRow row) {
    final token = row['token'] as String;
    final expiration = row['expires_at'] as String;

    final link = _links.build(token);
    final expiresAt = DateTime.parse(expiration);

    return GroupInvitation(link: link, expiresAt: expiresAt);
  }

  @override
  SharingResult<Unit> revokeInvitations(HomeGroup group) async {
    final account = currentUserId;
    if (account == null) return const Left(GroupSharingFailure.signedOut);
    if (group.sharedAccountId != account) return const Left(GroupSharingFailure.permission);
    final result = await _remote.revoke(group.stableId);
    if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
    return result.map((_) => unit);
  }

  @override
  SharingResult<GroupInvitationPreview> preview(String token) async {
    final account = currentUserId;
    if (account == null) {
      return const Left(GroupSharingFailure.signedOut);
    }

    try {
      final result = await _remote.preview(token);
      if (currentUserId != account) {
        return const Left(GroupSharingFailure.signedOut);
      }

      return result.map(_mapper.fromInvitationPreview);
    } on Object {
      return const Left(GroupSharingFailure.invalidData);
    }
  }

  @override
  SharingResult<HomeGroup> join(String token, String name) async {
    final account = currentUserId;
    if (account == null) return const Left(GroupSharingFailure.signedOut);
    try {
      final result = await _remote.join(token, name);
      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      return await result.match(
        (failure) async {
          return Left(failure);
        },
        (row) async {
          final groupData = row['group'] as DatabaseRow;
          final group = await _cache(groupData, account);
          return Right(group);
        },
      );
    } on Object {
      return const Left(GroupSharingFailure.storage);
    }
  }

  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> loadExpenses(HomeGroup group) async {
    final account = _accountForGroup(group);
    if (account == null) {
      return const Left(ExpensesStorageFailure());
    }

    try {
      final result = await _remote.operations(group.stableId);
      if (currentUserId != account) return const Left(ExpensesStorageFailure());
      return result.match<Either<ExpensesStorageFailure, List<GroupExpense>>>(
        (_) => const Left(ExpensesStorageFailure()),
        (rows) {
          final expenses = <GroupExpense>[];
          for (final row in rows) {
            expenses.add(_mapper.fromOperation(group, row));
          }
          return Right(List.unmodifiable(expenses));
        },
      );
    } on Object {
      return const Left(ExpensesStorageFailure());
    }
  }

  Future<Either<ExpensesStorageFailure, Unit>> addExpense(HomeGroup group, NewGroupExpense expense) async {
    final account = _accountForGroup(group);
    if (account == null) {
      return const Left(ExpensesStorageFailure());
    }

    try {
      final expenseRecord = _expensesMapper.toRecord(group, expense);
      final categoryId = expenseRecord.categoryId;
      final isTransfer = expenseRecord.transferRecipientIndex != null;

      ExpenseCategory? category;
      if (!isTransfer && categoryId != null) {
        final categories = await _categoryCatalog();
        category = categories[categoryId];
      }

      final operationData = _mapper.operationPayload(
        group: group,
        record: expenseRecord,
        category: category,
        account: account,
      );

      if (account != currentUserId) {
        return const Left(ExpensesStorageFailure());
      }

      final result = await _remote.addOperation(group.stableId, operationData);

      if (account != currentUserId) {
        return const Left(ExpensesStorageFailure());
      }

      return result.match<Either<ExpensesStorageFailure, Unit>>((failure) {
        if (failure == GroupSharingFailure.conflict) {
          return const Left(ExpensesStorageFailure.operationConflict());
        }
        return const Left(ExpensesStorageFailure());
      }, (_) => const Right(unit));
    } on Object {
      return const Left(ExpensesStorageFailure());
    }
  }

  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, PreparedGroupEdit edit) async {
    final account = _accountForGroup(original);
    if (account == null || !original.sharedAdmin) {
      return const Left(GroupEditFailure.unavailable);
    }
    try {
      final record = _groupsMapper.toEditRecord(edit.updatedGroup);
      final payload = _mapper.groupPayload(record);
      final result = await _remote.edit(original.stableId, original.sharedRevision, payload);
      return await result.match(
        (failure) async {
          if (failure == GroupSharingFailure.conflict) {
            return const Left(GroupEditFailure.conflict);
          }
          if (failure == GroupSharingFailure.occupied) {
            return const Left(GroupEditFailure.participantOccupied);
          }
          if (failure == GroupSharingFailure.participantHasHistory) {
            return const Left(GroupEditFailure.participantHasHistory);
          }
          return const Left(GroupEditFailure.unavailable);
        },
        (row) async {
          final groupData = row['group'] as DatabaseRow;
          final group = await _cache(groupData, account);
          return Right(group);
        },
      );
    } on Object {
      return const Left(GroupEditFailure.unavailable);
    }
  }
}
