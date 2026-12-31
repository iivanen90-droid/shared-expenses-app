import 'dart:async';

import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_sync_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/group_sync_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

final class GroupSync {
  GroupSync({
    required this._local,
    required this._database,
    required this._categories,
    required this._mapper,
    required this._sharedMapper,
  });

  final GroupSyncSource _local;
  final RemoteDatabase _database;
  final ExpenseCategoriesRepository _categories;
  final GroupSyncMapper _mapper;
  final SharedGroupMapper _sharedMapper;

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
      if (record.ownerId != account) continue;
      if (record.sharedAccountId.isNotEmpty) continue;
      final change = record.pendingChangeId;
      if (change == null || change.isEmpty) continue;
      final previousChange = requested[record.id];
      if (previousChange == change) continue;
      requested[record.id] = change;
      changed = true;
    }
    if (changed) request(account);
  }

  void request(String account) {
    if (account != _database.currentUserId) return;
    _requested.add(account);
    final started = _running.add(account);
    if (started) {
      final draining = _drain(account);
      unawaited(draining);
    }
  }

  Future<void> _drain(String account) async {
    try {
      while (_requested.contains(account)) {
        _requested.remove(account);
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
        final key = _sharedMapper.categoryKeyFor(category, account);
        categoryIds[key] = category.id;
      }
      final pulled = await _pull(account, categoryIds);
      if (_database.currentUserId != account) return false;
      final pushed = await _push(account, categories);
      if (_database.currentUserId != account) return false;
      return pulled && pushed;
    } on Object {
      // A failed pass never invalidates a committed local save.
      return false;
    }
  }

  Future<bool> _push(String account, Map<int, ExpenseCategory> categories) async {
    final pending = await _local.pendingGroups(account);
    if (_database.currentUserId != account) return false;
    var complete = true;
    for (final entry in pending) {
      try {
        final snapshot = await _local.snapshot(entry);
        if (_database.currentUserId != account) return false;
        if (snapshot == null) continue;
        final group = snapshot.group;
        DatabaseRow? payload;
        if (!group.deleted) {
          payload = _mapper.encode(snapshot, categories);
        }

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
        if (_database.currentUserId != account) return false;
        final revision = result.toNullable();
        final expectedRevision = group.syncRevision + 1;
        if (revision is! int || revision != expectedRevision) {
          complete = false;
          continue;
        }
        await _local.acknowledge(group, revision);
      } on Object {
        // Keep this entry pending without blocking unrelated groups.
        complete = false;
      }
      if (_database.currentUserId != account) return false;
    }
    return complete;
  }

  Future<bool> _pull(String account, Map<String, int> categoryIds) async {
    if (_database.currentUserId != account) return false;
    final result = await _database.call(function: 'list_personal_groups', parameters: {'p_account': account});
    if (_database.currentUserId != account) return false;
    final rows = result.toNullable();
    if (rows is! List) throw StateError('Group list unavailable');

    var complete = true;
    for (final item in rows) {
      try {
        final row = item as DatabaseRow;
        final id = row['id'] as String;
        final revision = row['revision'] as int;
        final deleted = row['deleted'] as bool;
        GroupSnapshot? snapshot;
        if (!deleted) {
          snapshot = _mapper.decode(row, account, categoryIds);
        }
        final changeId = row['change_id'] as String?;
        await _local.apply(account: account, id: id, revision: revision, changeId: changeId, snapshot: snapshot);
      } on Object {
        complete = false;
      }
      if (_database.currentUserId != account) return false;
    }
    return complete;
  }
}
