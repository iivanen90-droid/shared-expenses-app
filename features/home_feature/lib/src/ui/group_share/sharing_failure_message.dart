import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';

String sharingFailureMessage(GroupSharingFailure failure) => switch (failure) {
  GroupSharingFailure.signedOut => LocaleKeys.inviteSignIn,
  GroupSharingFailure.permission => LocaleKeys.inviteAdminOnly,
  GroupSharingFailure.invalidLink => LocaleKeys.inviteInvalid,
  GroupSharingFailure.expired => LocaleKeys.inviteExpired,
  GroupSharingFailure.revoked => LocaleKeys.inviteRevokedError,
  GroupSharingFailure.participantHasHistory => LocaleKeys.editGroupHasHistory,
  GroupSharingFailure.occupied => LocaleKeys.inviteOccupied,
  GroupSharingFailure.connection => LocaleKeys.inviteConnectionFailed,
  GroupSharingFailure.conflict => LocaleKeys.inviteConflict,
  GroupSharingFailure.invalidData => LocaleKeys.inviteInvalidData,
  GroupSharingFailure.storage => LocaleKeys.inviteStorageFailed,
};
