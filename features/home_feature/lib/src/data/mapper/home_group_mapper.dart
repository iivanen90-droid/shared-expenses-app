import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:uuid/uuid.dart';

final class HomeGroupMapper {
  const HomeGroupMapper();

  HomeGroupRecord toRecord(NewGroup group) => HomeGroupRecord(
    name: group.name,
    emoji: group.emoji,
    currencyCode: group.currencyCode,
    participants: group.participants,
    stableId: const Uuid().v4(),
  );

  HomeGroupRecord toEditRecord(HomeGroup group) => HomeGroupRecord(
    id: group.id,
    name: group.name,
    emoji: group.emoji,
    currencyCode: group.currencyCode,
    participants: List.of(group.participants),
    stableId: group.stableId,
    ownerId: group.ownerId,
    remoteState: group.remoteState.name,
    participantKeys: List.of(group.participantKeys),
    nextParticipantKey: group.nextParticipantKey,
    adminParticipantKey: group.adminParticipantKey,
  );

  HomeGroup toDomain(HomeGroupRecord record) => HomeGroup(
    id: record.id,
    name: record.name,
    emoji: record.emoji,
    currencyCode: record.currencyCode,
    participants: List<String>.unmodifiable(record.participants),
    stableId: record.stableId,
    participantKeys: List<int>.unmodifiable(record.participantKeys),
    nextParticipantKey: record.nextParticipantKey,
    adminParticipantKey: record.adminParticipantKey,
    isShared: record.isShared,
    sharingPending: record.sharedAccountId.isNotEmpty && !record.isShared,
    sharedRevision: record.sharedRevision,
    sharedAdmin: record.sharedAdmin,
    sharedParticipantKey: record.sharedParticipantKey,
    ownerId: record.ownerId,
    sharedAccountId: record.sharedAccountId,
    remoteState: GroupRemoteState.values.firstWhere(
      (value) => value.name == record.remoteState,
      orElse: () => GroupRemoteState.notConfirmed,
    ),
  );
}
