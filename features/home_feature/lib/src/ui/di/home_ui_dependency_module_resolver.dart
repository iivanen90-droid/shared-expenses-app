import 'package:core/core.dart';
import 'package:home_feature/src/domain/interactor/expense_categories_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_insights_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_sharing_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/ui/add_expense/add_expense_cubit.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';
import 'package:home_feature/src/ui/create_group/create_group_cubit.dart';
import 'package:home_feature/src/ui/edit_group/edit_group_cubit.dart';
import 'package:home_feature/src/ui/group/group_details_cubit.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_cubit.dart';
import 'package:home_feature/src/ui/group_share/group_share_cubit.dart';
import 'package:home_feature/src/ui/home/home_analytics.dart';
import 'package:home_feature/src/ui/home/state/home_cubit.dart';
import 'package:home_feature/src/ui/join_group/join_group_cubit.dart';

abstract interface class HomeUiDependencyModuleResolver {
  static HomeCubit createHomeCubit() => DependencyProvider.get<HomeCubit>();

  static void register() {
    DependencyProvider.registerFactory<ExpenseCategoriesCubit>(
      () => ExpenseCategoriesCubit(interactor: DependencyProvider.get<ExpenseCategoriesInteractor>()),
    );
    DependencyProvider.registerFactory<GroupDetailsCubit>(() {
      final sync = DependencyProvider.get<SyncInteractor>();
      final groups = DependencyProvider.get<HomeGroupsInteractor>();
      final expenses = DependencyProvider.get<GroupExpensesInteractor>();
      final balances = DependencyProvider.get<GroupBalancesInteractor>();
      return GroupDetailsCubit(sync: sync, interactor: groups, expenses: expenses, balances: balances);
    });
    DependencyProvider.registerFactory<AddExpenseCubit>(
      () => AddExpenseCubit(
        groups: DependencyProvider.get<HomeGroupsInteractor>(),
        expenses: DependencyProvider.get<GroupExpensesInteractor>(),
      ),
    );
    DependencyProvider.registerFactory<EditGroupCubit>(
      () => EditGroupCubit(
        groups: DependencyProvider.get<HomeGroupsInteractor>(),
        expenses: DependencyProvider.get<GroupExpensesInteractor>(),
      ),
    );
    DependencyProvider.registerFactory<GroupInsightsCubit>(() {
      final interactor = DependencyProvider.get<GroupInsightsInteractor>();
      final sync = DependencyProvider.get<SyncInteractor>();
      return GroupInsightsCubit(interactor: interactor, sync: sync);
    });
    DependencyProvider.registerFactory<JoinGroupCubit>(() {
      final sharing = DependencyProvider.get<GroupSharingInteractor>();
      return JoinGroupCubit(sharing: sharing);
    });
    DependencyProvider.registerFactory<GroupShareCubit>(() {
      final groups = DependencyProvider.get<HomeGroupsInteractor>();
      final sharing = DependencyProvider.get<GroupSharingInteractor>();
      return GroupShareCubit(groups: groups, sharing: sharing);
    });
    DependencyProvider.registerFactory<CreateGroupCubit>(
      () => CreateGroupCubit(interactor: DependencyProvider.get<HomeGroupsInteractor>()),
    );
    DependencyProvider.registerFactory<HomeAnalytics>(
      () => HomeAnalyticsImpl(trackerFactory: DependencyProvider.get<AnalyticsTrackerFactory>()),
    );
    DependencyProvider.registerFactory<HomeCubit>(() {
      final sync = DependencyProvider.get<SyncInteractor>();
      final analytics = DependencyProvider.get<HomeAnalytics>();
      final groups = DependencyProvider.get<HomeGroupsInteractor>();
      return HomeCubit(sync: sync, analytics: analytics, interactor: groups);
    });
  }
}
