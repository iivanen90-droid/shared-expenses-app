import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/ui/create_group/group_emoji_picker.dart';
import 'package:home_feature/src/ui/edit_group/edit_group_cubit.dart';
import 'package:home_feature/src/ui/edit_group/edit_group_state.dart';
import 'package:ui_kit/ui_kit.dart';

class EditGroupPage extends StatelessWidget {
  const EditGroupPage({required this.groupId, super.key});

  final int groupId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = DependencyProvider.get<EditGroupCubit>();
        cubit.initialize(groupId);
        return cubit;
      },
      child: BlocConsumer<EditGroupCubit, EditGroupState>(
        listenWhen: (previous, current) => previous.status != current.status,
        listener: (context, state) {
          if (state.status == EditGroupStatus.saved) {
            Navigator.of(context).pop(true);
          }
        },
        builder: (context, state) {
          final saving = state.status == EditGroupStatus.saving;
          VoidCallback? closeAction;

          if (!saving) {
            final navigator = Navigator.of(context);
            closeAction = navigator.maybePop;
          }

          return PopScope<bool>(
            canPop: !saving,
            child: Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: closeAction,
                ),
                title: Text(LocaleKeys.editGroupTitle.tr(context: context)),
              ),
              body: SafeArea(
                child: switch (state.status) {
                  EditGroupStatus.loading => const Center(child: CircularProgressIndicator()),
                  EditGroupStatus.unavailable => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(LocaleKeys.editGroupLoadFailed.tr(context: context)),
                        TextButton(
                          onPressed: () => context.read<EditGroupCubit>().initialize(groupId),
                          child: Text(LocaleKeys.retry.tr(context: context)),
                        ),
                      ],
                    ),
                  ),
                  _ => _EditGroupForm(state: state),
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EditGroupForm extends StatelessWidget {
  const _EditGroupForm({required this.state});

  final EditGroupState state;

  Future<void> _selectEmoji(BuildContext context, EditGroupCubit cubit) async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const GroupEmojiPicker(),
    );
    if (!context.mounted) return;
    if (emoji == null) return;
    cubit.selectEmoji(emoji);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EditGroupCubit>();
    final canEdit = state.canEdit;
    final nameMissing = state.showFieldErrors && state.name.trim().isEmpty;
    final adminMissing = state.showFieldErrors && state.adminMissing;
    final saveFailure = state.saveFailure;

    VoidCallback? selectEmojiAction;
    if (canEdit) {
      selectEmojiAction = () => _selectEmoji(context, cubit);
    }

    String? groupNameError;
    if (nameMissing) {
      groupNameError = LocaleKeys.groupNameRequired.tr(context: context);
    }

    String? saveErrorKey;
    if (saveFailure != null) {
      saveErrorKey = _failureKey(saveFailure);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconButton.filledTonal(
              tooltip: LocaleKeys.groupEmoji.tr(context: context),
              onPressed: selectEmojiAction,
              icon: Text(state.emoji),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                identifier: 'edit_group_name',
                child: TextFormField(
                  initialValue: state.name,
                  enabled: canEdit,
                  onChanged: cubit.changeName,
                  decoration: InputDecoration(
                    labelText: LocaleKeys.groupName.tr(context: context),
                    errorText: groupNameError,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(LocaleKeys.editGroupOptions.tr(context: context), style: context.texts.title),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(LocaleKeys.groupCurrency.tr(context: context)),
          trailing: Text(state.group?.currencyCode ?? ''),
        ),
        const SizedBox(height: 16),
        Text(LocaleKeys.groupParticipants.tr(context: context), style: context.texts.title),
        if (state.shouldShowAdminPrompt) Text(LocaleKeys.editGroupChooseMe.tr(context: context)),
        for (final (index, participant) in state.participants.indexed)
          _EditParticipantRow(key: ValueKey(participant.id), index: index, state: state, participant: participant),
        if (adminMissing) const _EditGroupError(messageKey: LocaleKeys.editGroupMeRequired),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: canEdit ? cubit.addParticipant : null,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(LocaleKeys.groupAddParticipant.tr(context: context)),
          ),
        ),
        if (saveErrorKey != null) _EditGroupError(messageKey: saveErrorKey),
        const SizedBox(height: 16),
        Semantics(
          identifier: 'edit_group_save',
          child: FilledButton(
            onPressed: canEdit ? cubit.save : null,
            child: Text(LocaleKeys.editGroupSave.tr(context: context)),
          ),
        ),
      ],
    );
  }
}

