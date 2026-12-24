// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'routes_generator.dart';

// **************************************************************************
// GoRouterGenerator
// **************************************************************************

List<RouteBase> get $appRoutes => [$authRoute, $splashRoute, $mainShellRoute];

RouteBase get $authRoute =>
    GoRouteData.$route(path: '/auth', hasOverriddenOnExit: false, factory: $AuthRoute._fromState);

mixin $AuthRoute on GoRouteData {
  static AuthRoute _fromState(GoRouterState state) => const AuthRoute();

  @override
  String get location => GoRouteData.$location('/auth');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $splashRoute =>
    GoRouteData.$route(path: '/splash', hasOverriddenOnExit: false, factory: $SplashRoute._fromState);

mixin $SplashRoute on GoRouteData {
  static SplashRoute _fromState(GoRouterState state) => const SplashRoute();

  @override
  String get location => GoRouteData.$location('/splash');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

RouteBase get $mainShellRoute => StatefulShellRouteData.$route(
  factory: $MainShellRouteExtension._fromState,
  branches: [
    StatefulShellBranchData.$branch(
      navigatorKey: HomeBranch.$navigatorKey,
      routes: [
        GoRouteData.$route(
          path: '/home',
          hasOverriddenOnExit: false,
          factory: $HomeRoute._fromState,
          routes: [
            GoRouteData.$route(
              path: 'new',
              hasOverriddenOnExit: false,
              parentNavigatorKey: CreateGroupRoute.$parentNavigatorKey,
              factory: $CreateGroupRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'join',
              hasOverriddenOnExit: false,
              parentNavigatorKey: JoinGroupRoute.$parentNavigatorKey,
              factory: $JoinGroupRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'created/:groupId',
              hasOverriddenOnExit: false,
              parentNavigatorKey: GroupCreatedRoute.$parentNavigatorKey,
              factory: $GroupCreatedRoute._fromState,
            ),
            GoRouteData.$route(
              path: 'groups/:groupId',
              hasOverriddenOnExit: false,
              parentNavigatorKey: GroupDetailsRoute.$parentNavigatorKey,
              factory: $GroupDetailsRoute._fromState,
              routes: [
                GoRouteData.$route(
                  path: 'expenses/new',
                  hasOverriddenOnExit: false,
                  parentNavigatorKey: AddExpenseRoute.$parentNavigatorKey,
                  factory: $AddExpenseRoute._fromState,
                ),
                GoRouteData.$route(
                  path: 'edit',
                  hasOverriddenOnExit: false,
                  parentNavigatorKey: EditGroupRoute.$parentNavigatorKey,
                  factory: $EditGroupRoute._fromState,
                ),
                GoRouteData.$route(
                  path: 'insights',
                  hasOverriddenOnExit: false,
                  parentNavigatorKey: GroupInsightsRoute.$parentNavigatorKey,
                  factory: $GroupInsightsRoute._fromState,
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    StatefulShellBranchData.$branch(
      navigatorKey: ProfileBranch.$navigatorKey,
      routes: [GoRouteData.$route(path: '/profile', hasOverriddenOnExit: false, factory: $ProfileRoute._fromState)],
    ),
  ],
);

extension $MainShellRouteExtension on MainShellRoute {
  static MainShellRoute _fromState(GoRouterState state) => const MainShellRoute();
}

mixin $HomeRoute on GoRouteData {
  static HomeRoute _fromState(GoRouterState state) => const HomeRoute();

  @override
  String get location => GoRouteData.$location('/home');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $CreateGroupRoute on GoRouteData {
  static CreateGroupRoute _fromState(GoRouterState state) => const CreateGroupRoute();

  @override
  String get location => GoRouteData.$location('/home/new');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $JoinGroupRoute on GoRouteData {
  static JoinGroupRoute _fromState(GoRouterState state) => const JoinGroupRoute();

  @override
  String get location => GoRouteData.$location('/home/join');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $GroupCreatedRoute on GoRouteData {
  static GroupCreatedRoute _fromState(GoRouterState state) =>
      GroupCreatedRoute(groupId: int.parse(state.pathParameters['groupId']!));

  GroupCreatedRoute get _self => this as GroupCreatedRoute;

  @override
  String get location => GoRouteData.$location('/home/created/${Uri.encodeComponent(_self.groupId.toString())}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $GroupDetailsRoute on GoRouteData {
  static GroupDetailsRoute _fromState(GoRouterState state) =>
      GroupDetailsRoute(groupId: int.parse(state.pathParameters['groupId']!));

  GroupDetailsRoute get _self => this as GroupDetailsRoute;

  @override
  String get location => GoRouteData.$location('/home/groups/${Uri.encodeComponent(_self.groupId.toString())}');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $AddExpenseRoute on GoRouteData {
  static AddExpenseRoute _fromState(GoRouterState state) =>
      AddExpenseRoute(groupId: int.parse(state.pathParameters['groupId']!));

  AddExpenseRoute get _self => this as AddExpenseRoute;

  @override
  String get location =>
      GoRouteData.$location('/home/groups/${Uri.encodeComponent(_self.groupId.toString())}/expenses/new');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $EditGroupRoute on GoRouteData {
  static EditGroupRoute _fromState(GoRouterState state) =>
      EditGroupRoute(groupId: int.parse(state.pathParameters['groupId']!));

  EditGroupRoute get _self => this as EditGroupRoute;

  @override
  String get location => GoRouteData.$location('/home/groups/${Uri.encodeComponent(_self.groupId.toString())}/edit');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $GroupInsightsRoute on GoRouteData {
  static GroupInsightsRoute _fromState(GoRouterState state) =>
      GroupInsightsRoute(groupId: int.parse(state.pathParameters['groupId']!));

  GroupInsightsRoute get _self => this as GroupInsightsRoute;

  @override
  String get location =>
      GoRouteData.$location('/home/groups/${Uri.encodeComponent(_self.groupId.toString())}/insights');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}

mixin $ProfileRoute on GoRouteData {
  static ProfileRoute _fromState(GoRouterState state) => const ProfileRoute();

  @override
  String get location => GoRouteData.$location('/profile');

  @override
  void go(BuildContext context) => context.go(location);

  @override
  Future<T?> push<T>(BuildContext context) => context.push<T>(location);

  @override
  void pushReplacement(BuildContext context) => context.pushReplacement(location);

  @override
  void replace(BuildContext context) => context.replace(location);
}
