import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_sync_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/repository/sync_pass.dart';
import 'package:home_feature/src/data/source/group_sync_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/sync_conflict.dart';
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

  Future<bool> synchronize(String account, {SyncPass? pass}) async {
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
      final pulled = await _pull(account, categoryIds, pass);
      if (_database.currentUserId != account) return false;
      final pushed = await _push(account, categories, pass);
      if (_database.currentUserId != account) return false;
      if (!pulled) pass?.incomplete = true;
      return pulled && pushed;
    } on Object {
      // A failed pass never invalidates a committed local save.
      pass?.incomplete = true;
      return false;
    }
  }

  Future<bool> _push(String account, Map<int, ExpenseCategory> categories, SyncPass? pass) async {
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
        final failures = result.swap();
        final failure = failures.toNullable();
        final hasConflict = failure?.kind == DatabaseFailureKind.conflict;
        final pendingChangeId = group.pendingChangeId;
        if (hasConflict) {
          if (pendingChangeId == null || pendingChangeId.isEmpty) {
            throw StateError('Missing change identity');
          }
          final conflict = SyncConflict(
            account: account,
            id: group.stableId,
            name: group.name,
            changeId: pendingChangeId,
            shared: false,
          );
          pass?.conflicts.add(conflict);
          complete = false;
          continue;
        }
        if (failure?.kind == DatabaseFailureKind.connection) pass?.retryable = true;
        final revision = result.toNullable();
        final expectedRevision = group.syncRevision + 1;
        if (revision is! int || revision != expectedRevision) {
          pass?.incomplete = true;
          complete = false;
          continue;
        }
        await _local.acknowledge(group, revision);
      } on Object {
        // Keep this entry pending without blocking unrelated groups.
        pass?.incomplete = true;
        complete = false;
      }
      if (_database.currentUserId != account) return false;
    }
    return complete;
  }

  Future<bool> _pull(String account, Map<String, int> categoryIds, SyncPass? pass) async {
    if (_database.currentUserId != account) return false;
    final result = await _database.call(function: 'list_personal_groups', parameters: {'p_account': account});
    if (_database.currentUserId != account) return false;
    final failures = result.swap();
    final failure = failures.toNullable();
    if (failure?.kind == DatabaseFailureKind.connection) pass?.retryable = true;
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
        final replaceChange = pass?.replacementFor(account, id, shared: false);
        await _local.apply(
          account: account,
          id: id,
          revision: revision,
          changeId: changeId,
          snapshot: snapshot,
          replaceChange: replaceChange,
        );
      } on Object {
        complete = false;
      }
      if (_database.currentUserId != account) return false;
    }
    return complete;
  }
}
