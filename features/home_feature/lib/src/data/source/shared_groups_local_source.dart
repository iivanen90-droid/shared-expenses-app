import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:uuid/uuid.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

final class PublicationPermissionFailure implements Exception {
  const PublicationPermissionFailure();
}

typedef GroupPublication = ({HomeGroupRecord group, List<GroupExpenseRecord> operations});

final class SharedGroupsLocalSource {
  SharedGroupsLocalSource({required this._groups});

  final BoxHomeGroupsSource _groups;

  // Only committed responses supersede an earlier request. A failed refresh
  // must not invalidate a successful one that is still in flight.
  int _sequence = 0;
  final _lists = <String, int>{};
  final _individual = <(String, String), int>{};
  // Fetching operations must not supersede a concurrent membership revocation.
  final _operationSnapshots = <(String, String), int>{};

  int beginRequest() => ++_sequence;

  bool isStale(String account, String groupId, int request) {
    final latestList = _lists[account] ?? 0;
    if (request < latestList) return true;
    final latestGroup = _individual[(account, groupId)] ?? 0;
    return request < latestGroup;
  }

  /// Freeze local writes before taking the publication snapshot. A timed-out
  /// publication can then be retried without losing a concurrent local edit.
  Future<GroupPublication> beginPublication(int groupId, String account) async {
    final database = await _groups.openDatabase();
    return database.write(() {
      final currentAccount = _groups.currentAccount;
      if (currentAccount != account) throw const PublicationPermissionFailure();

      final box = database.box<HomeGroupRecord>();
      final group = box.get(groupId);
      if (group == null) throw StateError('Group missing');
      if (group.deleted) throw StateError('Group missing');
      if (group.ownerId.isNotEmpty && group.ownerId != account) throw const PublicationPermissionFailure();
      if (group.sharedAccountId.isNotEmpty && group.sharedAccountId != account) {
        throw const PublicationPermissionFailure();
      }

      final operations = <GroupExpenseRecord>[];
      if (!group.isShared) {
        final expenseBox = database.box<GroupExpenseRecord>();
        final groupStableId = group.stableId;
        final condition = GroupExpenseRecord_.groupStableId.equals(groupStableId);
        final queryBuilder = expenseBox.query(condition);
        final query = queryBuilder.build();
        try {
          final records = query.find();
          operations.addAll(records);
        } finally {
          query.close();
        }
        group.ownerId = account;
        group.sharedAccountId = account;
        group.remoteState = GroupRemoteState.pending.name;
        box.put(group, mode: PutMode.update);
      }
      return (group: group, operations: operations);
    });
  }

  Future<void> releasePublication(HomeGroupRecord snapshot) async {
    final database = await _groups.openDatabase();
    database.write(() {
      final box = database.box<HomeGroupRecord>();
      final record = box.get(snapshot.id);
      if (record == null) return;
      if (record.isShared) return;
      if (record.ownerId != _groups.currentAccount) return;
      if (record.sharedAccountId != snapshot.sharedAccountId) return;
      if (record.pendingChangeId != snapshot.pendingChangeId) return;
      record.sharedAccountId = '';
      record.remoteState = GroupRemoteState.notConfirmed.name;
      box.put(record, mode: PutMode.update);
    });
  }

  void _validatePublication(
    HomeGroupRecord? existing,
    HomeGroupRecord remoteGroup,
    String personalChange,
    List<DatabaseRow>? publishedOperations,
  ) {
    final account = remoteGroup.sharedAccountId;
    if (existing == null) throw StateError('Personal group missing');
    if (existing.stableId != remoteGroup.stableId) throw StateError('Group changed');
    if (existing.ownerId != account) throw const PublicationPermissionFailure();
    if (existing.isShared) throw StateError('Already shared');
    if (personalChange.isEmpty) throw StateError('Missing change identity');
    if (existing.sharedAccountId.isNotEmpty) throw StateError('Publication in progress');
    if (existing.pendingChangeId != personalChange) throw StateError('Local edit changed');
    if (account != _groups.currentAccount) throw const PublicationPermissionFailure();
    if (remoteGroup.ownerId != account) throw const PublicationPermissionFailure();
    if (!remoteGroup.sharedAdmin) throw const PublicationPermissionFailure();
    if (publishedOperations == null) throw StateError('Missing operations');
    final queued = operations(existing.queuedOperations);
    if (queued.isNotEmpty) throw StateError('Queued operations');
  }

