import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/ui/group_share/group_share_cubit.dart';
import 'package:home_feature/src/ui/group_share/group_share_state.dart';
import 'package:home_feature/src/ui/group_share/sharing_failure_message.dart';
import 'package:router/router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ui_kit/ui_kit.dart';

class GroupSharePage extends StatelessWidget {
  const GroupSharePage({required this.groupId, super.key});

  final int groupId;

  @override
  Widget build(BuildContext context) => BlocProvider<GroupShareCubit>(
    create: (_) => DependencyProvider.get<GroupShareCubit>()..initialize(groupId),
    child: _GroupShareView(groupId: groupId),
  );
}

class _GroupShareView extends StatefulWidget {
  const _GroupShareView({required this.groupId});

  final int groupId;

  @override
  State<_GroupShareView> createState() => _GroupShareViewState();
}

class _GroupShareViewState extends State<_GroupShareView> {
  static const _newParticipant = -1;
  int _targetKey = _newParticipant;

  void _selectTarget(int? key) {
    setState(() {
      _targetKey = key ?? _newParticipant;
    });
  }

  String _expirationText(GroupInvitation invitation) {
    final locale = context.locale.toString();
    final formatter = DateFormat.yMMMd(locale).add_jm();
    final localTime = invitation.expiresAt.toLocal();
    final expiration = formatter.format(localTime);

    return LocaleKeys.inviteExpires.tr(context: context, args: [expiration]);
  }

  Future<void> _copy(GroupInvitation invitation) async {
    final cubit = context.read<GroupShareCubit>();
    if (!cubit.canShare(invitation)) return;
    try {
      final link = invitation.link.toString();
      final data = ClipboardData(text: link);
      await Clipboard.setData(data);
      if (!mounted) return;
      _message(LocaleKeys.inviteCopied);
    } on Object {
      if (mounted) _message(LocaleKeys.inviteShareFailed);
    }
  }

  void _message(String key) {
    final message = key.tr(context: context);
    final messenger = ScaffoldMessenger.of(context);
    final snackBar = SnackBar(content: Text(message));
    messenger.showSnackBar(snackBar);
  }

  Future<void> _share(BuildContext buttonContext, GroupInvitation invitation) async {
    final cubit = context.read<GroupShareCubit>();
    if (!cubit.canShare(invitation)) return;
    try {
      final renderObject = buttonContext.findRenderObject();
      Rect? origin;
      if (renderObject is RenderBox) {
        final position = renderObject.localToGlobal(Offset.zero);
        origin = position & renderObject.size;
      }
      final link = invitation.link.toString();
      final params = ShareParams(text: link, sharePositionOrigin: origin);
      await SharePlus.instance.share(params);
    } on Object {
      if (mounted) _message(LocaleKeys.inviteShareFailed);
    }
  }

  List<DropdownMenuItem<int>> _targets(HomeGroup group, BuildContext context) {
    final items = <DropdownMenuItem<int>>[
      DropdownMenuItem<int>(
        value: _newParticipant,
        child: Text(LocaleKeys.inviteNewParticipant.tr(context: context)),
      ),
    ];

    for (final (index, name) in group.participants.indexed) {
      final participantKey = group.participantKeyAt(index);
      if (participantKey == group.adminParticipantKey) continue;

      final label = '$name (${index + 1})';
      items.add(DropdownMenuItem<int>(value: participantKey, child: Text(label)));
    }

    return items;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(LocaleKeys.groupActionShare.tr(context: context))),
    body: SafeArea(
      child: BlocBuilder<GroupShareCubit, GroupShareState>(
        builder: (context, state) {
          final cubit = context.read<GroupShareCubit>();
          final group = state.group;
          if (group == null && state.isBusy) return const Center(child: CircularProgressIndicator());
          if (group == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(LocaleKeys.inviteStorageFailed.tr(context: context)),
                  TextButton(
                    onPressed: () => cubit.initialize(widget.groupId),
                    child: Text(LocaleKeys.retry.tr(context: context)),
                  ),
                ],
              ),
            );
          }
          if (!cubit.isSignedIn) {
            return Center(
              child: FilledButton(
                onPressed: () => context.goTo(AuthRoute(shareGroupId: group.id)),
                child: Text(LocaleKeys.inviteSignIn.tr(context: context)),
              ),
            );
          }
          if (group.isShared && !group.sharedAdmin) {
            return Center(child: Text(LocaleKeys.inviteAdminOnly.tr(context: context)));
          }
          final invitation = state.invitation;
          final failure = state.failure;
          final targets = _targets(group, context);
          final targetExists = targets.any((item) => item.value == _targetKey);
          final selected = targetExists ? _targetKey : _newParticipant;
          final targetKey = selected < 0 ? null : selected;

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('${group.emoji} ${group.name}', style: context.texts.title),
              const SizedBox(height: 12),
              Text(LocaleKeys.inviteInstructions.tr(context: context)),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                key: ValueKey(group.sharedRevision),
                initialValue: selected,
                isExpanded: true,
                decoration: InputDecoration(labelText: LocaleKeys.inviteParticipant.tr(context: context)),
                items: targets,
                onChanged: state.isBusy ? null : _selectTarget,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: state.isBusy ? null : () => cubit.createInvitation(targetKey),
                child: Text(LocaleKeys.inviteCreate.tr(context: context)),
              ),
              if (state.isBusy) const Center(child: CircularProgressIndicator()),
              if (failure != null)
                Text(
                  sharingFailureMessage(failure).tr(context: context),
                  style: TextStyle(color: context.colors.error),
                ),
              if (invitation != null) ...[
                const SizedBox(height: 16),
                SelectableText(invitation.link.toString()),
                Text(_expirationText(invitation)),
                OutlinedButton(
                  onPressed: state.isBusy ? null : () => _copy(invitation),
                  child: Text(LocaleKeys.inviteCopy.tr(context: context)),
                ),
                Builder(
                  builder: (buttonContext) => OutlinedButton.icon(
                    onPressed: state.isBusy ? null : () => _share(buttonContext, invitation),
                    icon: const Icon(Icons.share_outlined),
                    label: Text(LocaleKeys.groupActionShare.tr(context: context)),
                  ),
                ),
              ],
              if (state.showRevokeButton)
                TextButton(
                  onPressed: state.isBusy ? null : cubit.revokeInvitations,
                  child: Text(LocaleKeys.inviteRevokeAll.tr(context: context)),
                ),
              if (state.status == GroupShareStatus.revoked) Text(LocaleKeys.inviteRevoked.tr(context: context)),
            ],
          );
        },
      ),
    ),
  );
}
