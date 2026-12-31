import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/interactor/group_sharing_interactor.dart';
import 'package:home_feature/src/ui/join_group/join_group_state.dart';

final class JoinGroupCubit extends SafeCubitWrapper<JoinGroupState> {
  JoinGroupCubit({required this._sharing}) : super(const JoinGroupState());

  final GroupSharingInteractor _sharing;
  String? _previewAccount;

  bool _checkAccount(String? account) {
    final current = _sharing.currentUserId;
    if (current != null && current == account) return true;

    _previewAccount = null;
    final status = current == null ? JoinGroupStatus.signInRequired : JoinGroupStatus.ready;
    emit(JoinGroupState(status: status, link: state.link));
    return false;
  }

  void updateInviteLink(String value) {
    if (state.isBusy) return;
    final status = value.trim().isEmpty ? JoinGroupStatus.empty : JoinGroupStatus.ready;
    emit(JoinGroupState(status: status, link: value));
  }

  void updateName(String name) {
    if (state.isBusy) return;
    emit(state.copyWith(name: name, failure: null));
  }

  Future<void> submit() async {
    if (!state.canSubmit) return;
    final token = _sharing.tokenFromLink(state.link);
    if (token == null) {
      final failedState = state.copyWith(
        status: JoinGroupStatus.failed,
        failure: GroupSharingFailure.invalidLink,
        preview: null,
      );
      emit(failedState);
      return;
    }
    final account = _sharing.currentUserId;
    if (!_checkAccount(account)) return;
    emit(state.copyWith(status: JoinGroupStatus.loading, failure: null, preview: null));
    final result = await _sharing.preview(token);
    if (!_checkAccount(account)) return;
    result.match(
      (failure) {
        emit(state.copyWith(status: JoinGroupStatus.failed, failure: failure));
      },
      (preview) {
        _previewAccount = account;
        emit(state.copyWith(status: JoinGroupStatus.previewed, preview: preview));
      },
    );
  }

  Future<void> confirm() async {
    if (!state.canConfirm) return;
    final token = _sharing.tokenFromLink(state.link);
    if (token == null) return;
    final account = _previewAccount;
    if (!_checkAccount(account)) return;
    emit(state.copyWith(status: JoinGroupStatus.joining, failure: null));
    final result = await _sharing.join(token, state.name);
    if (!_checkAccount(account)) return;
    result.match(
      (failure) {
        emit(state.copyWith(status: JoinGroupStatus.failed, failure: failure));
      },
      (group) {
        emit(state.copyWith(status: JoinGroupStatus.joined, groupId: group.id));
      },
    );
  }
}
