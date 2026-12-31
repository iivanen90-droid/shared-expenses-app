import 'package:core/core.dart';
import 'package:home_feature/src/domain/interactor/expense_categories_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_insights_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_sharing_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';

abstract interface class HomeDomainDependencyModuleResolver {
  static void register() {
    DependencyProvider.registerLazySingleton<SyncInteractor>(() {
      final monitor = DependencyProvider.get<SyncMonitor>();
      return SyncInteractor(monitor: monitor);
    });
    DependencyProvider.registerLazySingleton<GroupSharingInteractor>(() {
      final repository = DependencyProvider.get<GroupSharingRepository>();
      final links = DependencyProvider.get<GroupInviteLink>();
      return GroupSharingInteractor(repository: repository, links: links);
    });
    DependencyProvider.registerLazySingleton<ExpenseCategoriesInteractor>(
      () => ExpenseCategoriesInteractor(repository: DependencyProvider.get<ExpenseCategoriesRepository>()),
    );
    DependencyProvider.registerLazySingleton<GroupBalancesInteractor>(() {
      final participantRepository = DependencyProvider.get<GroupParticipantRepository>();
      return GroupBalancesInteractor(participants: participantRepository);
    });
    DependencyProvider.registerLazySingleton<GroupExpensesInteractor>(
      () => GroupExpensesInteractorImpl(repository: DependencyProvider.get<GroupExpensesRepository>()),
    );
    DependencyProvider.registerLazySingleton<GroupInsightsInteractor>(() {
      final groups = DependencyProvider.get<HomeGroupsRepository>();
      final expenses = DependencyProvider.get<GroupExpensesRepository>();
      final categories = DependencyProvider.get<ExpenseCategoriesRepository>();

      return GroupInsightsInteractorImpl(groups: groups, expenses: expenses, categories: categories);
    });
    DependencyProvider.registerLazySingleton<HomeGroupsInteractor>(
      () => HomeGroupsInteractorImpl(repository: DependencyProvider.get<HomeGroupsRepository>()),
    );
  }
}
