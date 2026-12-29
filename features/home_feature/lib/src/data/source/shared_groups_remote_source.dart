import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';

final class SharedGroupsRemoteSource {
  const SharedGroupsRemoteSource({required this._database});

  final RemoteDatabase _database;

  String? get currentUserId => _database.currentUserId;

  Future<Either<GroupSharingFailure, DatabaseRow>> createInvitation({
    required String groupId,
    required DatabaseRow group,
    required List<DatabaseRow> operations,
    required int? targetKey,
  }) => _row('create_group_invitation', {
    'p_group_id': groupId,
    'p_group': group,
    'p_operations': operations,
    'p_target_key': targetKey,
  });

  Future<Either<GroupSharingFailure, DatabaseRow>> revoke(String groupId) =>
      _row('revoke_group_invitations', {'p_group_id': groupId});

  Future<Either<GroupSharingFailure, DatabaseRow>> preview(String token) =>
      _row('preview_group_invitation', {'p_token': token});

  Future<Either<GroupSharingFailure, DatabaseRow>> join(String token, String name) =>
      _row('join_shared_group', {'p_token': token, 'p_name': name});

  Future<Either<GroupSharingFailure, DatabaseRow>> group(String groupId) =>
      _row('get_shared_group', {'p_group_id': groupId});

  Future<Either<GroupSharingFailure, List<DatabaseRow>>> groups() => _rows('list_shared_groups', {});

  Future<Either<GroupSharingFailure, List<DatabaseRow>>> operations(String groupId) =>
      _rows('load_shared_operations', {'p_group_id': groupId});

  Future<Either<GroupSharingFailure, DatabaseRow>> addOperation(String groupId, DatabaseRow operation) =>
      _row('add_shared_operation', {'p_group_id': groupId, 'p_operation': operation});

  Future<Either<GroupSharingFailure, DatabaseRow>> edit(String groupId, int revision, DatabaseRow group) =>
      _row('edit_shared_group', {'p_group_id': groupId, 'p_revision': revision, 'p_group': group});

  Future<Either<GroupSharingFailure, DatabaseRow>> _row(String function, DatabaseRow parameters) async {
    final result = await _database.call(function: function, parameters: parameters);

    return result.match(
      (failure) {
        final sharingFailure = _failure(failure);
        return Left(sharingFailure);
      },
      (value) {
        if (value is! Map<String, dynamic>) {
          return const Left(GroupSharingFailure.invalidData);
        }

        final status = value['status'];
        if (status == null) return Right(value);
        if (status == 'ok') return Right(value);
        if (status == 'already_member') return Right(value);

        return Left(switch (status) {
          'invalid_link' => GroupSharingFailure.invalidLink,
          'expired' => GroupSharingFailure.expired,
          'revoked' => GroupSharingFailure.revoked,
          'occupied' => GroupSharingFailure.occupied,
          'conflict' => GroupSharingFailure.conflict,
          'history' => GroupSharingFailure.participantHasHistory,
          'permission' => GroupSharingFailure.permission,
          _ => GroupSharingFailure.invalidData,
        });
      },
    );
  }

  Future<Either<GroupSharingFailure, List<DatabaseRow>>> _rows(String function, DatabaseRow parameters) async {
    final result = await _database.call(function: function, parameters: parameters);

    return result.match(
      (failure) {
        final sharingFailure = _failure(failure);
        return Left(sharingFailure);
      },
      (value) {
        if (value is! List) return const Left(GroupSharingFailure.invalidData);
        final rows = <DatabaseRow>[];
        for (final row in value) {
          if (row is! Map<String, dynamic>) return const Left(GroupSharingFailure.invalidData);
          rows.add(row);
        }
        return Right(rows);
      },
    );
  }

  GroupSharingFailure _failure(DatabaseFailure failure) => switch (failure.kind) {
    DatabaseFailureKind.authentication => GroupSharingFailure.signedOut,
    DatabaseFailureKind.permission => GroupSharingFailure.permission,
    DatabaseFailureKind.conflict => GroupSharingFailure.conflict,
    DatabaseFailureKind.invalidData => GroupSharingFailure.invalidData,
    _ => GroupSharingFailure.connection,
  };
}