  // Both the operation removal and the group update run in the caller's write transaction.
  void _replacePersonalOperations(
    Box<GroupExpenseRecord> expenses,
    HomeGroupRecord remoteGroup,
    List<DatabaseRow>? publishedOperations,
  ) {
    final id = remoteGroup.stableId;
    remoteGroup.sharedOperations = jsonEncode(publishedOperations);
    final byGroup = GroupExpenseRecord_.groupStableId.equals(id, caseSensitive: true);
    final builder = expenses.query(byGroup);
    final personalExpenses = builder.build();
    try {
      personalExpenses.remove();
    } finally {
      personalExpenses.close();
    }
  }

  Future<HomeGroupRecord> cache(
    HomeGroupRecord remoteGroup, {
    required bool Function() isCurrentAccount,
    required int request,
    String? acknowledgedEdit,
    String? replaceChange,
    String? personalChange,
    List<DatabaseRow>? publishedOperations,
  }) async {
    final database = await _groups.openDatabase();
    final account = remoteGroup.sharedAccountId;
    final id = remoteGroup.stableId;
    final stored = database.write(() {
      if (!isCurrentAccount()) throw const PublicationPermissionFailure();
      final staleRequest = isStale(account, id, request);
      if (staleRequest) throw const PublicationPermissionFailure();
      final box = database.box<HomeGroupRecord>();
      final condition = HomeGroupRecord_.stableId.equals(remoteGroup.stableId, caseSensitive: true);
      final queryBuilder = box.query(condition);
      final query = queryBuilder.build();
      try {
        final matches = query.find();
        final candidates = matches.where((candidate) {
          if (!candidate.isShared) return candidate.ownerId == remoteGroup.sharedAccountId;
          return candidate.sharedAccountId == remoteGroup.sharedAccountId;
        }).toList();
        final existing = candidates.isEmpty ? null : candidates.single;
        if (personalChange != null) {
          _validatePublication(existing, remoteGroup, personalChange, publishedOperations);
        }
        if (existing != null) {
          final deletedPersonal = existing.deleted && !existing.isShared;
          if (deletedPersonal && personalChange == null) {
            throw StateError('Group deleted');
          }
          if (existing.ownerId.isEmpty) {
            throw StateError('Group identity conflict');
          }
          if (existing.ownerId != remoteGroup.ownerId) {
            throw StateError('Group identity conflict');
          }
          final sameAccount = existing.sharedAccountId == remoteGroup.sharedAccountId;
          final hasNewerRevision = existing.sharedRevision > remoteGroup.sharedRevision;
          if (existing.isShared && sameAccount && hasNewerRevision) {
            return existing;
          }
          final pending = existing.pendingChangeId;
          final isPersonal = existing.sharedAccountId.isEmpty;
          final hasPendingChanges = pending != null && pending.isNotEmpty;
          if (isPersonal && hasPendingChanges) {
            if (personalChange == null) throw StateError('Local changes pending');
            final expenses = database.box<GroupExpenseRecord>();
            _replacePersonalOperations(expenses, remoteGroup, publishedOperations);
          }
          if (existing.isShared) {
            // Queued operations can refer to participants that exist only in the local edit.
            final confirmed = replaceChange != null && pending == replaceChange;
            var approved = false;
            if (confirmed) {
              final queuedOperations = operations(existing.queuedOperations);
              approved = queuedOperations.isEmpty;
            }
            final isUnacknowledged = pending != acknowledgedEdit;
            final shouldKeepPending = hasPendingChanges && isUnacknowledged && !approved;
            if (shouldKeepPending) {
              if (existing.deleted) {
                existing.deleted = false;
                box.put(existing, mode: PutMode.update);
              }
              return existing;
            }
            remoteGroup.sharedOperations = existing.sharedOperations;
            remoteGroup.queuedOperations = existing.queuedOperations;
          }
          remoteGroup.id = existing.id;
        }
        final storedId = box.put(remoteGroup);
        remoteGroup.id = storedId;
        return remoteGroup;
      } finally {
        query.close();
      }
    });
    final latestList = _lists[account];
    if (request != latestList) {
      _individual[(account, id)] = request;
    }
    return stored;
  }

