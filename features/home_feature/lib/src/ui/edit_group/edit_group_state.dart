import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

part 'edit_group_state.freezed.dart';

enum EditGroupStatus { loading, unavailable, editing, saving, saved }

typedef EditParticipant = ({Object id, int? key, String name});

@Freezed(toStringOverride: false, makeCollectionsUnmodifiable: false)
abstract class EditGroupState with _$EditGroupState {
  const EditGroupState._();

  const factory EditGroupState({
    @Default(EditGroupStatus.loading) EditGroupStatus status,
    HomeGroup? group,
    @Default('') String name,
    @Default('') String emoji,
    @Default(<EditParticipant>[]) List<EditParticipant> participants,
    Set<int>? participantKeysWithHistory,
    Object? adminId,
    @Default(false) bool showFieldErrors,
    GroupEditFailure? saveFailure,
  }) = _EditGroupState;

  bool get canEdit => status == EditGroupStatus.editing;
  bool get adminMissing => participants.isNotEmpty && adminId == null;
  bool get hasSavedAdmin => group?.adminParticipantKey != null;

  bool get shouldShowAdminPrompt => !hasSavedAdmin && participants.isNotEmpty;

  bool isSelectedAdmin(EditParticipant participant) {
    return identical(adminId, participant.id);
  }

  bool shouldShowAdminChoice(EditParticipant participant) {
    if (hasSavedAdmin) return false;
    return !isSelectedAdmin(participant);
  }

  bool isProtected(EditParticipant participant) {
    final adminKey = group?.adminParticipantKey;
    if (adminKey == null) return false;
    return adminKey == participant.key;
  }
}
