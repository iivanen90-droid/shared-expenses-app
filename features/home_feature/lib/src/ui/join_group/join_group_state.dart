import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';

part 'join_group_state.freezed.dart';

enum JoinGroupStatus { empty, ready, loading, previewed, joining, joined, failed, signInRequired }

@Freezed(toStringOverride: false)
abstract class JoinGroupState with _$JoinGroupState {
  const JoinGroupState._();

  const factory JoinGroupState({
    @Default(JoinGroupStatus.empty) JoinGroupStatus status,
    @Default('') String link,
    @Default('') String name,
    GroupInvitationPreview? preview,
    GroupSharingFailure? failure,
    int? groupId,
  }) = _JoinGroupState;

  bool get isBusy {
    return status == JoinGroupStatus.loading || status == JoinGroupStatus.joining;
  }

  bool get canSubmit {
    if (isBusy) return false;
    if (preview != null) return false;

    return link.trim().isNotEmpty;
  }

  bool get canConfirm {
    final invitation = preview;
    if (invitation == null) return false;
    if (isBusy) return false;
    if (status == JoinGroupStatus.joined) return false;

    if (invitation.needsName) {
      return name.trim().isNotEmpty;
    }

    return true;
  }
}
