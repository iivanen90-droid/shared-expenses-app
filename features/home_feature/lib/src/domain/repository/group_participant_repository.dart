import 'package:home_feature/src/domain/entity/home_group.dart';

abstract interface class GroupParticipantRepository {
  Future<int?> readCurrentParticipant(HomeGroup group);
  Future<bool> saveCurrentParticipant(HomeGroup group, int index);
}
