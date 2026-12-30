import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:uuid/uuid.dart';

abstract interface class HomeGroupsSource {
  Stream<List<HomeGroupRecord>> watchGroups();
  Future<void> claimGuestGroups(String account);
  Future<HomeGroupRecord> insert(HomeGroupRecord group);
  Future<HomeGroupRecord?> getGroupById(int id);
  Future<void> updateRemoteState(HomeGroupRecord group);
  Future<Either<GroupEditFailure, HomeGroupRecord>> saveEdit(
    HomeGroupRecord expected,
    HomeGroupRecord updated,
    Map<int, int> updatedIndices,
  );
}

final class BoxHomeGroupsSource implements HomeGroupsSource {
  BoxHomeGroupsSource({FutureOr<Store> Function()? storeOpener, this._currentAccount})
    : _openDatabase = (() => ObjectBoxDatabase.open(storeOpener ?? openStore));

  final Future<ObjectBoxDatabase> Function() _openDatabase;
  final String? Function()? _currentAccount;
  Future<ObjectBoxDatabase>? _opening;

  String? get currentAccount => _currentAccount?.call();

  Future<ObjectBoxDatabase> _open() async {
    ObjectBoxDatabase? opened;
    try {
      final database = await _openDatabase();
      opened = database;
      // Existing personal groups can contain edits and operations not covered by the old create RPC.
      final box = database.box<HomeGroupRecord>();
      final stableId = HomeGroupRecord_.stableId;
      final emptyStableId = stableId.equals('');
      final nullStableId = stableId.isNull();
      final missingId = emptyStableId.or(nullStableId);
      final missingChangeId = HomeGroupRecord_.pendingChangeId.isNull();
      final needsMigration = missingId.or(missingChangeId);
      final queryBuilder = box.query(needsMigration);
      final legacyGroups = queryBuilder.build();
      try {
        database.write(() {
          final records = legacyGroups.find();
          for (final group in records) {
            if (group.stableId.isEmpty) group.stableId = const Uuid().v4();
            group.pendingChangeId = '';
            final isOwnedPersonalGroup = group.sharedAccountId.isEmpty && group.ownerId.isNotEmpty;
            if (isOwnedPersonalGroup) group.markPending();
            if (group.remoteState.isEmpty) group.remoteState = GroupRemoteState.localOnly.name;
            box.put(group, mode: PutMode.update);
          }
        });
      } finally {
        legacyGroups.close();
      }
      return database;
    } on Object {
      opened?.close();
      _opening = null;
      rethrow;
    }
  }

  Future<ObjectBoxDatabase> openDatabase() => _opening ??= _open();

  @override
  Stream<List<HomeGroupRecord>> watchGroups() async* {
    final database = await openDatabase();
    final box = database.box<HomeGroupRecord>();
    Query<HomeGroupRecord>? activeQuery;
    try {
      final queryBuilder = box.query();
      queryBuilder.order(HomeGroupRecord_.id, flags: Order.descending);
      final changes = queryBuilder.watch(triggerImmediately: true);
      yield* changes.map((query) {
        activeQuery = query;
        return query.find();
      });
    } finally {
      activeQuery?.close();
    }
  }

  @override
  Future<void> claimGuestGroups(String account) async {
    if (account.isEmpty) return;
    final database = await openDatabase();
    database.write(() {
      if (account != currentAccount) return;
      final box = database.box<HomeGroupRecord>();
      final owner = HomeGroupRecord_.ownerId;
      final emptyOwner = owner.equals('');
      final nullOwner = owner.isNull();
      final condition = emptyOwner.or(nullOwner);
      final queryBuilder = box.query(condition);
      final guests = queryBuilder.build();
      try {
        final records = guests.find();
        for (final group in records) {
          if (group.isShared) continue;
          if (group.sharedAccountId.isNotEmpty) continue;
          group.ownerId = account;
          group.markPending();
          box.put(group, mode: PutMode.update);
        }
      } finally {
        guests.close();
      }
    });
  }

  // Each entry represents the latest group, its participants and all local operations.
  // A publication in progress is frozen and handled by the invitation flow instead.
  Future<List<HomeGroupRecord>> pendingGroups(String account) async {
    if (account.isEmpty) return const [];
    final database = await openDatabase();
    if (account != currentAccount) return const [];
    final owned = HomeGroupRecord_.ownerId.equals(account);
    final personal = HomeGroupRecord_.sharedAccountId.equals('');
    final pending = HomeGroupRecord_.pendingChangeId.notEquals('');
    final box = database.box<HomeGroupRecord>();
    final condition = owned.and(personal).and(pending);
    final queryBuilder = box.query(condition);
    final query = queryBuilder.build();
    try {
      return query.find();
    } finally {
      query.close();
    }
  }

  @override
  Future<HomeGroupRecord> insert(HomeGroupRecord group) async {
    final database = await openDatabase();
    final box = database.box<HomeGroupRecord>();
    final accountId = currentAccount;
    final hasAccess = group.belongsTo(accountId);
    if (!hasAccess) {
      throw StateError('Group unavailable');
    }
    group.pendingChangeId = '';
    group.markPending();
    group.id = box.put(group, mode: PutMode.insert);
    return group;
  }

