import 'package:home_feature/src/data/repository/live_group_sync.dart';
import 'package:core/core.dart';
import 'package:home_feature/src/data/repository/group_sync.dart';
import 'package:home_feature/src/data/source/group_sync_source.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/source/shared_groups_remote_source.dart';
import 'package:home_feature/src/data/source/shared_groups_local_source.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';
import 'package:home_feature/src/data/repository/local_group_participant_repository.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/group_sync_mapper.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/data/source/home_groups_remote_source.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';

abstract interface class HomeDataDependencyModuleResolver {
  static void register() {
    DependencyProvider.registerLazySingleton<GroupParticipantRepository>(() {
      final preferences = DependencyProvider.get<PreferencesStorage>();
      return LocalGroupParticipantRepository(preferences: preferences);
    });
    DependencyProvider.registerLazySingleton<BoxHomeGroupsSource>(() {
      final database = DependencyProvider.get<RemoteDatabase>();
      return BoxHomeGroupsSource(currentAccount: () => database.currentUserId);
    }, dispose: (source) => source.close());
    DependencyProvider.registerLazySingleton<HomeGroupsSource>(DependencyProvider.get<BoxHomeGroupsSource>);

    DependencyProvider.registerLazySingleton<ExpenseCategoriesRepository>(() {
      final groupsSource = DependencyProvider.get<BoxHomeGroupsSource>();
      return BoxExpenseCategoriesRepository(groupsSource: groupsSource);
    });
    DependencyProvider.registerLazySingleton<GroupExpensesSource>(() {
      final groupsSource = DependencyProvider.get<BoxHomeGroupsSource>();
      return BoxGroupExpensesSource(groups: groupsSource);
    });
    DependencyProvider.registerLazySingleton<GroupExpenseMapper>(GroupExpenseMapper.new);
    DependencyProvider.registerLazySingleton<GroupExpensesRepository>(
      () => GroupExpensesRepositoryImpl(
        source: DependencyProvider.get<GroupExpensesSource>(),
        mapper: DependencyProvider.get<GroupExpenseMapper>(),
        sharing: DependencyProvider.get<GroupSharingRepositoryImpl>(),
      ),
    );

    DependencyProvider.registerLazySingleton<HomeGroupMapper>(() => const HomeGroupMapper());
    DependencyProvider.registerLazySingleton<SharedGroupsLocalSource>(() {
      final groups = DependencyProvider.get<BoxHomeGroupsSource>();
      return SharedGroupsLocalSource(groups: groups);
    });
    DependencyProvider.registerLazySingleton<SharedGroupsRemoteSource>(() {
      final database = DependencyProvider.get<RemoteDatabase>();
      return SharedGroupsRemoteSource(database: database);
    });
    DependencyProvider.registerLazySingleton<SharedGroupMapper>(SharedGroupMapper.new);
    DependencyProvider.registerLazySingleton<GroupSharingRepositoryImpl>(
      () => GroupSharingRepositoryImpl(
        local: DependencyProvider.get<SharedGroupsLocalSource>(),
        remote: DependencyProvider.get<SharedGroupsRemoteSource>(),
        categories: DependencyProvider.get<ExpenseCategoriesRepository>(),
        groupsMapper: DependencyProvider.get<HomeGroupMapper>(),
        expensesMapper: DependencyProvider.get<GroupExpenseMapper>(),
        mapper: DependencyProvider.get<SharedGroupMapper>(),
        links: DependencyProvider.get<GroupInviteLink>(),
      ),
    );
    DependencyProvider.registerLazySingleton<GroupSharingRepository>(
      DependencyProvider.get<GroupSharingRepositoryImpl>,
    );
    DependencyProvider.registerLazySingleton<HomeGroupsRemoteSource>(
      () => HomeGroupsRemoteSourceImpl(database: DependencyProvider.get<RemoteDatabase>()),
    );
    DependencyProvider.registerLazySingleton<GroupSync>(() {
      final groups = DependencyProvider.get<BoxHomeGroupsSource>();
      final database = DependencyProvider.get<RemoteDatabase>();
      final categories = DependencyProvider.get<ExpenseCategoriesRepository>();
      final local = GroupSyncSource(groups: groups);
      final sharedMapper = DependencyProvider.get<SharedGroupMapper>();
      final groupsMapper = DependencyProvider.get<HomeGroupMapper>();
      final mapper = GroupSyncMapper(groups: groupsMapper, shared: sharedMapper);

      return GroupSync(
        local: local,
        database: database,
        categories: categories,
        mapper: mapper,
        sharedMapper: sharedMapper,
      );
    });
    DependencyProvider.registerLazySingleton<LiveGroupSync>(() {
      final database = DependencyProvider.get<RemoteDatabase>();
      final worker = DependencyProvider.get<GroupSync>();
      final sharing = DependencyProvider.get<GroupSharingRepositoryImpl>();
      return LiveGroupSync(database: database, worker: worker, sharing: sharing);
    }, dispose: (sync) => sync.close());
    DependencyProvider.registerLazySingleton<SyncMonitor>(DependencyProvider.get<LiveGroupSync>);
    DependencyProvider.registerLazySingleton<HomeGroupsRepository>(() {
      final source = DependencyProvider.get<HomeGroupsSource>();
      final mapper = DependencyProvider.get<HomeGroupMapper>();
      final remote = DependencyProvider.get<HomeGroupsRemoteSource>();
      final sharing = DependencyProvider.get<GroupSharingRepositoryImpl>();
      final session = DependencyProvider.get<AuthSessionSource>();
      final sync = DependencyProvider.get<LiveGroupSync>();
      return HomeGroupsRepositoryImpl(
        source: source,
        mapper: mapper,
        remote: remote,
        sharing: sharing,
        session: session,
        sync: sync,
      );
    });
  }
}
