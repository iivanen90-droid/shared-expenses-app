import 'package:home_feature/src/domain/entity/home_group.dart';

enum GroupSharingFailure {
  signedOut,
  permission,
  invalidLink,
  expired,
  revoked,
  occupied,
  participantHasHistory,
  connection,
  conflict,
  invalidData,
  storage,
}

final class GroupInvitation {
  const GroupInvitation({required this.link, required this.expiresAt});

  final Uri link;
  final DateTime expiresAt;
}

final class CreatedGroupInvitation {
  const CreatedGroupInvitation({required this.group, required this.invitation});

  final HomeGroup group;
  final GroupInvitation invitation;
}

final class GroupInvitationPreview {
  const GroupInvitationPreview({
    required this.name,
    required this.emoji,
    this.participantName,
    required this.alreadyMember,
  });

  final String name;
  final String emoji;
  final String? participantName;
  final bool alreadyMember;

  bool get needsName => participantName == null && !alreadyMember;
}
