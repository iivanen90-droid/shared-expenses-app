import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/ui/add_expense/add_expense_cubit.dart';
import 'package:home_feature/src/ui/add_expense/add_expense_state.dart';
import 'package:home_feature/src/ui/create_group/group_emoji_picker.dart';
import 'package:home_feature/src/ui/group/expense_amount_format.dart';
import 'package:ui_kit/ui_kit.dart';

class AddExpensePage extends StatelessWidget {
  const AddExpensePage({required this.groupId, super.key});

  final int groupId;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => DependencyProvider.get<AddExpenseCubit>()..initialize(groupId),
    child: BlocConsumer<AddExpenseCubit, AddExpenseState>(
      listenWhen: (before, after) => before.status != after.status && after.status == AddExpenseStatus.saved,
      listener: (context, state) => Navigator.of(context).pop(true),
      builder: (context, state) {
        final saving = state.status == AddExpenseStatus.saving;
        final group = state.group;
        return PopScope<bool>(
          canPop: !saving,
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: saving ? null : Navigator.of(context).maybePop,
              ),
              title: Text(LocaleKeys.groupAddExpense.tr(context: context)),
            ),
            body: SafeArea(
              child: switch (state.status) {
                AddExpenseStatus.loading || AddExpenseStatus.saved => const Center(child: CircularProgressIndicator()),
                AddExpenseStatus.groupUnavailable => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(LocaleKeys.groupLoadFailed.tr(context: context)),
                      TextButton(
                        onPressed: () => context.read<AddExpenseCubit>().initialize(groupId),
                        child: Text(LocaleKeys.retry.tr(context: context)),
                      ),
                    ],
                  ),
                ),
                _ => group == null ? const SizedBox.shrink() : _ExpenseForm(group: group, state: state),
              },
            ),
          ),
        );
      },
    ),
  );
}

class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({required this.group, required this.state});

  final HomeGroup group;
  final AddExpenseState state;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  late final _titleController = TextEditingController(text: widget.state.title);
  late final _amountController = TextEditingController(text: widget.state.amount);

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _chooseCategory(BuildContext context, AddExpenseCubit cubit) async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const GroupEmojiPicker(titleKey: LocaleKeys.expenseCategory),
    );
    if (context.mounted && emoji != null) cubit.chooseCategory(emoji);
  }

  Future<void> _chooseDate(BuildContext context, AddExpenseCubit cubit) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: widget.state.date,
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year + 100, 12, 31),
    );
    if (context.mounted && date != null) cubit.chooseDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddExpenseCubit>();
    final state = widget.state;
    final enabled = state.status == AddExpenseStatus.editing;
    final currency = widget.group.currencyCode;
    final digits = expenseFractionDigits(currency);
    final locale = context.locale.toString();
    final participants = widget.group.participants.asMap();
    final titleError = state.errors.contains(ExpenseField.title);
    final amountError = state.errors.contains(ExpenseField.amount);
    final payerError = state.errors.contains(ExpenseField.payer);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                identifier: 'expense_title',
                child: TextField(
                  controller: _titleController,
                  enabled: enabled,
                  onChanged: cubit.changeTitle,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: LocaleKeys.expenseTitle.tr(context: context),
                    errorText: titleError ? LocaleKeys.expenseTitleRequired.tr(context: context) : null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: LocaleKeys.expenseCategory.tr(context: context),
              onPressed: enabled ? () => _chooseCategory(context, cubit) : null,
              icon: Text(state.categoryEmoji, style: context.texts.title),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                identifier: 'expense_amount',
                child: TextField(
                  controller: _amountController,
                  enabled: enabled,
                  onChanged: cubit.changeAmount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: LocaleKeys.expenseAmount.tr(context: context),
                    errorText: amountError ? LocaleKeys.expenseAmountInvalid.tr(context: context) : null,
                    errorMaxLines: 3,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: enabled
                  ? () {
                      final message = LocaleKeys.expenseCurrencyUnavailable.tr(context: context);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
                    }
                  : null,
              child: Text(currency),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                identifier: 'expense_payer',
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: state.payerIndex,
                  onChanged: enabled && participants.isNotEmpty ? cubit.choosePayer : null,
                  decoration: InputDecoration(
                    labelText: LocaleKeys.expensePaidBy.tr(context: context),
                    errorText: payerError ? LocaleKeys.expensePayerRequired.tr(context: context) : null,
                    errorMaxLines: 2,
                  ),
                  items: [
                    for (final entry in participants.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(LocaleKeys.expenseWhen.tr(context: context)),
                  OutlinedButton(
                    onPressed: enabled ? () => _chooseDate(context, cubit) : null,
                    child: Text(DateFormat.yMMMd(locale).format(state.date)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _ExpenseSplit(participants: participants, state: state, enabled: enabled, currency: currency, digits: digits),
        if (state.saveFailed)
          Text(
            LocaleKeys.expenseSaveFailed.tr(context: context),
            style: TextStyle(color: context.colors.error),
          ),
        const SizedBox(height: 16),
        Semantics(
          identifier: 'expense_submit',
          child: FilledButton(
            onPressed: enabled ? () => cubit.submit(digits) : null,
            child: Text((enabled ? LocaleKeys.expenseSubmit : LocaleKeys.expenseSaving).tr(context: context)),
          ),
        ),
      ],
    );
  }
}

class _ExpenseSplit extends StatelessWidget {
  const _ExpenseSplit({
    required this.participants,
    required this.state,
    required this.enabled,
    required this.currency,
    required this.digits,
  });

  final Map<int, String> participants;
  final AddExpenseState state;
  final bool enabled;
  final String currency;
  final int digits;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddExpenseCubit>();
    final selectedIndices = participants.keys.where(state.splitIndices.contains).toList();
    final amount = parseExpenseAmount(state.amount, digits) ?? 0;
    final shares = equalExpenseShares(amount, selectedIndices.length);
    final shareByParticipant = Map<int, int>.fromIterables(selectedIndices, shares);
    final locale = context.locale.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(LocaleKeys.expenseSplit.tr(context: context), style: context.texts.heading),
            Text(LocaleKeys.expenseSplitEqually.tr(context: context)),
          ],
        ),
        if (participants.isEmpty) Text(LocaleKeys.expenseNoParticipants.tr(context: context)),
        for (final entry in participants.entries)
          CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            value: shareByParticipant.containsKey(entry.key),
            onChanged: enabled ? (checked) => cubit.chooseParticipant(entry.key, selected: checked == true) : null,
            title: Text(entry.value),
            secondary: Text(formatExpenseAmount(shareByParticipant[entry.key] ?? 0, currency, locale)),
          ),
        if (state.errors.contains(ExpenseField.split))
          Text(
            LocaleKeys.expenseSplitRequired.tr(context: context),
            style: TextStyle(color: context.colors.error),
          ),
      ],
    );
  }
}
