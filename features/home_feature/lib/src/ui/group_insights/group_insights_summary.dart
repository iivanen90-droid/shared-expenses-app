import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_insights.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_label.dart';
import 'package:home_feature/src/ui/group/expense_amount_format.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_chart.dart';
import 'package:ui_kit/ui_kit.dart';

class GroupInsightsSummary extends StatelessWidget {
  const GroupInsightsSummary({required this.summary, super.key});

  final GroupInsights summary;

  Color _categoryColor(ThemeData theme, ExpenseCategory? category) {
    if (category == null) return theme.colorScheme.onSurfaceVariant;

    final hue = (category.id * 137.508) % 360;
    final isDark = theme.brightness == Brightness.dark;
    final lightness = isDark ? 0.62 : 0.42;

    final hslColor = HSLColor.fromAHSL(1, hue, 0.65, lightness);
    return hslColor.toColor();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = context.locale.toString();
    final total = formatExpenseAmount(summary.total, summary.currencyCode, locale);
    final colors = <Color>[];

    for (final item in summary.categories) {
      final color = _categoryColor(theme, item.category);
      colors.add(color);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(LocaleKeys.groupInsightsTotal.tr(context: context)),
                Semantics(
                  identifier: 'insights_total',
                  child: Text(total, style: context.texts.heading, textAlign: TextAlign.center),
                ),
                if (summary.total > 0) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: GroupInsightsChart(summary: summary, colors: colors),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final (index, item) in summary.categories.indexed)
          _CategoryRow(total: item, color: colors[index], currencyCode: summary.currencyCode),
      ],
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.total, required this.color, required this.currencyCode});

  final GroupCategoryTotal total;
  final Color color;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final category = total.category;
    final categoryName = category?.displayName(context);
    final name = categoryName ?? LocaleKeys.expenseCategoryNone.tr(context: context);

    final emoji = category?.emoji ?? uncategorizedExpenseEmoji;

    final locale = context.locale.toString();
    final amount = formatExpenseAmount(total.amount, currencyCode, locale);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 10),
          ExcludeSemantics(child: Text(emoji)),
          const SizedBox(width: 8),
          Expanded(child: Text(name)),
          const SizedBox(width: 12),
          Flexible(child: Text(amount, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}
