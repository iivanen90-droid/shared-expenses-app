import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/ui/group_share/sharing_failure_message.dart';
import 'package:home_feature/src/ui/join_group/join_group_cubit.dart';
import 'package:home_feature/src/ui/join_group/join_group_state.dart';
import 'package:router/router.dart';
import 'package:ui_kit/ui_kit.dart';

class JoinGroupPage extends StatelessWidget {
  const JoinGroupPage({this.link, super.key});

  final String? link;

  @override
  Widget build(BuildContext context) => BlocProvider<JoinGroupCubit>(
    key: ValueKey(link),
    create: (_) {
      final cubit = DependencyProvider.get<JoinGroupCubit>();
      final initialLink = link;
      if (initialLink != null) cubit.updateInviteLink(initialLink);
      return cubit;
    },
    child: _JoinGroupView(initialLink: link ?? ''),
  );
}

class _JoinGroupView extends StatelessWidget {
  const _JoinGroupView({required this.initialLink});

  final String initialLink;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: CloseButton(
        onPressed: () {
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            context.goTo(const HomeRoute());
          }
        },
      ),
    ),
    body: SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: BlocConsumer<JoinGroupCubit, JoinGroupState>(
            listenWhen: (previous, current) => previous.status != current.status,
            listener: (context, state) {
              if (state.status == JoinGroupStatus.signInRequired) {
                context.goTo(AuthRoute(inviteLink: state.link));
              }
              final groupId = state.groupId;
              if (state.status == JoinGroupStatus.joined && groupId != null) {
                context.goTo(GroupDetailsRoute(groupId: groupId));
              }
            },
            builder: (context, state) {
              final cubit = context.read<JoinGroupCubit>();
              final preview = state.preview;
              final failure = state.failure;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.link_rounded, color: context.colors.primary, size: 44),
                    const SizedBox(height: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        LocaleKeys.joinGroupTitle.tr(context: context),
                        style: context.texts.heading,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(LocaleKeys.joinGroupInstructions.tr(context: context), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    TextFormField(
                      initialValue: initialLink,
                      enabled: !state.isBusy,
                      onChanged: cubit.updateInviteLink,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: LocaleKeys.joinGroupLinkHint.tr(context: context),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: state.canSubmit
                          ? () {
                              FocusScope.of(context).unfocus();
                              cubit.submit();
                            }
                          : null,
                      child: Text(LocaleKeys.joinGroupAction.tr(context: context)),
                    ),
                    if (state.isBusy) const Center(child: CircularProgressIndicator()),
                    if (failure != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          sharingFailureMessage(failure).tr(context: context),
                          style: TextStyle(color: context.colors.error),
                        ),
                      ),
                    if (preview != null) ...[
                      const SizedBox(height: 16),
                      Text('${preview.emoji} ${preview.name}', style: context.texts.heading),
                      if (preview.participantName != null && !preview.alreadyMember)
                        Text(
                          LocaleKeys.inviteConfirmParticipant.tr(
                            context: context,
                            args: [preview.participantName ?? ''],
                          ),
                        ),
                      if (preview.needsName)
                        TextFormField(
                          initialValue: state.name,
                          enabled: !state.isBusy,
                          onChanged: cubit.updateName,
                          decoration: InputDecoration(labelText: LocaleKeys.inviteYourName.tr(context: context)),
                        ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: state.canConfirm ? cubit.confirm : null,
                        child: Text(
                          (preview.alreadyMember ? LocaleKeys.inviteOpenGroup : LocaleKeys.inviteConfirmJoin).tr(
                            context: context,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
