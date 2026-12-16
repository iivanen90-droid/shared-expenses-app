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
      return await _preferences.readInt(key: preferenceKey);
    } on Exception {
      return null;
    }
  }

  @override
  Future<bool> saveCurrentParticipant(HomeGroup group, int index) async {
    try {
      final preferenceKey = _key(group);
      await _preferences.writeInt(key: preferenceKey, value: index);
      return true;
    } on Exception {
      return false;
    }
  }
}
