import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_sync_mapper.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

final class GroupSyncSource {
  const GroupSyncSource({required this._groups});

  final BoxHomeGroupsSource _groups;

  Future<List<HomeGroupRecord>> pendingGroups(String account) => _groups.pendingGroups(account);

  Query<GroupExpenseRecord> _operations(Box<GroupExpenseRecord> box, String id) {
    final condition = GroupExpenseRecord_.groupStableId.equals(id);
    final builder = box.query(condition);
    builder.order(GroupExpenseRecord_.id);
    return builder.build();
  }

  Future<GroupSnapshot?> snapshot(HomeGroupRecord pending) async {
    final database = await _groups.openDatabase();
    return database.write(() {
      if (_groups.currentAccount != pending.ownerId) return null;
      final box = database.box<HomeGroupRecord>();
      final stored = box.get(pending.id);
      if (stored == null) return null;
      if (stored.sharedAccountId.isNotEmpty) return null;
      if (stored.pendingChangeId != pending.pendingChangeId) return null;
      if (stored.ownerId != pending.ownerId) return null;
      if (stored.inFlightChangeId != stored.pendingChangeId) {
        stored.inFlightChangeId = stored.pendingChangeId;
        box.put(stored, mode: PutMode.update);
      }

      final expenses = database.box<GroupExpenseRecord>();
      final query = _operations(expenses, stored.stableId);
      try {
        final operations = query.find();
        return (group: stored, operations: operations);
      } finally {
        query.close();
      }
    });
  }

  Future<void> acknowledge(HomeGroupRecord sent, int revision) async {
    final database = await _groups.openDatabase();
    database.write(() {
      if (_groups.currentAccount != sent.ownerId) return;
      final box = database.box<HomeGroupRecord>();
      final stored = box.get(sent.id);
      if (stored == null) return;
      if (stored.sharedAccountId.isNotEmpty) return;
      if (stored.ownerId != sent.ownerId) return;
      if (stored.stableId != sent.stableId) return;
      if (stored.syncRevision != sent.syncRevision) return;

      // A later local edit builds on this commit but still needs its own acknowledgement.
      _advanceRevision(stored, revision, sent.pendingChangeId);
      box.put(stored, mode: PutMode.update);
    });
  }

  void _advanceRevision(HomeGroupRecord stored, int revision, String? changeId) {
    stored.syncRevision = revision;
    stored.inFlightChangeId = null;
    if (stored.pendingChangeId == changeId) {
      stored.pendingChangeId = '';
      stored.remoteState = GroupRemoteState.uploaded.name;
    }
  }

  Future<void> apply({
    required String account,
    required String id,
    required int revision,
    required String? changeId,
    required GroupSnapshot? snapshot,
    String? replaceChange,
  }) async {
    final database = await _groups.openDatabase();
    database.write(() {
      if (account != _groups.currentAccount) return;
      final box = database.box<HomeGroupRecord>();
      final condition = HomeGroupRecord_.stableId.equals(id);
      final builder = box.query(condition);
      final query = builder.build();
      final HomeGroupRecord? stored;
      try {
        stored = query.findUnique();
      } finally {
        query.close();
      }

      if (stored != null) {
        if (stored.ownerId != account) return;
        if (stored.sharedAccountId.isNotEmpty) return;
        final approved = replaceChange != null && stored.pendingChangeId == replaceChange;
        if (!approved && stored.pendingChangeId != '') {
          // Recover an acknowledgement lost before a newer local edit or restart.
          if (changeId == null) return;
          if (changeId != stored.inFlightChangeId) return;
          final expectedRevision = stored.syncRevision + 1;
          if (revision != expectedRevision) return;
          _advanceRevision(stored, revision, changeId);
          box.put(stored, mode: PutMode.update);
          return;
        }
        if (stored.syncRevision >= revision) return;
      } else if (snapshot == null) {
        return;
      }

      // Replace the complete operation set atomically, including remote removals.
      final expenses = database.box<GroupExpenseRecord>();
      final operations = _operations(expenses, id);
      try {
        operations.remove();
      } finally {
        operations.close();
      }
      if (snapshot == null) {
        box.remove(stored!.id);
        return;
      }
      snapshot.group.id = stored?.id ?? 0;
      box.put(snapshot.group);
      expenses.putMany(snapshot.operations, mode: PutMode.insert);
    });
  }

  Future<void> deletePersonalGroup(HomeGroup group) async {
    final database = await _groups.openDatabase();
    database.write(() {
      final box = database.box<HomeGroupRecord>();
      final stored = box.get(group.id);
      if (stored == null) throw StateError('Group changed');
      if (stored.stableId != group.stableId) throw StateError('Group changed');
      final accountId = _groups.currentAccount;
      final hasAccess = stored.belongsTo(accountId);
      if (!hasAccess) {
        throw StateError('Account changed');
      }
      if (stored.ownerId != group.ownerId) throw StateError('Expected personal group');
      if (stored.sharedAccountId.isNotEmpty) throw StateError('Expected personal group');
      final expenses = database.box<GroupExpenseRecord>();
      final query = _operations(expenses, stored.stableId);
      try {
        query.remove();
      } finally {
        query.close();
      }
      if (stored.ownerId.isEmpty) {
        box.remove(stored.id);
        return;
      }
      stored.deleted = true;
      stored.markPending();
      box.put(stored, mode: PutMode.update);
    });
  }
}
