import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';

final class LocalGroupParticipantRepository implements GroupParticipantRepository {
  const LocalGroupParticipantRepository({required this._preferences});

  final PreferencesStorage _preferences;

  String _key(HomeGroup group) {
    final identity = group.stableId.isEmpty ? 'local.${group.id}' : 'stable.${group.stableId}';
    return 'group-balances.participant.$identity';
  }

  @override
  Future<int?> readCurrentParticipant(HomeGroup group) async {
    try {
      final preferenceKey = _key(group);
      final participantKey = await _preferences.readInt(key: preferenceKey);
      if (participantKey == null) return null;
      final index = group.participantIndexOf(participantKey);
      return index < 0 ? null : index;
    } on Exception {
      return null;
    }
  }

  @override
  Future<bool> saveCurrentParticipant(HomeGroup group, int index) async {
    try {
      final preferenceKey = _key(group);
      final participantKey = group.participantKeyAt(index);
      await _preferences.writeInt(key: preferenceKey, value: participantKey);
      return true;
    } on Exception {
      return false;
    }
  }
}
