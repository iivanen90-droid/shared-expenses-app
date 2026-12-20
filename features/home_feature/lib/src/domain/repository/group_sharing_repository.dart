import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

abstract interface class GroupSharingRepository {
  bool get isSignedIn;
  Future<Either<GroupSharingFailure, GroupInvitation>> createInvitation(HomeGroup group, int? targetKey);
  Future<Either<GroupSharingFailure, Unit>> revokeInvitations(HomeGroup group);
  Future<Either<GroupSharingFailure, GroupInvitationPreview>> preview(String token);
  Future<Either<GroupSharingFailure, HomeGroup>> join(String token, String name);
}
