import 'package:flutter/cupertino.dart' show CupertinoPage;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:home_feature/home_feature.dart';
import 'package:main_shell_feature/main_shell_feature.dart';
import 'package:router/src/go_router_config.dart';
import 'package:router/src/route_model.dart';
import 'package:splash_feature/splash_feature.dart';
import 'package:auth_feature/auth_feature.dart';

part 'routes_generator.g.dart';

@TypedGoRoute<AuthRoute>(path: AuthRoute.path)
@immutable
class AuthRoute extends GoRouteData with $AuthRoute implements RouteModel {
  const AuthRoute({this.inviteLink, this.shareGroupId});
  final String? inviteLink;
  final int? shareGroupId;
  static const path = '/auth';

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: AuthPage(inviteLink: inviteLink, shareGroupId: shareGroupId),
  );
}

Page<T> buildPlatformPage<T>({required BuildContext context, required GoRouterState state, required Widget child}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return CupertinoPage<T>(key: state.pageKey, child: child);
  }
  return MaterialPage<T>(key: state.pageKey, child: child);
}

@TypedGoRoute<SplashRoute>(path: SplashRoute.path)
@immutable
class SplashRoute extends GoRouteData with $SplashRoute implements RouteModel {
  const SplashRoute();
  static const path = '/splash';
  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) =>
      buildPlatformPage(context: context, state: state, child: const SplashPage());
}

@TypedStatefulShellRoute<MainShellRoute>(
  branches: [
    TypedStatefulShellBranch<HomeBranch>(
      routes: [
        TypedGoRoute<HomeRoute>(
          path: HomeRoute.path,
          routes: [
            TypedGoRoute<CreateGroupRoute>(path: 'new'),
            TypedGoRoute<JoinGroupRoute>(path: 'join'),
            TypedGoRoute<GroupCreatedRoute>(path: 'created/:groupId'),
            TypedGoRoute<GroupDetailsRoute>(
              path: 'groups/:groupId',
              routes: [
                TypedGoRoute<AddExpenseRoute>(path: 'expenses/new'),
                TypedGoRoute<EditGroupRoute>(path: 'edit'),
                TypedGoRoute<GroupInsightsRoute>(path: 'insights'),
                TypedGoRoute<GroupShareRoute>(path: 'share'),
              ],
            ),
          ],
        ),
      ],
    ),
    TypedStatefulShellBranch<ProfileBranch>(routes: [TypedGoRoute<ProfileRoute>(path: ProfileRoute.path)]),
  ],
)
class MainShellRoute extends StatefulShellRouteData {
  const MainShellRoute();

  @override
  Widget builder(BuildContext context, GoRouterState state, StatefulNavigationShell navigationShell) =>
      MainShellPage(navigationShell: navigationShell);
}

class HomeBranch extends StatefulShellBranchData {
  const HomeBranch();
  static final GlobalKey<NavigatorState> $navigatorKey = GoRouterConfig.homeNavigatorKey;
}

class ProfileBranch extends StatefulShellBranchData {
  const ProfileBranch();
  static final GlobalKey<NavigatorState> $navigatorKey = GoRouterConfig.profileNavigatorKey;
}

@immutable
class HomeRoute extends GoRouteData with $HomeRoute implements RouteModel {
  const HomeRoute();
  static const path = '/home';
  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) =>
      buildPlatformPage(context: context, state: state, child: const HomePage());
}

@immutable
class CreateGroupRoute extends GoRouteData with $CreateGroupRoute implements RouteModel {
  const CreateGroupRoute();
  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) =>
      buildPlatformPage(context: context, state: state, child: const CreateGroupPage());
}

@immutable
class GroupCreatedRoute extends GoRouteData with $GroupCreatedRoute implements RouteModel {
  const GroupCreatedRoute({required this.groupId});
  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;
  final int groupId;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: GroupCreatedPage(groupId: groupId),
  );
}

@immutable
class GroupDetailsRoute extends GoRouteData with $GroupDetailsRoute implements RouteModel {
  const GroupDetailsRoute({required this.groupId});
  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;
  final int groupId;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: GroupDetailsPage(groupId: groupId),
  );
}

@immutable
class AddExpenseRoute extends GoRouteData with $AddExpenseRoute implements RouteModel {
  const AddExpenseRoute({required this.groupId});
  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;
  final int groupId;

  @override
  Page<bool> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: AddExpensePage(groupId: groupId),
  );
}

@immutable
class EditGroupRoute extends GoRouteData with $EditGroupRoute implements RouteModel {
  const EditGroupRoute({required this.groupId});

  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;
  final int groupId;

  @override
  Page<bool> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: EditGroupPage(groupId: groupId),
  );
}

@immutable
class GroupInsightsRoute extends GoRouteData with $GroupInsightsRoute implements RouteModel {
  const GroupInsightsRoute({required this.groupId});

  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;
  final int groupId;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: GroupInsightsPage(groupId: groupId),
  );
}

@immutable
class GroupShareRoute extends GoRouteData with $GroupShareRoute implements RouteModel {
  const GroupShareRoute({required this.groupId});
  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;
  final int groupId;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: GroupSharePage(groupId: groupId),
  );
}

@immutable
class JoinGroupRoute extends GoRouteData with $JoinGroupRoute implements RouteModel {
  const JoinGroupRoute({this.link});
  final String? link;

  static final GlobalKey<NavigatorState> $parentNavigatorKey = GoRouterConfig.rootNavigatorKey;

  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) => buildPlatformPage(
    context: context,
    state: state,
    child: JoinGroupPage(link: link),
  );
}

@immutable
class ProfileRoute extends GoRouteData with $ProfileRoute implements RouteModel {
  const ProfileRoute();
  static const path = '/profile';
  @override
  Page<void> buildPage(BuildContext context, GoRouterState state) =>
      buildPlatformPage(context: context, state: state, child: const ProfilePage());
}
