import 'package:home_feature/src/domain/entity/home_group.dart';

typedef GroupParticipantEdit = ({int? key, String name});

final class GroupEdit {
  const GroupEdit({required this.name, required this.emoji, required this.participants, required this.adminIndex});

  final String name;
  final String emoji;
  final List<GroupParticipantEdit> participants;
  final int? adminIndex;
}

final class PreparedGroupEdit {
  const PreparedGroupEdit({required this.updatedGroup, required this.updatedIndices});

  final HomeGroup updatedGroup;
  final Map<int, int> updatedIndices;
}

enum GroupEditFailure { unavailable, conflict, invalid, ownParticipant, participantOccupied, participantHasHistory }
