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
  return GroupSharingRepositoryImpl(
    local: SharedGroupsLocalSource(groups: source),
    remote: SharedGroupsRemoteSource(database: database),
    categories: categories,
    groupsMapper: const HomeGroupMapper(),
    expensesMapper: const GroupExpenseMapper(),
    mapper: const SharedGroupMapper(),
    links: const GroupInviteLink(
      AuthConfiguration(
        url: 'https://project.supabase.co',
        publishableKey: 'sb_publishable_test',
        environment: EnvironmentType.dev,
      ),
    ),
  );
}