class _EditParticipantRow extends StatelessWidget {
  const _EditParticipantRow({required this.index, required this.state, required this.participant, super.key});

  final int index;
  final EditGroupState state;
  final EditParticipant participant;

  void _remove(BuildContext context, EditGroupCubit cubit) {
    final failure = cubit.removeParticipant(participant);
    if (failure == null) return;

    final String key;

    if (failure == GroupEditFailure.unavailable) {
      key = LocaleKeys.editGroupHistoryUnavailable;
    } else {
      key = _failureKey(failure);
    }
    final message = key.tr(context: context);
    final snackBar = SnackBar(content: Text(message));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(snackBar);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EditGroupCubit>();
    final own = state.isSelectedAdmin(participant);
    final protected = state.isProtected(participant);
    final showAdminChoice = state.shouldShowAdminChoice(participant);
    final nameMissing = state.showFieldErrors && participant.name.trim().isEmpty;
    final canEdit = state.canEdit;

    ValueChanged<String>? renameAction;

    if (!protected) {
      renameAction = (name) {
        cubit.renameParticipant(participant, name);
      };
    }

    String? participantNameError;
    if (nameMissing) {
      participantNameError = LocaleKeys.groupParticipantRequired.tr(context: context);
    }

    VoidCallback? removeAction;
    VoidCallback? selectAdminAction;

    if (canEdit) {
      removeAction = () => _remove(context, cubit);
      selectAdminAction = () => cubit.selectAdmin(participant.id);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  identifier: 'edit_group_participant_$index',
                  child: TextFormField(
                    initialValue: participant.name,
                    enabled: canEdit,
                    readOnly: protected,
                    onChanged: renameAction,
                    decoration: InputDecoration(
                      labelText: LocaleKeys.groupParticipantName.tr(context: context),
                      errorText: participantNameError,
                    ),
                  ),
                ),
              ),
              if (own)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Chip(label: Text(LocaleKeys.editGroupMe.tr(context: context))),
                ),
              if (!protected)
                Semantics(
                  identifier: 'edit_group_remove_$index',
                  child: IconButton(
                    tooltip: LocaleKeys.editGroupRemoveParticipant.tr(context: context),
                    onPressed: removeAction,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ),
            ],
          ),
          if (showAdminChoice)
            Semantics(
              identifier: 'edit_group_select_me_$index',
              child: TextButton(
                onPressed: selectAdminAction,
                child: Text(LocaleKeys.editGroupMarkAsMe.tr(context: context)),
              ),
            ),
        ],
      ),
    );
  }
}

class _EditGroupError extends StatelessWidget {
  const _EditGroupError({required this.messageKey});

  final String messageKey;

  @override
  Widget build(BuildContext context) {
    return Text(
      messageKey.tr(context: context),
      style: TextStyle(color: context.colors.error),
    );
  }
}

String _failureKey(GroupEditFailure failure) => switch (failure) {
  GroupEditFailure.unavailable => LocaleKeys.editGroupSaveFailed,
  GroupEditFailure.conflict => LocaleKeys.editGroupConflict,
  GroupEditFailure.invalid => LocaleKeys.editGroupSaveFailed,
  GroupEditFailure.ownParticipant => LocaleKeys.editGroupOwnParticipant,
  GroupEditFailure.participantHasHistory => LocaleKeys.editGroupHasHistory,
};