  @override
  Future<HomeGroupRecord?> getGroupById(int id) async {
    final database = await openDatabase();
    final box = database.box<HomeGroupRecord>();
    return box.get(id);
  }

  @override
  Future<void> updateRemoteState(HomeGroupRecord group) async {
    final database = await openDatabase();
    database.write(() {
      final box = database.box<HomeGroupRecord>();
      final stored = box.get(group.id);
      if (stored == null) return;

      final accountId = currentAccount;
      final hasAccess = stored.belongsTo(accountId);
      if (!hasAccess) {
        return;
      }
      if (stored.ownerId != group.ownerId) return;
      if (stored.sharedAccountId.isNotEmpty) return;
      // An older response must never acknowledge a newer edit or expense.
      if (stored.pendingChangeId != group.pendingChangeId) return;
      if (group.remoteState == GroupRemoteState.uploaded.name) stored.pendingChangeId = '';
      stored.remoteState = group.remoteState;
      box.put(stored, mode: PutMode.update);
    });
  }

  @override
  Future<Either<GroupEditFailure, HomeGroupRecord>> saveEdit(
    HomeGroupRecord expected,
    HomeGroupRecord updated,
    Map<int, int> updatedIndices,
  ) async {
    final database = await openDatabase();

    return database.write(() {
      final groups = database.box<HomeGroupRecord>();
      final stored = groups.get(expected.id);

      if (stored == null || stored.sharedAccountId.isNotEmpty) {
        return const Left(GroupEditFailure.unavailable);
      }

      final accountId = currentAccount;
      final hasAccess = stored.belongsTo(accountId);
      if (!hasAccess) {
        return const Left(GroupEditFailure.unavailable);
      }

      if (!_matchesOriginal(stored, expected)) {
        return const Left(GroupEditFailure.conflict);
      }

      final remapped = _remapOperations(database, stored, updatedIndices);
      if (!remapped) {
        return const Left(GroupEditFailure.participantHasHistory);
      }

      // Keep ownership and remote state from the current record.
      stored.name = updated.name;
      stored.emoji = updated.emoji;
      stored.participants = updated.participants;
      stored.participantKeys = updated.participantKeys;
      stored.nextParticipantKey = updated.nextParticipantKey;
      stored.adminParticipantKey = updated.adminParticipantKey;

      stored.markPending();
      groups.put(stored, mode: PutMode.update);

      return Right(stored);
    });
  }

  bool _matchesOriginal(HomeGroupRecord group, HomeGroupRecord original) {
    if (group.ownerId != original.ownerId) return false;
    if (group.stableId != original.stableId) return false;
    if (group.name != original.name) return false;
    if (group.emoji != original.emoji) return false;
    if (group.currencyCode != original.currencyCode) return false;
    if (group.adminParticipantKey != original.adminParticipantKey) return false;
    if (group.nextParticipantKey != original.nextParticipantKey) return false;
    if (!listEquals(group.participants, original.participants)) return false;
    return listEquals(group.participantKeys, original.participantKeys);
  }

  bool _remapOperations(ObjectBoxDatabase database, HomeGroupRecord group, Map<int, int> updatedIndices) {
    final positionsChanged = updatedIndices.entries.any((entry) {
      final oldIndex = entry.key;
      final newIndex = entry.value;

      return oldIndex != newIndex;
    });

    final allParticipantsRetained = updatedIndices.length == group.participants.length;

    if (!positionsChanged && allParticipantsRetained) {
      return true;
    }

    final box = database.box<GroupExpenseRecord>();
    final condition = GroupExpenseRecord_.groupStableId.equals(group.stableId);
    final queryBuilder = box.query(condition);
    final query = queryBuilder.build();
    final List<GroupExpenseRecord> operations;
    try {
      operations = query.find();
    } finally {
      query.close();
    }

    final changed = <GroupExpenseRecord>[];
    for (final operation in operations) {
      final payerIndex = updatedIndices[operation.payerIndex];
      if (payerIndex == null) return false;

      final previousRecipientIndex = operation.transferRecipientIndex;
      int? recipientIndex;

      if (previousRecipientIndex != null) {
        recipientIndex = updatedIndices[previousRecipientIndex];
        if (recipientIndex == null) return false;
      }

      final split = <int>[];
      for (final index in operation.splitParticipantIndices) {
        final newIndex = updatedIndices[index];
        if (newIndex == null) return false;
        split.add(newIndex);
      }

      final payerUnchanged = payerIndex == operation.payerIndex;
      final recipientUnchanged = recipientIndex == operation.transferRecipientIndex;
      final splitUnchanged = listEquals(split, operation.splitParticipantIndices);

      if (payerUnchanged && recipientUnchanged && splitUnchanged) continue;

      operation.payerIndex = payerIndex;
      operation.transferRecipientIndex = recipientIndex;
      operation.splitParticipantIndices = split;
      changed.add(operation);
    }

    box.putMany(changed, mode: PutMode.update);
    return true;
  }

  Future<void> close() async {
    final pending = _opening;
    if (pending == null) return;
    final database = await pending.then<ObjectBoxDatabase?>((value) => value, onError: (Object _) => null);
    database?.close();
  }
}
