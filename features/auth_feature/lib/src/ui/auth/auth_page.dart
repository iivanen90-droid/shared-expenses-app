import 'package:auth_feature/src/ui/auth/auth_cubit.dart';
import 'package:auth_feature/src/ui/auth/auth_state.dart';
import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:router/router.dart';
import 'package:ui_kit/ui_kit.dart';

class AuthPage extends StatelessWidget {
  const AuthPage({this.inviteLink, this.shareGroupId, super.key});

  final String? inviteLink;
  final int? shareGroupId;

  @override
  Widget build(BuildContext context) => BlocProvider<AuthCubit>(
    create: (_) => DependencyProvider.get<AuthCubit>()..initialize(),
    child: _AuthView(inviteLink: inviteLink, shareGroupId: shareGroupId),
  );
}

class _AuthView extends StatelessWidget {
  const _AuthView({this.inviteLink, this.shareGroupId});
  final String? inviteLink;
  final int? shareGroupId;

  bool get hasReturnDestination => inviteLink != null || shareGroupId != null;

  void _continue(BuildContext context) {
    final invitation = inviteLink;
    if (invitation != null) {
      context.goTo(JoinGroupRoute(link: invitation));
      return;
    }
    final groupId = shareGroupId;
    if (groupId != null) {
      context.goTo(GroupShareRoute(groupId: groupId));
      return;
    }
    context.goTo(const HomeRoute());
  }

  String _messageKey(AuthState state) => switch (state.status) {
    AuthStatus.loading => LocaleKeys.authWaiting,
    AuthStatus.cancelling => LocaleKeys.authCancelling,
    AuthStatus.authenticated => LocaleKeys.authSignedIn,
    AuthStatus.error => switch (state.failure) {
      AuthenticationFailureKind.configuration => LocaleKeys.authNotConfigured,
      AuthenticationFailureKind.storage => LocaleKeys.authStorageFailed,
      _ => LocaleKeys.authFailed,
    },
    AuthStatus.initial => switch (state.failure) {
      AuthenticationFailureKind.cancelled => LocaleKeys.authCancelled,
      _ =>
        state.session == AuthenticationStatus.unconfigured ? LocaleKeys.authNotConfigured : LocaleKeys.authDescription,
    },
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(LocaleKeys.authTitle.tr(context: context)),
      leading: hasReturnDestination ? CloseButton(onPressed: () => _continue(context)) : null,
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: BlocConsumer<AuthCubit, AuthState>(
              listenWhen: (previous, current) =>
                  previous.status != current.status && current.status == AuthStatus.authenticated,
              listener: (context, _) => _continue(context),
              builder: (context, state) {
                final cubit = context.read<AuthCubit>();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _messageKey(state).tr(context: context),
                        style: context.texts.body,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (state.isBusy) const Center(child: CircularProgressIndicator()),
                    if (state.session == AuthenticationStatus.signedOut) ...[
                      Semantics(
                        identifier: 'auth_google',
                        child: FilledButton(
                          onPressed: state.canSignIn ? () => cubit.signIn(source: AuthSource.google) : null,
                          child: Text(LocaleKeys.authGoogle.tr(context: context)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Semantics(
                        identifier: 'auth_github',
                        child: OutlinedButton(
                          onPressed: state.canSignIn ? () => cubit.signIn(source: AuthSource.github) : null,
                          child: Text(LocaleKeys.authGitHub.tr(context: context)),
                        ),
                      ),
                    ],
                    if (state.status == AuthStatus.loading)
                      TextButton(
                        onPressed: cubit.cancelSignIn,
                        child: Text(LocaleKeys.authCancel.tr(context: context)),
                      ),
                    if (state.session == AuthenticationStatus.signedIn && !state.isBusy)
                      FilledButton(
                        onPressed: () {
                          if (hasReturnDestination) {
                            _continue(context);
                          } else {
                            context.goTo(const ProfileRoute());
                          }
                        },
                        child: Text(LocaleKeys.authAccount.tr(context: context)),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
