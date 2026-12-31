import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';

typedef _PreparedParticipants = ({
  List<String> names,
  List<int> keys,
  int nextKey,
  int? adminKey,
  Map<int, int> updatedIndices,
});

abstract interface class HomeGroupsInteractor {
  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> watchGroups();
  Future<Either<GroupsStorageFailure, HomeGroup>> create(NewGroup group);
  Future<Either<GroupsStorageFailure, HomeGroup?>> getGroupById(int id, {bool localOnly = false});
  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, GroupEdit edit);
}

final class HomeGroupsInteractorImpl implements HomeGroupsInteractor {
  const HomeGroupsInteractorImpl({required this._repository});

  final HomeGroupsRepository _repository;

  @override
  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> watchGroups() => _repository.watchGroups();

  @override
  Future<Either<GroupsStorageFailure, HomeGroup>> create(NewGroup group) => _repository.create(group);

  @override
  Future<Either<GroupsStorageFailure, HomeGroup?>> getGroupById(int id, {bool localOnly = false}) =>
      _repository.getGroupById(id, localOnly: localOnly);

  @override
  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, GroupEdit edit) async {
    final prepared = _prepareEdit(original, edit);

    return prepared.match((failure) async => Left(failure), (plan) => _repository.saveEdit(original, plan));
  }

  Either<GroupEditFailure, PreparedGroupEdit> _prepareEdit(HomeGroup original, GroupEdit edit) {
    final name = edit.name.trim();
    final emoji = edit.emoji.trim();

    if (name.isEmpty) {
      return const Left(GroupEditFailure.invalid);
    }

    if (emoji.isEmpty) {
      return const Left(GroupEditFailure.invalid);
    }

    final result = _prepareParticipants(original, edit);

    return result.map((participants) {
      final updated = HomeGroup(
        id: original.id,
        name: name,
        emoji: emoji,
        currencyCode: original.currencyCode,
        participants: List.unmodifiable(participants.names),
        stableId: original.stableId,
        remoteState: original.remoteState,
        participantKeys: List.unmodifiable(participants.keys),
        nextParticipantKey: participants.nextKey,
        adminParticipantKey: participants.adminKey,
        isShared: original.isShared,
        sharingPending: original.sharingPending,
        sharedRevision: original.sharedRevision,
        sharedAdmin: original.sharedAdmin,
        sharedParticipantKey: original.sharedParticipantKey,
        ownerId: original.ownerId,
        sharedAccountId: original.sharedAccountId,
      );

      return PreparedGroupEdit(updatedGroup: updated, updatedIndices: Map.unmodifiable(participants.updatedIndices));
    });
  }

  Either<GroupEditFailure, _PreparedParticipants> _prepareParticipants(HomeGroup original, GroupEdit edit) {
    final currentIndices = <int, int>{};
    for (var index = 0; index < original.participants.length; index++) {
      currentIndices[original.participantKeyAt(index)] = index;
    }

    final participantCount = original.participants.length;
    final usesLegacyPositions = original.participantKeys.isEmpty;

    var nextKey = original.nextParticipantKey;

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

    final existingAdmin = original.adminParticipantKey;
    if (existingAdmin != null) {
      if (existingAdmin != adminKey) return const Left(GroupEditFailure.ownParticipant);

      final previousAdminIndex = currentIndices[existingAdmin];
      if (previousAdminIndex == null) return const Left(GroupEditFailure.invalid);
      if (adminIndex == null) return const Left(GroupEditFailure.invalid);

      final previousAdminName = original.participants[previousAdminIndex];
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
}