  Future<void> hideRevoked(String account, Set<String> activeIds, int request) async {
    final database = await _groups.openDatabase();
    if (account != _groups.currentAccount) return;
    final latestList = _lists[account] ?? 0;
    if (request < latestList) return;
    database.write(() {
      final box = database.box<HomeGroupRecord>();
      final condition = HomeGroupRecord_.sharedAccountId.equals(account);
      final builder = box.query(condition);
      final query = builder.build();
      try {
        final records = query.find();
        for (final record in records) {
          if (!record.isShared) continue;
          if (record.deleted) continue;
          if (activeIds.contains(record.stableId)) continue;
          final staleRequest = isStale(account, record.stableId, request);
          if (staleRequest) continue;
          record.deleted = true;
          record.sharedOperations = null;
          box.put(record, mode: PutMode.update);
        }
      } finally {
        query.close();
      }
    });
    _lists[account] = request;
    _individual.removeWhere((key, sequence) => key.$1 == account && sequence <= request);
    _operationSnapshots.removeWhere((key, sequence) => key.$1 == account && sequence <= request);
  }

  Future<HomeGroupRecord> readShared(HomeGroup group) async {
    final stored = await _groups.getGroupById(group.id);
    return _requireMembership(group, stored);
  }

  HomeGroupRecord _requireMembership(HomeGroup group, HomeGroupRecord? stored) {
    if (stored == null) throw StateError('Group unavailable');
    if (!stored.isShared) throw StateError('Group unavailable');
    final accountId = _groups.currentAccount;
    final hasAccess = stored.belongsTo(accountId);
    if (!hasAccess) {
      throw StateError('Account changed');
    }
    if (stored.sharedAccountId != group.sharedAccountId) throw StateError('Account changed');
    if (stored.stableId != group.stableId) throw StateError('Group changed');
    if (stored.sharedRevision != group.sharedRevision) throw StateError('Revision changed');
    return stored;
  }

  List<DatabaseRow> operations(String? json) {
    if (json == null) return [];
    final decoded = jsonDecode(json);
    final rows = decoded as List;
    return rows.cast<DatabaseRow>().toList();
  }

  Future<HomeGroupRecord> _updateShared(HomeGroup group, void Function(HomeGroupRecord) update) async {
    final database = await _groups.openDatabase();
    return _writeShared(database, group, update);
  }

  HomeGroupRecord _writeShared(ObjectBoxDatabase database, HomeGroup group, void Function(HomeGroupRecord) update) {
    return database.write(() {
      final box = database.box<HomeGroupRecord>();
      final record = box.get(group.id);
      final stored = _requireMembership(group, record);
      update(stored);
      box.put(stored, mode: PutMode.update);
      return stored;
    });
  }

  bool _matchesPublication(HomeGroupRecord group, GroupExpenseRecord expense, DatabaseRow row) {
    if (row['amount'] != expense.amountInMinorUnits) return false;
    if (row['currency_code'] != expense.currencyCode) return false;
    if (row['title'] != expense.title) return false;
    final utcDay = expense.day.toUtc();
    final isoDate = utcDay.toIso8601String();
    final day = isoDate.substring(0, 10);
    if (row['day'] != day) return false;
    if (row['category_emoji'] != expense.categoryEmoji) return false;
    final key = expense.categoryKey;
    if (key != null && key != row['category_key']) return false;
    if (expense.categoryId != null && row['category_key'] == null) return false;

    final keys = group.participantKeys;
    final payer = expense.payerIndex;
    if (payer < 0 || payer >= keys.length) return false;
    if (row['payer_key'] != keys[payer]) return false;
    final recipient = expense.transferRecipientIndex;
    if (recipient != null) {
      if (recipient < 0 || recipient >= keys.length) return false;
      if (row['recipient_key'] != keys[recipient]) return false;
    } else if (row['recipient_key'] != null) {
      return false;
    }

    final expectedSplit = <int>[];
    for (final index in expense.splitParticipantIndices) {
      if (index < 0 || index >= keys.length) return false;
      expectedSplit.add(keys[index]);
    }
    final split = row['split_keys'] as List;
    return listEquals(expectedSplit, split.cast<int>());
  }

