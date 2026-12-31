import 'dart:async';

import 'package:core/core.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/repository/live_group_sync.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/data/source/home_groups_remote_source.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';

final class HomeGroupsRepositoryImpl implements HomeGroupsRepository {
  const HomeGroupsRepositoryImpl({
    required this._source,
    required this._mapper,
    this._remote,
    this._sharing,
    this._session,
    this._sync,
  });

  final HomeGroupsSource _source;
  final HomeGroupMapper _mapper;
  final HomeGroupsRemoteSource? _remote;
  final GroupSharingRepositoryImpl? _sharing;
  final AuthSessionSource? _session;
  final LiveGroupSync? _sync;

  String? get _account => _sharing?.currentUserId ?? _remote?.currentUserId;

  List<HomeGroup> _visibleGroups(List<HomeGroupRecord> groups) {
    final account = _account;
    final visible = groups.where((group) => group.belongsTo(account));
    final mapped = visible.map(_mapper.toDomain);
    return List.unmodifiable(mapped);
  }

  @override
  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> watchGroups() {
    final session = _session;
    if (session == null) return _watchLocalGroups();

    return Stream.multi((controller) {
      StreamSubscription<Either<GroupsStorageFailure, List<HomeGroup>>> subscribe(String? watchedAccount) {
        final localGroups = _watchLocalGroups();
        return localGroups.listen(
          controller.add,
          onDone: () {
            if (watchedAccount == _account) controller.close();
          },
        );
      }

      var account = _account;
      var local = subscribe(account);
      final sessionChanges = session.watchChanges();
      final changes = sessionChanges.listen((_) {
        if (controller.isClosed) return;
        final nextAccount = _account;
        if (account == nextAccount) return;
        account = nextAccount;
        // Drop the previous account's list before awaiting any storage or network work.
        controller.add(const Right([]));
        final cancellation = local.cancel();
        unawaited(cancellation);
        local = subscribe(account);
      });
      controller.onCancel = () async {
        await changes.cancel();
        await local.cancel();
      };
    });
  }

  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> _watchLocalGroups() async* {
    final account = _account;
    void Function()? detach;
    try {
      if (account != null) {
        await _source.claimGuestGroups(account);
        if (_account != account) return;
        if (_sync != null) {
          detach = _sync.attach(account);
        } else {
          final refresh = _sharing?.refreshGroups();
          unawaited(refresh);
        }
      }

      final groups = _source.watchGroups();
      var initial = true;
      final visible = groups.map((records) {
        if (account != _account) return const <HomeGroup>[];
        if (account != null && _sync != null) {
          _sync.requestForChanges(account, records, initial: initial);
          initial = false;
        }
        return _visibleGroups(records);
      });
      yield* visible.transform(
        StreamTransformer.fromHandlers(
          handleData: (groups, sink) {
            final result = Right<GroupsStorageFailure, List<HomeGroup>>(groups);
            sink.add(result);
          },
          handleError: (error, stack, sink) {
            const result = Left<GroupsStorageFailure, List<HomeGroup>>(GroupsStorageFailure());
            sink.add(result);
          },
        ),
      );
    } on Object {
      yield const Left(GroupsStorageFailure());
    } finally {
      detach?.call();
    }
  }

  @override
  Future<Either<GroupsStorageFailure, HomeGroup>> create(NewGroup group) async {
    final HomeGroupRecord record;
    try {
      record = _mapper.toRecord(group);
      final owner = _account;
      if (owner != null) {
        record.ownerId = owner;
        record.remoteState = GroupRemoteState.pending.name;
      }
      await _source.insert(record);
    } on Object {
      return const Left(GroupsStorageFailure());
    }
    // The sync worker sends the full snapshot. The legacy create RPC cannot acknowledge operations.
    if (_sync != null) {
      final domainGroup = _mapper.toDomain(record);
      return Right(domainGroup);
    }
    final remoteSource = _remote;
    if (record.ownerId.isNotEmpty && remoteSource != null) {
      try {
        final result = await remoteSource.create(record);
        final isUploaded = result.isRight();
        final remoteState = isUploaded ? GroupRemoteState.uploaded : GroupRemoteState.notConfirmed;
        record.remoteState = remoteState.name;
        await _source.updateRemoteState(record);
      } on Object {
        // A remote/metadata failure must never turn an existing local save into a
        // failed creation: resubmitting the form would create another local group.
        record.remoteState = GroupRemoteState.notConfirmed.name;
      }
    }
    final domainGroup = _mapper.toDomain(record);
    return Right(domainGroup);
  }

  @override
  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, PreparedGroupEdit edit) async {
    final accountId = _account;
    final hasAccess = original.belongsTo(accountId);
    if (!hasAccess) {
      return const Left(GroupEditFailure.unavailable);
    }
    if (original.sharingPending) return const Left(GroupEditFailure.unavailable);
    if (original.isShared) {
      final sharing = _sharing;
      if (sharing == null) return const Left(GroupEditFailure.unavailable);
      return sharing.saveEdit(original, edit);
    }
    try {
      final expected = _mapper.toEditRecord(original);
      final updated = _mapper.toEditRecord(edit.updatedGroup);

      final result = await _source.saveEdit(expected, updated, edit.updatedIndices);
      return result.map(_mapper.toDomain);
    } on Exception {
      return const Left(GroupEditFailure.unavailable);
    }
  }

  @override
  Future<Either<GroupsStorageFailure, HomeGroup?>> getGroupById(int id, {bool localOnly = false}) async {
    try {
      final record = await _source.getGroupById(id);
      if (record == null) return const Right(null);
      final accountId = _account;
      final hasAccess = record.belongsTo(accountId);
      if (!hasAccess) {
        return const Right(null);
      }
      if (!localOnly && record.sharedAccountId.isNotEmpty) {
        final sharing = _sharing;
        if (sharing == null) return const Right(null);
        final refreshed = await sharing.refreshGroup(record);
        if (refreshed == null) return const Left(GroupsStorageFailure());
        return Right(refreshed);
      }
      final domainGroup = _mapper.toDomain(record);
      return Right(domainGroup);
    } on Object {
      return const Left(GroupsStorageFailure());
    }
  }
}
