import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';

final class GroupSharingInteractor {
  const GroupSharingInteractor({required this._repository, required this._links});

  final GroupSharingRepository _repository;
  final GroupInviteLink _links;

  bool get isSignedIn => _repository.isSignedIn;

  String? tokenFromLink(String link) => _links.parse(link);

  Future<Either<GroupSharingFailure, GroupInvitation>> createInvitation(HomeGroup group, int? targetKey) {
    if (targetKey != null && group.participantIndexOf(targetKey) < 0) {
      return Future.value(const Left(GroupSharingFailure.invalidData));
    }
    return _repository.createInvitation(group, targetKey);
  }

  Future<Either<GroupSharingFailure, Unit>> revokeInvitations(HomeGroup group) => _repository.revokeInvitations(group);

  Future<Either<GroupSharingFailure, GroupInvitationPreview>> preview(String token) => _repository.preview(token);

  Future<Either<GroupSharingFailure, HomeGroup>> join(String token, String name) =>
      _repository.join(token, name.trim());
}
