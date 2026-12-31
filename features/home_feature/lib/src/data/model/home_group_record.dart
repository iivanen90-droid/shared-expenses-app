import 'package:objectbox/objectbox.dart';
import 'package:home_feature/src/domain/entity/group_access.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:uuid/uuid.dart';

@Entity()
class HomeGroupRecord {
  HomeGroupRecord({
    this.id = 0,
    required this.name,
    required this.emoji,
    required this.currencyCode,
    required this.participants,
    this.stableId = '',
    this.ownerId = '',
    this.remoteState = 'localOnly',
    this.participantKeys = const [],
    this.nextParticipantKey = 0,
    this.adminParticipantKey,
    this.sharedAccountId = '',
    this.pendingChangeId,
    this.syncRevision = 0,
    this.deleted = false,
    this.isShared = false,
    this.sharedRevision = 0,
    this.sharedAdmin = false,
    this.sharedParticipantKey,
  });

  @Id()
  int id;
  String name;
  String emoji;
  String currencyCode;
  List<String> participants;
  String stableId;
  String ownerId;
  String remoteState;

  @Property(type: PropertyType.intVector)
  List<int> participantKeys;
  int nextParticipantKey;
  int? adminParticipantKey;
  String sharedAccountId;
  // One outbox entry per group. Null marks a pre-sync record, empty means acknowledged.
  String? pendingChangeId;
  int syncRevision;
  bool deleted;
  String? inFlightChangeId;
  String? sharedOperations;
  String? queuedOperations;
  bool isShared;
  int sharedRevision;
  bool sharedAdmin;
  int? sharedParticipantKey;

  bool belongsTo(String? account) {
    if (deleted) return false;
    return canAccessGroup(ownerId: ownerId, sharedAccountId: sharedAccountId, account: account);
  }

  void markPending() {
    if (ownerId.isEmpty) return;
    if (sharedAccountId.isNotEmpty) return;
    pendingChangeId = const Uuid().v4();
    remoteState = GroupRemoteState.pending.name;
  }
}
