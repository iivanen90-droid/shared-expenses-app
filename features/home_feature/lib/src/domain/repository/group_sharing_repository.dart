import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

typedef SharingResult<T> = Future<Either<GroupSharingFailure, T>>;

abstract interface class GroupSharingRepository {
  String? get currentUserId;
  bool get isSignedIn;
  SharingResult<CreatedGroupInvitation> createInvitation(HomeGroup group, int? targetKey);
  SharingResult<Unit> revokeInvitations(HomeGroup group);
  SharingResult<GroupInvitationPreview> preview(String token);
  SharingResult<HomeGroup> join(String token, String name);
}
