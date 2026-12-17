import 'package:common/common.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/ui/group/expense_amount_format.dart';
import 'package:ui_kit/ui_kit.dart';

class GroupExpensesList extends StatelessWidget {
  const GroupExpensesList({required this.expenses, required this.query, super.key});

  final List<GroupExpense> expenses;
  final String query;

  @override
  Widget build(BuildContext context) {
    final search = query.trim().toLowerCase();
    final matches = expenses.where((expense) => expense.title.toLowerCase().contains(search)).toList();

    mergeSort(matches, compare: (first, second) => second.occurredAt.compareTo(first.occurredAt));
    if (matches.isEmpty) {
      final emptyGroup = expenses.isEmpty;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 88),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(emptyGroup ? Icons.receipt_long_outlined : Icons.search_off, size: 40),
              const SizedBox(height: 12),
              Text(
                (emptyGroup ? LocaleKeys.groupExpensesEmpty : LocaleKeys.groupExpensesNoMatches).tr(context: context),
                textAlign: TextAlign.center,
                style: context.texts.heading,
              ),
              if (emptyGroup) ...[
                const SizedBox(height: 8),
                Text(LocaleKeys.groupExpensesEmptyHint.tr(context: context), textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      );
    }

    final expensesByDay = <DateTime, List<GroupExpense>>{};
    for (final expense in matches) {
      final day = DateUtils.dateOnly(expense.occurredAt.toLocal());
      (expensesByDay[day] ??= []).add(expense);
    }
    final today = DateUtils.dateOnly(DateTime.now());
    final locale = context.locale.toString();
    final dates = DateFormat.yMMMd(locale);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        for (final MapEntry(key: day, value: dailyExpenses) in expensesByDay.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
            child: Semantics(
              header: true,
              child: Text(
                day == today ? LocaleKeys.groupExpenseToday.tr(context: context) : dates.format(day),
                style: context.texts.heading,
              ),
            ),
          ),
          for (final expense in dailyExpenses) _ExpenseRow(expense: expense, locale: locale),
        ],
      ],
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.locale});

  final GroupExpense expense;
  final String locale;

  String _description(BuildContext context) {
    final recipient = expense.transferRecipientName;
    if (recipient == null) {
      return LocaleKeys.groupExpensePaidBy.tr(context: context, args: [expense.payer]);
    }

    var senderLabel = expense.payer;
    var recipientLabel = recipient;
    final recipientIndex = expense.transferRecipientIndex;

    if (senderLabel == recipientLabel) {
      if (recipientIndex != null) {
        final senderNumber = expense.payerIndex + 1;
        final recipientNumber = recipientIndex + 1;
        senderLabel = '$senderLabel ($senderNumber)';
        recipientLabel = '$recipientLabel ($recipientNumber)';
      }
    }

    return LocaleKeys.groupRecordedTransfer.tr(context: context, args: [senderLabel, recipientLabel]);
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          CircleAvatar(child: Text(expense.categoryEmoji)),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(expense.title, style: context.texts.body),
                Text(_description(context)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Text(
              formatExpenseAmount(expense.amountInMinorUnits, expense.currencyCode, locale),
              textAlign: TextAlign.end,
              style: context.texts.body,
            ),
          ),
        ],
      ),
    ),
  );
}
