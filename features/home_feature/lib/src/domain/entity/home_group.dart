import 'package:home_feature/src/domain/entity/group_access.dart';

typedef NewGroup = ({String name, String emoji, String currencyCode, List<String> participants});

enum GroupRemoteState { localOnly, pending, uploaded, notConfirmed }

final class HomeGroup {
  const HomeGroup({
    required this.id,
    required this.name,
    required this.emoji,
    required this.currencyCode,
    required this.participants,
    this.stableId = '',
    this.remoteState = GroupRemoteState.localOnly,
    this.participantKeys = const [],
    this.nextParticipantKey = 0,
    this.adminParticipantKey,
    this.isShared = false,
    this.sharingPending = false,
    this.sharedRevision = 0,
    this.sharedAdmin = false,
    this.sharedParticipantKey,
    this.ownerId = '',
    this.sharedAccountId = '',
  });

  final int id;
  final String name;
  final String emoji;
  final String currencyCode;
  final List<String> participants;
  final String stableId;
  final GroupRemoteState remoteState;
  final List<int> participantKeys;
  final int nextParticipantKey;
  final int? adminParticipantKey;
  final bool isShared;
  final bool sharingPending;
  final int sharedRevision;
  final bool sharedAdmin;
  final int? sharedParticipantKey;
  final String ownerId;
  final String sharedAccountId;

  bool belongsTo(String? account) {
    return canAccessGroup(ownerId: ownerId, sharedAccountId: sharedAccountId, account: account);
  }

  bool get canEdit {
    if (sharingPending) return false;
    if (!isShared) return true;
    return sharedAdmin;
  }

  // Legacy groups stored identity by position. Keep those keys valid after the first edit.
  int participantKeyAt(int index) {
    if (participantKeys.isEmpty) return index;
    return participantKeys[index];
  }

  int participantIndexOf(int key) {
    if (participantKeys.isNotEmpty) return participantKeys.indexOf(key);
    if (key < 0) return -1;
    return key < participants.length ? key : -1;
  }
}
