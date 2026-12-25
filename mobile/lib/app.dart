import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:core/core.dart';
import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:router/router.dart';
import 'package:ui_kit/ui_kit.dart';

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final _router = GoRouterConfig.config;
  final _theme = AppTheme.main();
  StreamSubscription<Uri>? _inviteSubscription;
  Uri? _pendingInvitation;

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_openPendingInvitation);
    _router.routeInformationProvider.addListener(_openPendingInvitation);
    final links = DependencyProvider.getOrNull<GroupInviteLink>();
    if (links?.configuration.isValid == true) {
      unawaited(_listenForInvitations());
    }
  }

  Future<void> _listenForInvitations() async {
    try {
      final links = AppLinks();
      _inviteSubscription = links.uriLinkStream.listen(_receiveInvitation, onError: (Object _) {});
      final initialLink = await links.getInitialLink();
      if (initialLink != null) _receiveInvitation(initialLink);
    } on Object {
      // Link services are optional on platforms without a native implementation.
    }
  }

  void _receiveInvitation(Uri uri) {
    if (!mounted) return;

    final links = DependencyProvider.getOrNull<GroupInviteLink>();
    final incomingLink = uri.toString();
    final token = links?.parse(incomingLink);
    if (token == null) return;

    final current = _router.routeInformationProvider.value.uri;
    final parameters = current.queryParameters;
    final joinLink = parameters['link'];
    final authLink = parameters['invite-link'];

    if (joinLink == incomingLink) return;
    if (authLink == incomingLink) return;
    if (_pendingInvitation == uri) return;
    _pendingInvitation = uri;
    _openPendingInvitation();
  }

  void _openPendingInvitation() {
    final invitation = _pendingInvitation;
    if (!mounted || invitation == null) return;
    if (_router.routeInformationProvider.value.uri.path == SplashRoute.path) return;
    _pendingInvitation = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = JoinGroupRoute(link: invitation.toString());
      _router.go(route.location);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _inviteSubscription?.cancel();
    _router.routerDelegate.removeListener(_openPendingInvitation);
    _router.routeInformationProvider.removeListener(_openPendingInvitation);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppThemeProvider(
    theme: _theme,
    child: MaterialApp.router(
      onGenerateTitle: (_) => LocaleKeys.appTitle.tr(),
      debugShowCheckedModeBanner: false,
      theme: _theme.material,
      routerConfig: _router,
      localizationsDelegates: context.appLocalizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
    ),
  );
}
