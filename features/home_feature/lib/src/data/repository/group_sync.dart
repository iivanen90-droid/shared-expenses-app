import 'dart:async';

import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_sync_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/group_sync_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

final class GroupSync {
  GroupSync(this._local, this._database, this._categories);

  final GroupSyncSource _local;
  final RemoteDatabase _database;
  final ExpenseCategoriesRepository _categories;
  static const _mapper = GroupSyncMapper();

  final _running = <String>{};
  final _requested = <String>{};

  void requestForChanges(
    String account,
    List<HomeGroupRecord> records,
    Map<int, String> requested, {
    required bool initial,
  }) {
    var changed = initial;
    for (final record in records) {
      if (record.ownerId != account || record.sharedAccountId.isNotEmpty) continue;
      final change = record.pendingChangeId;
      if (change == null || change.isEmpty) continue;
      if (requested[record.id] == change) continue;
      requested[record.id] = change;
      changed = true;
    }
    if (changed) request(account);
  }

  void request(String account) {
    if (account != _database.currentUserId) return;
    _requested.add(account);
    if (_running.add(account)) unawaited(_drain(account));
  }

  Future<void> _drain(String account) async {
    try {
      while (_requested.remove(account)) {
        if (account != _database.currentUserId) return;
        await synchronize(account);
      }
    } finally {
      _running.remove(account);
    }
  }

  Future<bool> synchronize(String account) async {
    if (account != _database.currentUserId) return false;
    try {
      final result = await _categories.load();
      final catalog = result.getOrElse((_) => throw StateError('Categories unavailable'));
      final categories = <int, ExpenseCategory>{};
      final categoryIds = <String, int>{};
      for (final category in catalog) {
        categories[category.id] = category;
        final key = const SharedGroupMapper().categoryKeyFor(category, account);
        categoryIds[key] = category.id;
      }
      final pulled = await _pull(account, categoryIds);
      final pushed = await _push(account, categories);
      return pulled && pushed;
    } on Object {
      // A failed pass never invalidates a committed local save.
      return false;
    }
  }

  Future<bool> _push(String account, Map<int, ExpenseCategory> categories) async {
    final pending = await _local.groups.pendingGroups(account);
    var complete = true;
    for (final entry in pending) {
      if (_database.currentUserId != account) return false;
      try {
        final snapshot = await _local.snapshot(entry);
        if (snapshot == null) continue;
        if (_database.currentUserId != account) return false;
        final group = snapshot.group;
        final payload = group.deleted ? null : _mapper.encode(snapshot, categories);
        final result = await _database.call(
          function: 'sync_personal_group',
          parameters: {
            'p_account': account,
            'p_id': group.stableId,
            'p_revision': group.syncRevision,
            'p_change': group.pendingChangeId,
            'p_snapshot': payload,
          },
        );
        final revision = result.toNullable();
        if (revision is! int || revision != group.syncRevision + 1) {
          complete = false;
          continue;
        }
        if (_database.currentUserId != account) return false;
        await _local.acknowledge(group, revision);
      } on Object {
        // Keep this entry pending without blocking unrelated groups.
        complete = false;
      }
    }
    return complete;
  }

  Future<bool> _pull(String account, Map<String, int> categoryIds) async {
    if (_database.currentUserId != account) return false;
    final result = await _database.call(function: 'list_personal_groups', parameters: {'p_account': account});
    final rows = result.toNullable();
    if (rows is! List) throw StateError('Group list unavailable');

    var complete = true;
    for (final item in rows) {
      if (_database.currentUserId != account) return false;
      try {
        final row = item as DatabaseRow;
        final id = row['id'] as String;
        final revision = row['revision'] as int;
        final deleted = row['deleted'] as bool;
        final snapshot = deleted ? null : _mapper.decode(row, account, categoryIds);
        final changeId = row['change_id'] as String?;
        await _local.apply(account: account, id: id, revision: revision, changeId: changeId, snapshot: snapshot);
      } on Object {
        complete = false;
      }
    }
    return complete;
  }
}
