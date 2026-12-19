import 'package:core/core.dart';
import 'package:home_feature/src/domain/interactor/expense_categories_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_insights_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';

abstract interface class HomeDomainDependencyModuleResolver {
  static void register() {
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
    DependencyProvider.registerLazySingleton<GroupInsightsInteractor>(
      () => GroupInsightsInteractorImpl(
        groups: DependencyProvider.get<HomeGroupsRepository>(),
        expenses: DependencyProvider.get<GroupExpensesRepository>(),
        categories: DependencyProvider.get<ExpenseCategoriesRepository>(),
      ),
    );
    DependencyProvider.registerLazySingleton<HomeGroupsInteractor>(
      () => HomeGroupsInteractorImpl(repository: DependencyProvider.get<HomeGroupsRepository>()),
    );
  }
}
