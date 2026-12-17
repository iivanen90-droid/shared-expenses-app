typedef GroupParticipantEdit = ({int? key, String name});

final class GroupEdit {
  const GroupEdit({required this.name, required this.emoji, required this.participants, required this.adminIndex});

  final String name;
  final String emoji;
  final List<GroupParticipantEdit> participants;
  final int? adminIndex;
}

enum GroupEditFailure { unavailable, conflict, invalid, ownParticipant, participantHasHistory }
