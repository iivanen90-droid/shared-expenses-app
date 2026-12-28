import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/interactor/group_sharing_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/group_share/group_share_state.dart';

final class GroupShareCubit extends SafeCubitWrapper<GroupShareState> {
  GroupShareCubit({required this._groups, required this._sharing}) : super(const GroupShareState());

  final HomeGroupsInteractor _groups;
  final GroupSharingInteractor _sharing;

  bool get isSignedIn => _sharing.isSignedIn;

  Future<void> initialize(int groupId) async {
    emit(const GroupShareState());

    final result = await _groups.getGroupById(groupId);
    final group = result.getOrElse((_) => null);
    if (group == null) {
      const failedState = GroupShareState(status: GroupShareStatus.failed, failure: GroupSharingFailure.storage);
      emit(failedState);
      return;
    }

    emit(GroupShareState(status: GroupShareStatus.ready, group: group));
  }

  Future<void> createInvitation(int? targetKey) async {
    final group = state.group;
    if (group == null) return;
    if (state.isBusy) return;

    emit(GroupShareState(status: GroupShareStatus.working, group: group));

    final result = await _sharing.createInvitation(group, targetKey);
    final nextState = result.match(
      (failure) {
        return GroupShareState(status: GroupShareStatus.failed, group: group, failure: failure);
      },
      (createdInvitation) {
        return GroupShareState(
          status: GroupShareStatus.ready,
          group: createdInvitation.group,
          invitation: createdInvitation.invitation,
        );
      },
    );

    emit(nextState);
  }

  Future<void> revokeInvitations() async {
    final group = state.group;
    if (group == null || state.isBusy) return;
    final invitation = state.invitation;
    emit(GroupShareState(status: GroupShareStatus.working, group: group, invitation: invitation));
    final result = await _sharing.revokeInvitations(group);
    result.match(
      (failure) {
        final failedState = GroupShareState(
          status: GroupShareStatus.failed,
          group: group,
          invitation: invitation,
          failure: failure,
        );
        emit(failedState);
      },
      (_) {
        emit(GroupShareState(status: GroupShareStatus.revoked, group: group));
      },
    );
  }
}
