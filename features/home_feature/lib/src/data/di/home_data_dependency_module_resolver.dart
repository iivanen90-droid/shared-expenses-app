import 'package:core/core.dart';
import 'package:home_feature/src/data/repository/local_group_participant_repository.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/data/source/home_groups_remote_source.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';

abstract interface class HomeDataDependencyModuleResolver {
  static void register() {
    DependencyProvider.registerLazySingleton<GroupParticipantRepository>(() {
      final preferences = DependencyProvider.get<PreferencesStorage>();
      return LocalGroupParticipantRepository(preferences: preferences);
    });
    DependencyProvider.registerLazySingleton<BoxHomeGroupsSource>(
      BoxHomeGroupsSource.new,
      dispose: (source) => source.close(),
    );
    DependencyProvider.registerLazySingleton<HomeGroupsSource>(DependencyProvider.get<BoxHomeGroupsSource>);

    DependencyProvider.registerLazySingleton<ExpenseCategoriesRepository>(() {
      final groupsSource = DependencyProvider.get<BoxHomeGroupsSource>();
      return BoxExpenseCategoriesRepository(groupsSource: groupsSource);
    });
    DependencyProvider.registerLazySingleton<GroupExpensesSource>(() {
      final groupsSource = DependencyProvider.get<BoxHomeGroupsSource>();
      return BoxGroupExpensesSource(openDatabase: groupsSource.openDatabase);
    });
    DependencyProvider.registerLazySingleton<GroupExpenseMapper>(GroupExpenseMapper.new);
    DependencyProvider.registerLazySingleton<GroupExpensesRepository>(
      () => GroupExpensesRepositoryImpl(
        source: DependencyProvider.get<GroupExpensesSource>(),
        mapper: DependencyProvider.get<GroupExpenseMapper>(),
      ),
    );

    DependencyProvider.registerLazySingleton<HomeGroupMapper>(() => const HomeGroupMapper());
    DependencyProvider.registerLazySingleton<HomeGroupsRemoteSource>(
      () => HomeGroupsRemoteSourceImpl(database: DependencyProvider.get<RemoteDatabase>()),
    );
    DependencyProvider.registerLazySingleton<HomeGroupsRepository>(
      () => HomeGroupsRepositoryImpl(
        source: DependencyProvider.get<HomeGroupsSource>(),
        mapper: DependencyProvider.get<HomeGroupMapper>(),
        remote: DependencyProvider.get<HomeGroupsRemoteSource>(),
      ),
    );
  }
}
