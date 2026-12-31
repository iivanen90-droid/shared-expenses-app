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
  const SharedGroupsLocalSource({required this._groups});

  final BoxHomeGroupsSource _groups;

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

  Future<HomeGroupRecord> cache(HomeGroupRecord remoteGroup, {required bool Function() isCurrentAccount}) async {
    final database = await _groups.openDatabase();
    return database.write(() {
      if (!isCurrentAccount()) throw const PublicationPermissionFailure();
      final box = database.box<HomeGroupRecord>();
      final condition = HomeGroupRecord_.stableId.equals(remoteGroup.stableId);
      final queryBuilder = box.query(condition);
      final query = queryBuilder.build();
      try {
        final existing = query.findUnique();
        if (existing != null) {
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
            throw StateError('Local changes pending');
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
  }
}
