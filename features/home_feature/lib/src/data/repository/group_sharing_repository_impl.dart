import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/sync_pass.dart';
import 'package:home_feature/src/data/source/shared_groups_local_source.dart';
import 'package:home_feature/src/data/source/shared_groups_remote_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/entity/sync_conflict.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';

final class GroupSharingRepositoryImpl implements GroupSharingRepository {
  GroupSharingRepositoryImpl({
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
  int _activeWrites = 0;
  // Direct edits wait for the previous writer. Background readers defer only this group.
  final _edits = <(String, String), Completer<void>>{};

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

  Future<HomeGroup> _cache(
    DatabaseRow row,
    String account, {
    required int request,
    String? acknowledgedEdit,
    String? replaceChange,
  }) async {
    bool isCurrentAccount() => currentUserId == account;

    if (!isCurrentAccount()) {
      throw StateError('Account changed');
    }

    final record = _mapper.fromGroup(row, account);
    final stored = await _local.cache(
      record,
      isCurrentAccount: isCurrentAccount,
      request: request,
      acknowledgedEdit: acknowledgedEdit,
      replaceChange: replaceChange,
    );

    if (!isCurrentAccount()) {
      throw StateError('Account changed');
    }

    return _groupsMapper.toDomain(stored);
  }

  Future<void> _acceptPublishedGroup(SyncConflict choice, int listedRevision, int request, SyncPass pass) async {
    final account = choice.account;
    final id = choice.id;
    final result = await _remote.operations(id);
    if (currentUserId != account) return;
    final rows = result.toNullable();
    if (rows == null) {
      final failureResult = result.swap();
      final failure = failureResult.toNullable();
      pass.reportFailure(failure);
      return;
    }

    // Recheck membership after fetching the operations, before replacing personal data.
    final latest = await _remote.group(id);
    if (currentUserId != account) return;
    final row = latest.toNullable();
    if (row == null) {
      final failureResult = latest.swap();
      final failure = failureResult.toNullable();
      pass.reportFailure(failure);
      return;
    }
    if (row['id'] != id) return;
    final record = _mapper.fromGroup(row, account);
    if (record.sharedRevision != listedRevision) return;
    final group = _groupsMapper.toDomain(record);
    for (final operation in rows) {
      _mapper.fromOperation(group, operation);
    }
    await _local.cache(
      record,
      request: request,
      isCurrentAccount: () => currentUserId == account,
      personalChange: choice.changeId,
      publishedOperations: rows,
    );
    pass.conflicts.remove(choice);
  }

  Future<void> refreshGroups({SyncPass? pass}) async {
    final account = currentUserId;
    if (account == null) return;
    // Publishing, joining and adding operations can change membership or the outbox.
    if (_activeWrites > 0) {
      pass?.deferRefresh();
      return;
    }
    final request = _local.beginRequest();
    final result = await _remote.groups();
    if (currentUserId != account) return;
    if (_activeWrites > 0) {
      pass?.deferRefresh();
      return;
    }
    final rows = result.toNullable();
    if (rows == null) {
      final failureResult = result.swap();
      final failure = failureResult.toNullable();
      pass?.reportFailure(failure);
      return;
    }
    if (rows.every((row) => row['id'] is String)) {
      final activeIds = rows.map((row) => row['id'] as String).toSet();
      try {
        await _local.hideRevoked(account, activeIds, request);
      } on Object {
        pass?.incomplete = true;
        return;
      }
    }
    for (final row in rows) {
      if (account != currentUserId) return;
      final id = row['id'];
      if (id is! String) {
        pass?.incomplete = true;
        continue;
      }
      if (_edits.containsKey((account, id))) {
        pass?.deferRefresh();
        continue;
      }
      try {
        final choice = pass?.publicationFor(account, id);
        if (pass != null && choice != null) {
          final revision = row['revision'] as int;
          await _acceptPublishedGroup(choice, revision, request, pass);
          continue;
        }
        final replaceChange = pass?.replacementFor(account, id, shared: true);
        final group = await _cache(row, account, request: request, replaceChange: replaceChange);
        if (currentUserId != account) return;
        final refreshed = await _flushShared(group, request, pass: pass);
        if (currentUserId != account) return;
        final staleRequest = _local.isStale(account, id, request);
        if (staleRequest) {
          pass?.deferRefresh();
          continue;
        }
        if (refreshed == null) {
          pass?.incomplete = true;
          continue;
        }
        final loaded = await loadExpenses(refreshed, pass: pass);
        if (currentUserId != account) return;
        if (loaded.isLeft()) {
          final superseded = _local.isStale(account, id, request);
          if (superseded) pass?.deferRefresh();
          pass?.incomplete = true;
        }
      } on Object {
        if (currentUserId != account) return;
        // A newer detail response may supersede one row without invalidating the list.
        final staleRequest = _local.isStale(account, id, request);
        if (staleRequest) {
          pass?.deferRefresh();
        } else {
          pass?.incomplete = true;
        }
      }
    }
  }

  Future<HomeGroup?> refreshGroup(HomeGroupRecord record) async {
    final account = currentUserId;
    if (account == null) return null;
    if (record.sharedAccountId != account) return null;

    final request = _local.beginRequest();
    final result = await _remote.group(record.stableId);
    if (currentUserId != account) return null;
    final staleRequest = _local.isStale(account, record.stableId, request);
    if (staleRequest) return null;
    return result.match<Future<HomeGroup?>>(
      (failure) async {
        if (currentUserId != account) return null;
        if (record.deleted) return null;
        if (record.isShared && failure != GroupSharingFailure.connection) return null;

        // Initial publication may have failed before creating the server group.
        return _groupsMapper.toDomain(record);
      },
      (row) async {
        try {
          if (_edits.containsKey((account, record.stableId))) {
            final expected = _groupsMapper.toDomain(record);
            final stored = await _local.readShared(expected);
            if (currentUserId != account) return null;
            final staleRequest = _local.isStale(account, record.stableId, request);
            if (staleRequest) return null;
            return _groupsMapper.toDomain(stored);
          }
          final group = await _cache(row, account, request: request);
          final refreshed = await _flushShared(group, request);
          final staleRequest = _local.isStale(account, record.stableId, request);
          if (staleRequest) return null;
          return refreshed;
        } on PublicationPermissionFailure {
          return null;
        }
      },
    );
  }

  @override
  SharingResult<CreatedGroupInvitation> createInvitation(HomeGroup group, int? targetKey) async {
    final account = currentUserId;
    if (account == null) return const Left(GroupSharingFailure.signedOut);
    if (!_links.configuration.isValid) return const Left(GroupSharingFailure.invalidData);
    if (group.isShared && !group.sharedAdmin) return const Left(GroupSharingFailure.permission);
    _activeWrites++;
    try {
      Map<int, ExpenseCategory> categories = const {};
      if (!group.isShared) {
        categories = await _categoryCatalog();
      }

      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      final publication = await _local.beginPublication(group.id, account);
      final snapshot = _groupsMapper.toDomain(publication.group);
      final payload = _mapper.groupPayload(publication.group);
      if (!snapshot.isShared) {
        payload['sync_revision'] = publication.group.syncRevision;
        payload['change_id'] = publication.group.pendingChangeId;
      }

      final operations = _mapper.operationsPayload(
        group: snapshot,
        operations: publication.operations,
        categories: categories,
        account: account,
      );

      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      final request = _local.beginRequest();
      final result = await _remote.createInvitation(
        groupId: snapshot.stableId,
        group: payload,
        operations: operations,
        targetKey: targetKey,
      );
      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      return await result.match(
        (failure) async {
          if (!snapshot.isShared && failure == GroupSharingFailure.conflict) {
            await _local.releasePublication(publication.group);
          }
          return Left(failure);
        },
        (row) async {
          final groupData = row['group'] as DatabaseRow;
          final updatedGroup = await _cache(groupData, account, request: request);
          final invitation = _buildInvitation(row);

          final created = CreatedGroupInvitation(group: updatedGroup, invitation: invitation);
          return Right(created);
        },
      );
    } on PublicationPermissionFailure {
      return const Left(GroupSharingFailure.permission);
    } on Object {
      return const Left(GroupSharingFailure.storage);
    } finally {
      _activeWrites--;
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
    _activeWrites++;
    try {
      final request = _local.beginRequest();
      final result = await _remote.join(token, name);
      if (currentUserId != account) return const Left(GroupSharingFailure.signedOut);
      return await result.match(
        (failure) async {
          return Left(failure);
        },
        (row) async {
          final groupData = row['group'] as DatabaseRow;
          final group = await _cache(groupData, account, request: request);
          return Right(group);
        },
      );
    } on Object {
      return const Left(GroupSharingFailure.storage);
    } finally {
      _activeWrites--;
    }
  }

  Future<HomeGroup?> _flushShared(HomeGroup group, int request, {SyncPass? pass}) async {
    final account = _accountForGroup(group);
    if (account == null) return null;

    final key = (account, group.stableId);
    if (_edits.containsKey(key)) {
      pass?.deferRefresh();
      return null;
    }
    final writer = Completer<void>();
    _edits[key] = writer;
    final HomeGroupRecord stored;
    try {
      stored = await _local.readShared(group);
      if (currentUserId != account) return null;
      final staleRequest = _local.isStale(account, group.stableId, request);
      if (staleRequest) {
        pass?.deferRefresh();
        return null;
      }

      final editId = stored.pendingChangeId;
      if (editId != null && editId.isNotEmpty) {
        final updated = await _flushSharedEdit(stored, editId, request, pass);
        if (currentUserId != account) return null;
        // Queued operations may reference participants created by the pending edit.
        if (updated == null) {
          pass?.incomplete = true;
          return group;
        }
        group = updated;
      }
    } finally {
      _edits.remove(key);
      writer.complete();
    }

    final pending = _local.operations(stored.queuedOperations);
    await _flushSharedOperations(group, pending, pass);
    if (currentUserId != account) return null;
    return group;
  }

  Future<HomeGroup?> _flushSharedEdit(HomeGroupRecord stored, String editId, int request, SyncPass? pass) async {
    final account = stored.sharedAccountId;
    final payload = _mapper.groupPayload(stored);
    final result = await _remote.edit(stored.stableId, stored.sharedRevision, payload);
    if (currentUserId != account) return null;

    final response = result.toNullable();
    final DatabaseRow row;
    if (response != null) {
      row = response['group'] as DatabaseRow;
    } else {
      final failureResult = result.swap();
      final failure = failureResult.toNullable();
      if (failure != GroupSharingFailure.conflict) {
        pass?.reportFailure(failure);
        return null;
      }

      // A lost response can look like a conflict. Only acknowledge an exact match.
      final latest = await _remote.group(stored.stableId);
      if (currentUserId != account) return null;
      final remote = latest.toNullable();
      if (remote == null) {
        final latestFailureResult = latest.swap();
        final latestFailure = latestFailureResult.toNullable();
        pass?.reportFailure(latestFailure);
        return null;
      }
      final expectedRevision = stored.sharedRevision + 1;
      final revisionMatches = remote['revision'] == expectedRevision;

      final current = _mapper.fromGroup(remote, account);
      final actual = _mapper.groupPayload(current);
      final actualJson = jsonEncode(actual);
      final expectedJson = jsonEncode(payload);
      if (!revisionMatches || actualJson != expectedJson) {
        final queued = _local.operations(stored.queuedOperations);
        if (queued.isNotEmpty) {
          pass?.blocked = true;
          return null;
        }
        if (pass != null) {
          final conflict = SyncConflict(
            account: account,
            id: stored.stableId,
            name: stored.name,
            changeId: editId,
            shared: true,
          );
          pass.conflicts.add(conflict);
        }
        return null;
      }
      row = remote;
    }

    final updated = await _cache(row, account, request: request, acknowledgedEdit: editId);
    if (currentUserId != account) return null;
    if (updated.remoteState == GroupRemoteState.pending) return null;
    return updated;
  }

  Future<void> _flushSharedOperations(HomeGroup group, List<DatabaseRow> pending, SyncPass? pass) async {
    final account = group.sharedAccountId;
    for (final operation in pending) {
      if (currentUserId != account) return;
      final result = await _remote.addOperation(group.stableId, operation);
      if (currentUserId != account) return;
      if (result.isLeft()) {
        final failures = result.swap();
        final failure = failures.toNullable();
        if (failure == GroupSharingFailure.conflict) pass?.blocked = true;
        pass?.reportFailure(failure);
        continue;
      }
      await _local.finishOperation(group, operation, accepted: true);
    }
  }

  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> loadExpenses(
    HomeGroup group, {
    SyncPass? pass,
    bool localOnly = false,
  }) async {
    final account = _accountForGroup(group);
    if (account == null) return const Left(ExpensesStorageFailure());

    try {
      final request = _local.beginRequest();
      List<DatabaseRow>? rows;
      if (!localOnly) {
        final result = await _remote.operations(group.stableId);
        if (currentUserId != account) return const Left(ExpensesStorageFailure());
        final failureResult = result.swap();
        final failure = failureResult.toNullable();
        if (failure != null) {
          pass?.reportFailure(failure);
          if (failure != GroupSharingFailure.connection) return const Left(ExpensesStorageFailure());
        }
        rows = result.toNullable();
      }

      final List<DatabaseRow> localRows;
      final categories = <String, ExpenseCategory>{};
      final received = <GroupExpense>[];
      if (rows == null) {
        final stored = await _local.readShared(group);
        if (stored.sharedOperations == null) return const Left(ExpensesStorageFailure());
        final cached = _local.operations(stored.sharedOperations);
        final pending = _local.operations(stored.queuedOperations);
        localRows = [...pending, ...cached];
      } else {
        // Validate the response before replacing a usable offline cache.
        final mapped = _mapper.fromOperations(group, rows, categories);
        received.addAll(mapped);
        localRows = await _local.cacheOperations(group, rows, request: request);
      }
      if (currentUserId != account) return const Left(ExpensesStorageFailure());

      final localExpenses = _mapper.fromOperations(group, localRows, categories);
      final expenses = <String, GroupExpense>{};
      final combined = [...localExpenses, ...received];
      for (final expense in combined) {
        expenses[expense.stableId] = expense;
      }
      final resultExpenses = List<GroupExpense>.unmodifiable(expenses.values);
      return Right(resultExpenses);
    } on Object {
      return const Left(ExpensesStorageFailure());
    }
  }

  Future<Either<ExpensesStorageFailure, Unit>> addExpense(HomeGroup group, NewGroupExpense expense) async {
    final account = _accountForGroup(group);
    if (account == null) {
      return const Left(ExpensesStorageFailure());
    }

    _activeWrites++;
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

      final stored = await _local.queueOperation(group, operationData);
      if (account != currentUserId) return const Left(ExpensesStorageFailure());
      if (stored.pendingChangeId != '') return const Right(unit);
      final result = await _remote.addOperation(group.stableId, operationData);
      if (account != currentUserId) return const Left(ExpensesStorageFailure());
      final failureResult = result.swap();
      final failure = failureResult.toNullable();
      if (failure == GroupSharingFailure.connection) return const Right(unit);

      final accepted = result.isRight();
      await _local.finishOperation(group, operationData, accepted: accepted);
      if (failure == GroupSharingFailure.conflict) {
        return const Left(ExpensesStorageFailure.operationConflict());
      }
      if (failure != null) return const Left(ExpensesStorageFailure());
      return const Right(unit);
    } on Object {
      return const Left(ExpensesStorageFailure());
    } finally {
      _activeWrites--;
    }
  }

  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, PreparedGroupEdit edit) async {
    final account = _accountForGroup(original);
    if (account == null) return const Left(GroupEditFailure.unavailable);
    if (!original.sharedAdmin) {
      return const Left(GroupEditFailure.unavailable);
    }
    final key = (account, original.stableId);
    var active = _edits[key];
    while (active != null) {
      await active.future;
      active = _edits[key];
      if (currentUserId != account) return const Left(GroupEditFailure.unavailable);
    }
    final writer = Completer<void>();
    _edits[key] = writer;
    try {
      final previous = await _local.readShared(original);
      if (currentUserId != account) return const Left(GroupEditFailure.unavailable);
      final record = await _local.queueEdit(original, edit.updatedGroup);
      if (currentUserId != account) return const Left(GroupEditFailure.unavailable);
      final payload = _mapper.groupPayload(record);
      final request = _local.beginRequest();
      final result = await _remote.edit(original.stableId, original.sharedRevision, payload);
      if (currentUserId != account) return const Left(GroupEditFailure.unavailable);

      return await result.match(
        (failure) async {
          if (failure == GroupSharingFailure.connection) {
            final domainGroup = _groupsMapper.toDomain(record);
            return Right(domainGroup);
          }
          await _local.restoreEdit(previous, record.pendingChangeId);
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
          var acknowledgment = request;
          // An overlapping list may have advanced the generation while skipping this edit.
          if (_local.isStale(account, original.stableId, request)) {
            acknowledgment = _local.beginRequest();
            final current = await _local.readShared(original);
            if (current.pendingChangeId != record.pendingChangeId) {
              return const Left(GroupEditFailure.conflict);
            }
          }
          final group = await _cache(
            groupData,
            account,
            request: acknowledgment,
            acknowledgedEdit: record.pendingChangeId,
          );
          return Right(group);
        },
      );
    } on Object {
      return const Left(GroupEditFailure.unavailable);
    } finally {
      _edits.remove(key);
      writer.complete();
    }
  }
}
