import 'dart:async';

import 'package:core/core.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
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
  });

  final HomeGroupsSource _source;
  final HomeGroupMapper _mapper;
  final HomeGroupsRemoteSource? _remote;
  final GroupSharingRepositoryImpl? _sharing;
  final AuthSessionSource? _session;

  List<HomeGroup> _visibleGroups(List<HomeGroupRecord> groups) {
    final account = _sharing?.currentUserId;

    final visible = groups.where((group) {
      if (group.sharedAccountId.isEmpty) return true;
      return group.sharedAccountId == account;
    });

    final mappedGroups = visible.map(_mapper.toDomain);
    return List<HomeGroup>.unmodifiable(mappedGroups);
  }

  @override
  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> watchGroups() {
    final sharing = _sharing;
    final session = _session;
    if (sharing == null || session == null) return _watchLocalGroups();

    return Stream.multi((controller) {
      List<HomeGroupRecord>? latest;
      final localSubscription = _source.watchGroups().listen(
        (groups) {
          latest = groups;
          controller.add(Right(_visibleGroups(groups)));
        },
        onError: (Object _) => controller.add(const Left(GroupsStorageFailure())),
        onDone: controller.close,
      );
      final sessionSubscription = session.watchChanges().listen((_) {
        final groups = latest;
        if (groups != null) controller.add(Right(_visibleGroups(groups)));
        unawaited(sharing.refreshGroups());
      });
      unawaited(sharing.refreshGroups());
      controller.onCancel = () async {
        await localSubscription.cancel();
        await sessionSubscription.cancel();
      };
    });
  }

  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> _watchLocalGroups() async* {
    try {
      await for (final groups in _source.watchGroups()) {
        yield Right(_visibleGroups(groups));
      }
    } on Object {
      yield const Left(GroupsStorageFailure());
    }
  }

  @override
  Future<Either<GroupsStorageFailure, HomeGroup>> create(NewGroup group) async {
    final HomeGroupRecord record;
    try {
      record = _mapper.toRecord(group);
      final owner = _remote?.currentUserId;
      if (owner != null) {
        record.ownerId = owner;
        record.remoteState = GroupRemoteState.pending.name;
      }
      await _source.insert(record);
    } on Object {
      return const Left(GroupsStorageFailure());
    }
    final remoteSource = _remote;
    if (record.ownerId.isNotEmpty && remoteSource != null) {
      try {
        final result = await remoteSource.create(record);
        record.remoteState = result.isRight() ? GroupRemoteState.uploaded.name : GroupRemoteState.notConfirmed.name;
        await _source.updateRemoteState(record);
      } on Object {
        // A remote/metadata failure must never turn an existing local save into a
        // failed creation: resubmitting the form would create another local group.
        record.remoteState = GroupRemoteState.notConfirmed.name;
      }
    }
    return Right(_mapper.toDomain(record));
  }

  @override
  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, PreparedGroupEdit edit) async {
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
  Future<Either<GroupsStorageFailure, HomeGroup?>> getGroupById(int id) async {
    try {
      final record = await _source.getGroupById(id);
      if (record == null) return const Right(null);
      if (record.sharedAccountId.isNotEmpty) {
        final sharing = _sharing;
        if (sharing == null || sharing.currentUserId != record.sharedAccountId) return const Right(null);
        final refreshed = await sharing.refreshGroup(record);
        if (refreshed == null) return const Left(GroupsStorageFailure());
        return Right(refreshed);
      }
      return Right(_mapper.toDomain(record));
    } on Object {
      return const Left(GroupsStorageFailure());
    }
  }
}
