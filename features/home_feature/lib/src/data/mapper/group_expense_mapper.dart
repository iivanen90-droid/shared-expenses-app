import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:uuid/uuid.dart';

final class GroupExpenseMapper {
  const GroupExpenseMapper();

  GroupExpenseRecord toRecord(HomeGroup group, NewGroupExpense expense) => GroupExpenseRecord(
    stableId: expense.operationId ?? const Uuid().v4(),
    groupStableId: group.stableId,
    categoryEmoji: expense.categoryEmoji,
    categoryId: expense.categoryId,
    title: expense.title,
    payerIndex: expense.payerIndex,
    payerName: group.participants[expense.payerIndex],
    day: DateTime.utc(expense.date.year, expense.date.month, expense.date.day),
    amountInMinorUnits: expense.amountInMinorUnits,
    currencyCode: group.currencyCode,
    splitParticipantIndices: expense.splitIndices,
    transferRecipientIndex: expense.transferRecipientIndex,
    transferRecipientName: switch (expense.transferRecipientIndex) {
      final int index => group.participants[index],
      null => null,
    },
  );

  GroupExpense toDomain(HomeGroup group, GroupExpenseRecord expense) {
    final day = expense.day.toUtc();
    final participants = group.participants.asMap();

    final payerName = participants[expense.payerIndex] ?? expense.payerName;
    final recipientName = participants[expense.transferRecipientIndex] ?? expense.transferRecipientName;

    return GroupExpense(
      stableId: expense.stableId,
      categoryEmoji: expense.categoryEmoji,
      categoryId: expense.categoryId,
      title: expense.title,
      payer: payerName,
      payerIndex: expense.payerIndex,
      splitParticipantIndices: List.unmodifiable(expense.splitParticipantIndices),
      occurredAt: DateTime(day.year, day.month, day.day),
      amountInMinorUnits: expense.amountInMinorUnits,
      currencyCode: expense.currencyCode,
      transferRecipientIndex: expense.transferRecipientIndex,
      transferRecipientName: recipientName,
    );
  }
}