  void _removePublishedHistory(ObjectBoxDatabase database, HomeGroupRecord record, List<DatabaseRow> rows) {
    if (!record.sharedAdmin || record.ownerId != record.sharedAccountId) return;
    if (record.pendingChangeId != '') return;

    final expenses = database.box<GroupExpenseRecord>();
    final condition = GroupExpenseRecord_.groupStableId.equals(record.stableId, caseSensitive: true);
    final builder = expenses.query(condition);
    final query = builder.build();
    try {
      final personal = query.find();
      if (personal.isEmpty) return;
      // Personal operations have no owner column. Never delete ambiguous history.
      final groups = database.box<HomeGroupRecord>();
      final sameId = HomeGroupRecord_.stableId.equals(record.stableId, caseSensitive: true);
      final ownerQuery = groups.query(sameId);
      final owners = ownerQuery.build();
      try {
        if (owners.count() != 1) return;
      } finally {
        owners.close();
      }
      final published = <String, DatabaseRow>{};
      for (final row in rows) {
        final id = row['id'] as String;
        published[id] = row;
      }
      if (published.length != rows.length) return;
      for (final expense in personal) {
        final row = published[expense.stableId];
        if (row == null) return;
        if (!_matchesPublication(record, expense, row)) return;
      }
      final ids = personal.map((expense) => expense.id).toList();
      expenses.removeMany(ids);
    } finally {
      query.close();
    }
  }

  Future<List<DatabaseRow>> cacheOperations(HomeGroup group, List<DatabaseRow> rows, {required int request}) async {
    final receivedIds = rows.map((row) => row['id']).toSet();
    final additional = <DatabaseRow>[];
    final key = (group.sharedAccountId, group.stableId);
    final database = await _groups.openDatabase();
    final latest = _operationSnapshots[key] ?? 0;
    final staleMembership = isStale(group.sharedAccountId, group.stableId, request);
    final current = !staleMembership && request >= latest;
    _writeShared(database, group, (record) {
      // Shared operations are append-only. Preserve acknowledgements and refreshes
      // committed after this request started, including their offline representation.
      final cached = operations(record.sharedOperations);
      final newer = cached.where((item) {
        final id = item['id'];
        return !receivedIds.contains(id);
      }).toList();
      if (current) {
        final merged = [...newer, ...rows];
        final encodedOperations = jsonEncode(merged);
        record.sharedOperations = encodedOperations;
        if (newer.isEmpty) _removePublishedHistory(database, record, rows);
      }

      final pending = operations(record.queuedOperations);
      additional.addAll(pending);
      additional.addAll(newer);
    });
    if (current) _operationSnapshots[key] = request;
    return additional;
  }

  Future<HomeGroupRecord> queueOperation(HomeGroup group, DatabaseRow row) {
    return _updateShared(group, (record) {
      final pending = operations(record.queuedOperations);
      final duplicate = pending.any((item) => item['id'] == row['id']);
      if (duplicate) throw StateError('Duplicate operation');
      pending.add(row);
      final encodedQueue = jsonEncode(pending);
      record.queuedOperations = encodedQueue;
    });
  }

  Future<void> finishOperation(HomeGroup group, DatabaseRow row, {required bool accepted}) async {
    await _updateShared(group, (record) {
      // Until the first full snapshot exists, keep the durable copy for idempotent
      // replay. A single confirmed operation cannot stand in for the whole history.
      if (accepted && record.sharedOperations == null) return;

      final pending = operations(record.queuedOperations);
      pending.removeWhere((item) => item['id'] == row['id']);
      final encodedQueue = jsonEncode(pending);
      record.queuedOperations = encodedQueue;
      if (!accepted) return;

      final cached = operations(record.sharedOperations);
      final known = cached.any((item) => item['id'] == row['id']);
      if (known) return;
      cached.insert(0, row);
      final encodedOperations = jsonEncode(cached);
      record.sharedOperations = encodedOperations;
    });
  }

  Future<void> restoreEdit(HomeGroupRecord previous, String? rejectedId) async {
    final database = await _groups.openDatabase();
    database.write(() {
      final box = database.box<HomeGroupRecord>();
      final stored = box.get(previous.id);
      if (stored == null) return;
      if (stored.pendingChangeId != rejectedId) return;
      final accountId = _groups.currentAccount;
      final hasAccess = stored.belongsTo(accountId);
      if (!hasAccess) {
        return;
      }
      previous.queuedOperations = stored.queuedOperations;
      previous.sharedOperations = stored.sharedOperations;
      box.put(previous, mode: PutMode.update);
    });
  }

  Future<HomeGroupRecord> queueEdit(HomeGroup original, HomeGroup updated) {
    return _updateShared(original, (record) {
      if (!record.sharedAdmin) throw const PublicationPermissionFailure();
      record.name = updated.name;
      record.emoji = updated.emoji;
      record.participants = updated.participants;
      record.participantKeys = updated.participantKeys;
      record.nextParticipantKey = updated.nextParticipantKey;
      record.adminParticipantKey = updated.adminParticipantKey;
      record.pendingChangeId = const Uuid().v4();
      record.remoteState = GroupRemoteState.pending.name;
    });
  }
}
