import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_cubit.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_period_bar.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_state.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_summary.dart';

class GroupInsightsPage extends StatelessWidget {
  const GroupInsightsPage({required this.groupId, super.key});

  final int groupId;

  Future<void> _chooseRange(BuildContext context, GroupInsightsCubit cubit, GroupInsightsPeriod period) async {
    final now = DateTime.now();
    final start = period.start ?? DateTime(now.year, now.month);
    final end = period.end ?? DateTime(now.year, now.month + 1, 0);

    var firstYear = now.year - 100;
    var lastYear = now.year + 100;
    if (start.year < firstYear) firstYear = start.year;
    if (end.year > lastYear) lastYear = end.year;

    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(firstYear),
      lastDate: DateTime(lastYear, 12, 31),
      initialDateRange: DateTimeRange(start: start, end: end),
    );
    if (!context.mounted || selected == null) return;
    cubit.selectRange(selected.start, selected.end);
  }

  @override
  Widget build(BuildContext context) => BlocProvider<GroupInsightsCubit>(
    create: (_) {
      final cubit = DependencyProvider.get<GroupInsightsCubit>();
      cubit.initialize(groupId);
      return cubit;
    },
    child: BlocBuilder<GroupInsightsCubit, GroupInsightsState>(
      builder: (context, state) {
        final cubit = context.read<GroupInsightsCubit>();
        final canSelect =
            state.status == GroupInsightsStatus.ready || state.status == GroupInsightsStatus.invalidAmounts;
        VoidCallback? chooseRange;
        if (canSelect) {
          chooseRange = () => _chooseRange(context, cubit, state.period);
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(LocaleKeys.groupActionInsights.tr(context: context)),
            actions: [
              Semantics(
                identifier: 'insights_calendar',
                child: IconButton(
                  tooltip: LocaleKeys.groupInsightsDateRange.tr(context: context),
                  onPressed: chooseRange,
                  icon: const Icon(Icons.calendar_today_outlined),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Semantics(
              identifier: 'group_insights',
              child: _InsightsBody(state: state, groupId: groupId),
            ),
          ),
        );
      },
    ),
  );
}

class _InsightsBody extends StatelessWidget {
  const _InsightsBody({required this.state, required this.groupId});

  final GroupInsightsState state;
  final int groupId;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GroupInsightsCubit>();
    if (state.status == GroupInsightsStatus.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.status == GroupInsightsStatus.loadFailed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(LocaleKeys.groupInsightsLoadFailed.tr(context: context), textAlign: TextAlign.center),
            TextButton(
              onPressed: () => cubit.initialize(groupId),
              child: Text(LocaleKeys.retry.tr(context: context)),
            ),
          ],
        ),
      );
    }

    final summary = state.summary;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GroupInsightsPeriodBar(period: state.period, onSelectMode: cubit.selectMode, onMove: cubit.movePeriod),
        const SizedBox(height: 16),
        if (summary == null)
          const _InsightsMessage(icon: Icons.error_outline, messageKey: LocaleKeys.groupInsightsInvalidAmounts)
        else ...[
          GroupInsightsSummary(summary: summary),
          if (summary.total == 0)
            const _InsightsMessage(icon: Icons.pie_chart_outline, messageKey: LocaleKeys.groupInsightsEmpty),
        ],
      ],
    );
  }
}

class _InsightsMessage extends StatelessWidget {
  const _InsightsMessage({required this.icon, required this.messageKey});

  final IconData icon;
  final String messageKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        Icon(icon, size: 40),
        const SizedBox(height: 12),
        Text(messageKey.tr(context: context), textAlign: TextAlign.center),
      ],
    ),
  );
}
