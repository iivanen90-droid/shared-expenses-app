enum GroupSharingFailure {
  signedOut,
  permission,
  invalidLink,
  expired,
  revoked,
  occupied,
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
