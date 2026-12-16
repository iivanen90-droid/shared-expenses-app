import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/group_balances.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/ui/group/expense_amount_format.dart';

class GroupBalancesTab extends StatelessWidget {
  const GroupBalancesTab({
    required this.group,
    required this.balances,
    required this.currentParticipant,
    required this.savingParticipant,
    required this.onSelectParticipant,
    required this.onRetry,
    super.key,
  });

  final HomeGroup group;
  final GroupBalances? balances;
  final int? currentParticipant;
  final bool savingParticipant;
  final Future<bool> Function(int) onSelectParticipant;
  final VoidCallback? onRetry;

  String _amount(BuildContext context, int amount) =>
      formatExpenseAmount(amount, group.currencyCode, context.locale.toString());

  String _summary(BuildContext context, GroupBalances balances) {
    if (balances.settlements.isEmpty) return LocaleKeys.groupBalancesSettled.tr(context: context);
    final participant = currentParticipant;
    if (participant == null) return LocaleKeys.groupBalancesViewTransfers.tr(context: context);

    final net = balances.netAmounts[participant];
    if (net == 0) return LocaleKeys.groupBalancesPersonalSettled.tr(context: context);
    final messageKey = net > 0 ? LocaleKeys.groupBalancesOwed : LocaleKeys.groupBalancesOwe;
    final amount = _amount(context, net.abs());
    return messageKey.tr(context: context, args: [amount]);
  }

  List<String> _participantLabels() {
    final countsByName = <String, int>{};
    for (final name in group.participants) {
      final count = countsByName[name] ?? 0;
      countsByName[name] = count + 1;
    }

    final labels = <String>[];
    for (final (index, name) in group.participants.indexed) {
      final isUniqueName = countsByName[name] == 1;
      labels.add(isUniqueName ? name : '$name (${index + 1})');
    }
    return labels;
  }

  Future<void> _chooseParticipant(BuildContext context, List<String> labels) async {
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(LocaleKeys.groupBalancesChooseSelf.tr(context: dialogContext)),
        children: [
          for (final (index, name) in labels.indexed)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(dialogContext, index);
              },
              child: Text(name),
            ),
        ],
      ),
    );
    if (!context.mounted || selected == null) return;
    final saved = await onSelectParticipant(selected);
    if (!context.mounted || saved) return;

    final message = LocaleKeys.groupBalancesSelectionFailed.tr(context: context);
    final snackBar = SnackBar(content: Text(message));
    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  void _showTransfers(BuildContext context, List<GroupSettlement> settlements, List<String> labels) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _buildTransfersSheet(context, settlements, labels),
    );
  }

  Widget _buildTransfersSheet(BuildContext context, List<GroupSettlement> settlements, List<String> labels) {
    final title = LocaleKeys.groupBalancesTransfers.tr(context: context);
    final Widget content;

    if (settlements.isEmpty) {
      content = Center(child: Text(LocaleKeys.groupBalancesSettled.tr(context: context)));
    } else {
      content = ListView.builder(
        itemCount: settlements.length,
        itemBuilder: (context, index) {
          final transfer = settlements[index];
          final from = labels[transfer.fromIndex];
          final to = labels[transfer.toIndex];
          final description = LocaleKeys.groupBalancesTransfer.tr(context: context, args: [from, to]);

          final amount = _amount(context, transfer.amount);
          return ListTile(title: Text(description), subtitle: Text(amount));
        },
      );
    }

    return FractionallySizedBox(
      heightFactor: 0.65,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            ListTile(title: Text(title)),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = balances;
    final retry = onRetry;
    if (data == null || retry != null) {
      return _buildLoadFailure(context, retry);
    }

    final theme = Theme.of(context);
    final labels = _participantLabels();
    final participantActionKey = currentParticipant == null
        ? LocaleKeys.groupBalancesChooseSelf
        : LocaleKeys.groupBalancesChangeSelf;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const ExcludeSemantics(child: Text('🤑', style: TextStyle(fontSize: 28))),
            title: Text(_summary(context, data)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showTransfers(context, data.settlements, labels),
          ),
        ),
        if (labels.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: savingParticipant ? null : () => _chooseParticipant(context, labels),
              child: Text(participantActionKey.tr(context: context)),
            ),
          ),
        for (final (index, name) in labels.indexed)
          _participantRow(context, theme, index, name, data.netAmounts[index]),
      ],
    );
  }

  Widget _buildLoadFailure(BuildContext context, VoidCallback? retry) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(LocaleKeys.groupBalancesLoadFailed.tr(context: context), textAlign: TextAlign.center),
        if (retry != null)
          TextButton(
            onPressed: retry,
            child: Text(LocaleKeys.retry.tr(context: context)),
          ),
      ],
    );
  }

  Widget _participantRow(BuildContext context, ThemeData theme, int index, String name, int net) {
    final firstCharacter = name.trim().characters.firstOrNull;
    final initial = (firstCharacter ?? '?').toUpperCase();

    var sign = '';
    Color? amountColor;
    if (net > 0) {
      sign = '+';
      final isDarkTheme = theme.brightness == Brightness.dark;
      amountColor = isDarkTheme ? Colors.green.shade300 : Colors.green.shade800;
    } else if (net < 0) {
      sign = '−';
      amountColor = theme.colorScheme.error;
    }

    final amount = _amount(context, net.abs());
    final amountStyle = theme.textTheme.labelLarge?.copyWith(color: amountColor);

    Widget? subtitle;
    if (index == currentParticipant) {
      final label = LocaleKeys.groupBalancesYou.tr(context: context);
      subtitle = Text(label);
    }

    return ListTile(
      leading: CircleAvatar(child: Text(initial)),
      title: Text(name),
      subtitle: subtitle,
      trailing: Text('$sign$amount', style: amountStyle),
    );
  }
}
