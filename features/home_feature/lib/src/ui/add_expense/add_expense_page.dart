import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/group_currency.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/ui/add_expense/add_expense_cubit.dart';
import 'package:home_feature/src/ui/add_expense/add_expense_state.dart';
import 'package:home_feature/src/ui/add_expense/expense_categories_cubit.dart';
import 'package:home_feature/src/ui/add_expense/expense_category_button.dart';
import 'package:home_feature/src/ui/create_group/currency_picker.dart';
import 'package:home_feature/src/ui/group/expense_amount_format.dart';
import 'package:home_feature/src/ui/group/group_participant_labels.dart';
import 'package:ui_kit/ui_kit.dart';

class AddExpensePage extends StatelessWidget {
  const AddExpensePage({required this.groupId, super.key});

  final int groupId;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => DependencyProvider.get<AddExpenseCubit>()..initialize(groupId)),
      BlocProvider(create: (_) => DependencyProvider.get<ExpenseCategoriesCubit>()),
    ],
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
                AddExpenseStatus.operationConflict => const _OperationConflict(),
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

class _OperationConflict extends StatelessWidget {
  const _OperationConflict();

  @override
  Widget build(BuildContext context) {
    final message = LocaleKeys.operationConflict.tr(context: context);
    final action = LocaleKeys.viewGroupOperations.tr(context: context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).pop(false), child: Text(action)),
          ],
        ),
      ),
    );
  }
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

  Future<void> _chooseTransferCurrency(BuildContext context, AddExpenseCubit cubit, String selectedCode) async {
    final currency = await showModalBottomSheet<GroupCurrency>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) {
        final recommendedCode = widget.group.currencyCode;
        return CurrencyPicker(selectedCode: selectedCode, recommendedCode: recommendedCode);
      },
    );

    if (!context.mounted) return;
    if (currency == null) return;

    cubit.chooseTransferCurrency(currency.code);
  }

  void _showExpenseCurrencyUnavailable(BuildContext context) {
    final message = LocaleKeys.expenseCurrencyUnavailable.tr(context: context);
    final snackBar = SnackBar(content: Text(message));

    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddExpenseCubit>();
    final state = widget.state;
    final enabled = state.status == AddExpenseStatus.editing;
    final isTransfer = state.mode == AddExpenseMode.transfer;
    final groupCurrency = widget.group.currencyCode;
    final digits = expenseFractionDigits(groupCurrency);
    final locale = context.locale.toString();

    var currency = groupCurrency;
    var participantLabels = widget.group.participants;
    var payerLabel = LocaleKeys.expensePaidBy;
    var payerErrorKey = LocaleKeys.expensePayerRequired;
    var invalidTransferCurrency = false;
    var needsParticipants = false;

    final VoidCallback chooseCurrency;

    if (isTransfer) {
      final selectedCurrency = state.transferCurrencyCode ?? groupCurrency;

      currency = selectedCurrency;
      participantLabels = groupParticipantLabels(widget.group.participants);
      payerLabel = LocaleKeys.transferFrom;
      payerErrorKey = LocaleKeys.transferChooseSender;

      invalidTransferCurrency = selectedCurrency != groupCurrency;
      needsParticipants = participantLabels.length < 2;
      chooseCurrency = () => _chooseTransferCurrency(context, cubit, selectedCurrency);
    } else {
      chooseCurrency = () => _showExpenseCurrencyUnavailable(context);
    }

    final participants = participantLabels.asMap();

    final titleError = state.errors.contains(ExpenseField.title);
    final amountError = state.errors.contains(ExpenseField.amount);
    final hasPayerError = state.errors.contains(ExpenseField.payer);
    final payerError = hasPayerError ? payerErrorKey : null;
    final hasRecipientError = state.errors.contains(ExpenseField.recipient);
    final recipientError = hasRecipientError ? LocaleKeys.transferChooseRecipient : null;
    final saveFailureKey = isTransfer ? LocaleKeys.transferSaveFailed : LocaleKeys.expenseSaveFailed;

    final transferBlocked = needsParticipants || invalidTransferCurrency;
    final canSubmit = enabled && !transferBlocked;
    VoidCallback? submitAction;
    if (canSubmit) {
      submitAction = () => cubit.submit(digits);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<String>(
          segments: [
            ButtonSegment(
              value: 'expense',
              label: Text(LocaleKeys.expenseModeExpense.tr(context: context)),
            ),
            ButtonSegment(
              value: 'income',
              label: Text(LocaleKeys.expenseModeIncome.tr(context: context)),
              enabled: false,
            ),
            ButtonSegment(
              value: 'transfer',
              label: Text(LocaleKeys.expenseModeTransfer.tr(context: context)),
            ),
          ],
          selected: {state.mode.name},
          onSelectionChanged: enabled
              ? (modes) {
                  final selectedName = modes.single;
                  final selectedMode = AddExpenseMode.values.byName(selectedName);

                  cubit.chooseMode(selectedMode);
                }
              : null,
        ),
        const SizedBox(height: 16),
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
            ExpenseCategoryButton(selected: state.category, enabled: enabled, onSelected: cubit.chooseCategory),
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
            Semantics(
              identifier: 'expense_currency',
              child: OutlinedButton(onPressed: enabled ? chooseCurrency : null, child: Text(currency)),
            ),
          ],
        ),
        if (invalidTransferCurrency)
          Text(
            LocaleKeys.transferGroupCurrencyOnly.tr(context: context, args: [groupCurrency]),
            style: TextStyle(color: context.colors.error),
          ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ParticipantField(
                identifier: 'expense_payer',
                participants: participants,
                selected: state.payerIndex,
                enabled: enabled,
                onChanged: cubit.choosePayer,
                label: payerLabel,
                error: payerError,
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
        if (isTransfer) ...[
          _ParticipantField(
            key: ValueKey(state.payerIndex),
            identifier: 'transfer_recipient',
            participants: {
              for (final entry in participants.entries)
                if (entry.key != state.payerIndex) entry.key: entry.value,
            },
            selected: state.transferRecipientIndex,
            enabled: enabled && !needsParticipants,
            onChanged: cubit.chooseTransferRecipient,
            label: LocaleKeys.transferTo,
            error: recipientError,
          ),
          if (needsParticipants)
            Text(
              LocaleKeys.transferNeedsParticipants.tr(context: context),
              style: TextStyle(color: context.colors.error),
            ),
        ] else
          _ExpenseSplit(participants: participants, state: state, enabled: enabled, currency: currency, digits: digits),
        if (state.saveFailed)
          Text(
            saveFailureKey.tr(context: context),
            style: TextStyle(color: context.colors.error),
          ),
        const SizedBox(height: 16),
        Semantics(
          identifier: 'expense_submit',
          child: FilledButton(
            onPressed: submitAction,
            child: Text((enabled ? LocaleKeys.expenseSubmit : LocaleKeys.expenseSaving).tr(context: context)),
          ),
        ),
      ],
    );
  }
}

class _ParticipantField extends StatelessWidget {
  const _ParticipantField({
    required this.identifier,
    required this.participants,
    required this.selected,
    required this.enabled,
    required this.onChanged,
    required this.label,
    required this.error,
    super.key,
  });

  final String identifier;
  final Map<int, String> participants;
  final int? selected;
  final bool enabled;
  final ValueChanged<int?> onChanged;
  final String label;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final canChooseParticipant = enabled && participants.isNotEmpty;

    return Semantics(
      identifier: identifier,
      child: DropdownButtonFormField<int>(
        isExpanded: true,
        initialValue: selected,
        onChanged: canChooseParticipant ? onChanged : null,
        decoration: InputDecoration(
          labelText: label.tr(context: context),
          errorText: error?.tr(context: context),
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
