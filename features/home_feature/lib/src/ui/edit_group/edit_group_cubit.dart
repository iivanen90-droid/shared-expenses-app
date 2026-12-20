import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/edit_group/edit_group_state.dart';

final class EditGroupCubit extends SafeCubitWrapper<EditGroupState> {
  EditGroupCubit({required this._groups, required this._expenses}) : super(const EditGroupState());

  final HomeGroupsInteractor _groups;
  final GroupExpensesInteractor _expenses;
  int _nextDraftId = 0;

  Future<void> initialize(int groupId) async {
    emit(const EditGroupState());
    final result = await _groups.getGroupById(groupId);
    final group = result.getOrElse((_) => null);
    if (group == null || group.sharingPending || (group.isShared && !group.sharedAdmin)) {
      emit(const EditGroupState(status: EditGroupStatus.unavailable));
      return;
    }

    final participants = <EditParticipant>[];
    int? adminId;

    for (final (index, name) in group.participants.indexed) {
      final key = group.participantKeyAt(index);

      final id = _nextDraftId;
      _nextDraftId++;

      participants.add((id: id, key: key, name: name));

      if (key == group.adminParticipantKey) {
        adminId = id;
      }
    }

    final history = await _loadHistory(group);
    emit(
      EditGroupState(
        status: EditGroupStatus.editing,
        group: group,
        name: group.name,
        emoji: group.emoji,
        participants: participants,
        participantKeysWithHistory: history,
        adminId: adminId,
      ),
    );
  }

  Future<Set<int>?> _loadHistory(HomeGroup group) async {
    final result = await _expenses.load(group);
    if (result.isLeft()) return null;

    final keys = <int>{};
    final operations = result.getOrElse((_) => const []);
    final participantCount = group.participants.length;
    for (final operation in operations) {
      final indices = [
        operation.payerIndex,
        ...operation.splitParticipantIndices,
        if (operation.transferRecipientIndex case final int recipient) recipient,
      ];
      for (final index in indices) {
        if (index < 0) return null;
        if (index >= participantCount) return null;
        keys.add(group.participantKeyAt(index));
      }
    }
    return keys;
  }

  void changeName(String name) {
    if (!state.canEdit) return;
    emit(state.copyWith(name: name, saveFailure: null));
  }

  void selectEmoji(String emoji) {
    if (!state.canEdit) return;
    emit(state.copyWith(emoji: emoji, saveFailure: null));
  }

  void addParticipant() {
    if (!state.canEdit) return;
    final id = _nextDraftId;
    _nextDraftId++;

    final participant = (id: id, key: null, name: '');

    emit(state.copyWith(participants: [...state.participants, participant], saveFailure: null));
  }

  void renameParticipant(EditParticipant participant, String name) {
    if (!state.canEdit) return;
    if (state.isProtected(participant)) return;

    final participants = <EditParticipant>[];
    for (final current in state.participants) {
      if (current.id == participant.id) {
        participants.add((id: current.id, key: current.key, name: name));
      } else {
        participants.add(current);
      }
    }

    emit(state.copyWith(participants: participants, saveFailure: null));
  }

  void selectAdmin(int id) {
    if (!state.canEdit) return;
    if (state.hasSavedAdmin) return;

    final participantExists = state.participants.any((participant) => participant.id == id);
    if (!participantExists) return;

    emit(state.copyWith(adminId: id, saveFailure: null));
  }

  GroupEditFailure? removeParticipant(EditParticipant participant) {
    if (!state.canEdit) return null;
    if (state.isProtected(participant)) return GroupEditFailure.ownParticipant;

    final key = participant.key;
    final history = state.participantKeysWithHistory;
    if (key != null) {
      if (history == null) return GroupEditFailure.unavailable;
      if (history.contains(key)) return GroupEditFailure.participantHasHistory;
    }

    final remainingParticipants = state.participants.where((item) => item.id != participant.id);
    final participants = remainingParticipants.toList();

    var adminId = state.adminId;
    if (state.isSelectedAdmin(participant)) {
      adminId = null;
    }

    final updatedState = state.copyWith(participants: participants, adminId: adminId, saveFailure: null);

    emit(updatedState);
    return null;
  }

  Future<void> save() async {
    if (!state.canEdit) return;
    final group = state.group;
    if (group == null) return;

    final name = state.name.trim();
    final participants = <GroupParticipantEdit>[];
    int? adminIndex;
    for (final (index, participant) in state.participants.indexed) {
      final name = participant.name.trim();

      participants.add((key: participant.key, name: name));

      if (state.isSelectedAdmin(participant)) {
        adminIndex = index;
      }
    }

    final hasUnnamedParticipant = participants.any((participant) => participant.name.isEmpty);
    if (name.isEmpty || hasUnnamedParticipant || state.adminMissing) {
      emit(state.copyWith(showFieldErrors: true, saveFailure: null));
      return;
    }

    final edit = GroupEdit(name: name, emoji: state.emoji, participants: participants, adminIndex: adminIndex);
    emit(state.copyWith(status: EditGroupStatus.saving, saveFailure: null));
    final result = await _groups.saveEdit(group, edit);
    final nextState = result.match(
      (failure) => state.copyWith(status: EditGroupStatus.editing, saveFailure: failure),
      (_) => state.copyWith(status: EditGroupStatus.saved),
    );

    emit(nextState);
  }
}
