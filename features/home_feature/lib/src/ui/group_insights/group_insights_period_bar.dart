import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';
import 'package:ui_kit/ui_kit.dart';

class GroupInsightsPeriodBar extends StatelessWidget {
  const GroupInsightsPeriodBar({required this.period, required this.onSelectMode, required this.onMove, super.key});

  final GroupInsightsPeriod period;
  final ValueChanged<InsightsPeriodMode> onSelectMode;
  final ValueChanged<int> onMove;

  String _periodLabel(BuildContext context) {
    final first = period.start;
    final last = period.end;
    if (first == null || last == null) return LocaleKeys.groupInsightsAllTime.tr(context: context);

    final locale = context.locale.toString();
    if (period.mode == InsightsPeriodMode.month) {
      final format = DateFormat.yMMMM(locale);
      return format.format(first);
    }

    if (period.mode == InsightsPeriodMode.year) {
      final format = DateFormat.y(locale);
      return format.format(first);
    }

    final format = DateFormat.yMMMd(locale);
    final startDate = format.format(first);
    final endDate = format.format(last);

    return '$startDate – $endDate';
  }

  @override
  Widget build(BuildContext context) {
    final selected = <InsightsPeriodMode>{};

    if (period.mode != InsightsPeriodMode.custom) {
      selected.add(period.mode);
    }

    final label = _periodLabel(context);

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<InsightsPeriodMode>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(
                value: InsightsPeriodMode.month,
                label: Text(LocaleKeys.groupInsightsMonth.tr(context: context)),
              ),
              ButtonSegment(
                value: InsightsPeriodMode.year,
                label: Text(LocaleKeys.groupInsightsYear.tr(context: context)),
              ),
              ButtonSegment(
                value: InsightsPeriodMode.all,
                label: Text(LocaleKeys.groupInsightsAll.tr(context: context)),
              ),
            ],
            selected: selected,
            onSelectionChanged: (selection) {
              if (selection.isEmpty) return;
              onSelectMode(selection.single);
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (period.canNavigate)
              IconButton(
                tooltip: LocaleKeys.groupInsightsPrevious.tr(context: context),
                onPressed: () => onMove(-1),
                icon: const Icon(Icons.chevron_left),
              ),
            Expanded(
              child: Semantics(
                identifier: 'insights_period',
                child: Text(label, textAlign: TextAlign.center, style: context.texts.title),
              ),
            ),
            if (period.canNavigate)
              IconButton(
                tooltip: LocaleKeys.groupInsightsNext.tr(context: context),
                onPressed: () => onMove(1),
                icon: const Icon(Icons.chevron_right),
              ),
          ],
        ),
      ],
    );
  }
}
