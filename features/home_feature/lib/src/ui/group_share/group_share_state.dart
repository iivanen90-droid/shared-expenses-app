import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

enum GroupShareStatus { loading, ready, working, failed, revoked }

final class GroupShareState {
  const GroupShareState({this.status = GroupShareStatus.loading, this.group, this.invitation, this.failure});

  final GroupShareStatus status;
  final HomeGroup? group;
  final GroupInvitation? invitation;
  final GroupSharingFailure? failure;

  bool get isBusy => status == GroupShareStatus.loading || status == GroupShareStatus.working;

  bool get showRevokeButton {
    final currentGroup = group;
    if (currentGroup == null) return false;
    if (currentGroup.isShared) return true;
    if (currentGroup.sharingPending) return true;

    return invitation != null;
  }
}
