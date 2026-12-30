import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/data/source/shared_groups_local_source.dart';
import 'package:home_feature/src/data/source/shared_groups_remote_source.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

GroupSharingRepositoryImpl sharingFixture(
  RemoteDatabase database,
  BoxHomeGroupsSource source,
  ExpenseCategoriesRepository categories,
) {
  final local = SharedGroupsLocalSource(groups: source);
  final remote = SharedGroupsRemoteSource(database: database);
  const configuration = AuthConfiguration(
    url: 'https://project.supabase.co',
    publishableKey: 'sb_publishable_test',
    environment: EnvironmentType.dev,
  );
  const links = GroupInviteLink(configuration);

  return GroupSharingRepositoryImpl(
    local: local,
    remote: remote,
    categories: categories,
    groupsMapper: const HomeGroupMapper(),
    expensesMapper: const GroupExpenseMapper(),
    mapper: const SharedGroupMapper(),
    links: links,
  );
}
