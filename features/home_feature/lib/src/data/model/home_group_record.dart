import 'package:objectbox/objectbox.dart';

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
}
