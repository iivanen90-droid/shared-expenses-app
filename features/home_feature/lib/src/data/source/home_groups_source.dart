import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:uuid/uuid.dart';

typedef _PreparedParticipants = ({
  List<String> names,
  List<int> keys,
  int nextKey,
  int? adminKey,
  Map<int, int> updatedIndices,
});

abstract interface class HomeGroupsSource {
  Stream<List<HomeGroupRecord>> watchGroups();
  Future<HomeGroupRecord> insert(HomeGroupRecord group);
  Future<HomeGroupRecord?> getGroupById(int id);
  Future<void> updateRemoteState(HomeGroupRecord group);
  Future<Either<GroupEditFailure, HomeGroupRecord>> saveEdit(HomeGroup original, GroupEdit edit);
}

final class BoxHomeGroupsSource implements HomeGroupsSource {
  BoxHomeGroupsSource({FutureOr<Store> Function()? storeOpener})
    : _openDatabase = (() => ObjectBoxDatabase.open(storeOpener ?? openStore));

  final Future<ObjectBoxDatabase> Function() _openDatabase;
  Future<ObjectBoxDatabase>? _opening;

  Future<ObjectBoxDatabase> _open() async {
    ObjectBoxDatabase? opened;
    try {
      final database = await _openDatabase();
      opened = database;
      // Add stable identities to existing records without uploading or claiming them.
      final box = database.box<HomeGroupRecord>();
      final missingIdentity = box
          .query(HomeGroupRecord_.stableId.equals('').or(HomeGroupRecord_.stableId.isNull()))
          .build();
      try {
        database.write(() {
          for (final group in missingIdentity.find()) {
            group.stableId = const Uuid().v4();
            if (group.remoteState.isEmpty) group.remoteState = 'localOnly';
            box.put(group, mode: PutMode.update);
          }
        });
      } finally {
        missingIdentity.close();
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
    final box = (await openDatabase()).box<HomeGroupRecord>();
    Query<HomeGroupRecord>? activeQuery;
    try {
      await for (final query
          in box.query().order(HomeGroupRecord_.id, flags: Order.descending).watch(triggerImmediately: true)) {
        activeQuery = query;
        yield query.find();
      }
    } finally {
      activeQuery?.close();
    }
  }

  @override
  Future<HomeGroupRecord> insert(HomeGroupRecord group) async {
    final box = (await openDatabase()).box<HomeGroupRecord>();
    group.id = box.put(group, mode: PutMode.insert);
    return group;
  }

  @override
  Future<HomeGroupRecord?> getGroupById(int id) async => (await openDatabase()).box<HomeGroupRecord>().get(id);

  @override
  Future<void> updateRemoteState(HomeGroupRecord group) async {
    final database = await openDatabase();
    database.write(() {
      final box = database.box<HomeGroupRecord>();
      final stored = box.get(group.id);
      if (stored == null) return;

      stored.remoteState = group.remoteState;
      box.put(stored, mode: PutMode.update);
    });
  }

  @override
  Future<Either<GroupEditFailure, HomeGroupRecord>> saveEdit(HomeGroup original, GroupEdit edit) async {
    final database = await openDatabase();

    return database.write(() {
      final groups = database.box<HomeGroupRecord>();
      final group = groups.get(original.id);

      if (group == null) {
        return const Left(GroupEditFailure.unavailable);
      }

      final matchesOriginal = _matchesOriginal(group, original);
      if (!matchesOriginal) {
        return const Left(GroupEditFailure.conflict);
      }

      final name = edit.name.trim();
      final emoji = edit.emoji.trim();

      if (name.isEmpty) {
        return const Left(GroupEditFailure.invalid);
      }

      if (emoji.isEmpty) {
        return const Left(GroupEditFailure.invalid);
      }

      final prepared = _prepareParticipants(group, original, edit);

      return prepared.match((failure) => Left(failure), (participants) {
        final operationsRemapped = _remapOperations(database, group, participants.updatedIndices);

        if (!operationsRemapped) {
          return const Left(GroupEditFailure.participantHasHistory);
        }

        group.name = name;
        group.emoji = emoji;
        group.participants = participants.names;
        group.participantKeys = participants.keys;
        group.nextParticipantKey = participants.nextKey;
        group.adminParticipantKey = participants.adminKey;

        groups.put(group, mode: PutMode.update);

        return Right(group);
      });
    });
  }

  Either<GroupEditFailure, _PreparedParticipants> _prepareParticipants(
    HomeGroupRecord group,
    HomeGroup original,
    GroupEdit edit,
  ) {
    final currentIndices = <int, int>{};
    for (var index = 0; index < group.participants.length; index++) {
      currentIndices[original.participantKeyAt(index)] = index;
    }

    final participantCount = group.participants.length;
    final usesLegacyPositions = group.participantKeys.isEmpty;

    var nextKey = group.nextParticipantKey;

    if (usesLegacyPositions && nextKey < participantCount) {
      nextKey = participantCount;
    }

    final updatedNames = <String>[];
    final updatedKeys = <int>[];
    final updatedIndices = <int, int>{};
    for (final participant in edit.participants) {
      final participantName = participant.name.trim();
      if (participantName.isEmpty) return const Left(GroupEditFailure.invalid);

      final key = participant.key;
      if (key == null) {
        updatedKeys.add(nextKey);
        nextKey++;
      } else {
        final oldIndex = currentIndices[key];
        if (oldIndex == null) return const Left(GroupEditFailure.invalid);
        if (updatedIndices.containsKey(oldIndex)) return const Left(GroupEditFailure.invalid);
        updatedIndices[oldIndex] = updatedNames.length;
        updatedKeys.add(key);
      }
      updatedNames.add(participantName);
    }

    final adminIndex = edit.adminIndex;
    int? adminKey;
    if (adminIndex != null) {
      if (adminIndex < 0) return const Left(GroupEditFailure.invalid);
      if (adminIndex >= updatedKeys.length) return const Left(GroupEditFailure.invalid);
      adminKey = updatedKeys[adminIndex];
    } else if (updatedKeys.isNotEmpty) {
      return const Left(GroupEditFailure.invalid);
    }

    final existingAdmin = group.adminParticipantKey;
    if (existingAdmin != null) {
      if (existingAdmin != adminKey) return const Left(GroupEditFailure.ownParticipant);

      final previousAdminIndex = currentIndices[existingAdmin];
      if (previousAdminIndex == null) return const Left(GroupEditFailure.invalid);
      if (adminIndex == null) return const Left(GroupEditFailure.invalid);

      final previousAdminName = group.participants[previousAdminIndex];
      final updatedAdminName = updatedNames[adminIndex];
      if (updatedAdminName != previousAdminName) {
        return const Left(GroupEditFailure.ownParticipant);
      }
    }

    return Right((
      names: updatedNames,
      keys: updatedKeys,
      nextKey: nextKey,
      adminKey: adminKey,
      updatedIndices: updatedIndices,
    ));
  }

  bool _matchesOriginal(HomeGroupRecord group, HomeGroup original) {
    if (group.stableId != original.stableId) return false;
    if (group.name != original.name) return false;
    if (group.emoji != original.emoji) return false;
    if (group.currencyCode != original.currencyCode) return false;
    if (group.adminParticipantKey != original.adminParticipantKey) return false;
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
