import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/ui/group/group_details_content.dart';
import 'package:home_feature/src/ui/group/group_details_cubit.dart';
import 'package:home_feature/src/ui/group/group_details_state.dart';
import 'package:router/router.dart';

class GroupDetailsPage extends StatelessWidget {
  const GroupDetailsPage({required this.groupId, super.key});

  final int groupId;

  @override
  Widget build(BuildContext context) => BlocProvider<GroupDetailsCubit>(
    key: ValueKey(groupId),
    create: (_) => DependencyProvider.get<GroupDetailsCubit>()..initialize(groupId),
    child: BlocBuilder<GroupDetailsCubit, GroupDetailsState>(
      builder: (context, state) {
        final group = state.group;
        if (state.status == GroupDetailsStatus.ready && group != null) {
          final cubit = context.read<GroupDetailsCubit>();
          final canRefresh = group.isShared || group.sharingPending;
          return GroupDetailsContent(
            group: group,
            expenses: state.expenses,
            balances: state.balances,
            currentParticipant: state.currentParticipant,
            savingParticipant: state.savingParticipant,
            onSelectParticipant: cubit.selectParticipant,
            onRetryExpenses: state.expensesFailed ? cubit.refreshExpenses : null,
            onEdit: () async {
              final saved = await context.pushTo<bool>(EditGroupRoute(groupId: group.id));
              if (!context.mounted) return;
              if (saved != true) return;

              await cubit.initialize(group.id);
            },
            onShare: () async {
              await context.pushTo<void>(GroupShareRoute(groupId: group.id));
              if (!context.mounted) return;
              await cubit.initialize(group.id);
            },
            onRefresh: canRefresh ? () => cubit.initialize(group.id) : null,
            onInsights: () {
              final route = GroupInsightsRoute(groupId: group.id);
              context.pushTo<void>(route);
            },
            onAddExpense: () async {
              final added = await context.pushTo<bool>(AddExpenseRoute(groupId: group.id)) ?? false;
              if (!context.mounted) return false;
              // Category removal can change expenses even if the form was cancelled.
              await cubit.refreshExpenses();
              return added;
            },
          );
        }
        return Scaffold(
          appBar: AppBar(title: Text(LocaleKeys.groupDetailsTitle.tr(context: context))),
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: switch (state.status) {
                  GroupDetailsStatus.loading => const CircularProgressIndicator(),
                  GroupDetailsStatus.missing ||
                  GroupDetailsStatus.ready => Text(LocaleKeys.groupMissing.tr(context: context)),
                  GroupDetailsStatus.failed => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(LocaleKeys.groupLoadFailed.tr(context: context)),
                      TextButton(
                        onPressed: () => context.read<GroupDetailsCubit>().initialize(groupId),
                        child: Text(LocaleKeys.retry.tr(context: context)),
                      ),
                    ],
                  ),
                },
              ),
            ),
          ),
        );
      },
    ),
  );
}
