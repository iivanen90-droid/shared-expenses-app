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

  bool get isBusy => status == JoinGroupStatus.loading || status == JoinGroupStatus.joining;

  bool get canSubmit => link.trim().isNotEmpty && preview == null && !isBusy;

  bool get canConfirm {
    final invitation = preview;
    if (invitation == null || isBusy || status == JoinGroupStatus.joined) return false;
    return !invitation.needsName || name.trim().isNotEmpty;
  }
}
