import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

final class GroupsStorageFailure extends Failure {
  const GroupsStorageFailure();
}

abstract interface class HomeGroupsRepository {
  Stream<Either<GroupsStorageFailure, List<HomeGroup>>> watchGroups();
  Future<Either<GroupsStorageFailure, HomeGroup>> create(NewGroup group);
  Future<Either<GroupsStorageFailure, HomeGroup?>> getGroupById(int id, {bool localOnly = false});
  Future<Either<GroupEditFailure, HomeGroup>> saveEdit(HomeGroup original, PreparedGroupEdit edit);
}
