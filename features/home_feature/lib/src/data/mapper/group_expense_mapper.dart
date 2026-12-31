import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:uuid/uuid.dart';

final class GroupExpenseMapper {
  const GroupExpenseMapper();

  GroupExpenseRecord toRecord(HomeGroup group, NewGroupExpense expense) {
    final operationId = expense.operationId ?? const Uuid().v4();
    final date = expense.date;
    final day = DateTime.utc(date.year, date.month, date.day);
    return GroupExpenseRecord(
      stableId: operationId,
      groupStableId: group.stableId,
      categoryEmoji: expense.categoryEmoji,
      categoryId: expense.categoryId,
      title: expense.title,
      payerIndex: expense.payerIndex,
      payerName: group.participants[expense.payerIndex],
      day: day,
      amountInMinorUnits: expense.amountInMinorUnits,
      currencyCode: group.currencyCode,
      splitParticipantIndices: expense.splitIndices,
      transferRecipientIndex: expense.transferRecipientIndex,
      transferRecipientName: switch (expense.transferRecipientIndex) {
        final int index => group.participants[index],
        null => null,
      },
    );
  }

  List<GroupExpense> toDomainList(HomeGroup group, List<GroupExpenseRecord> records) {
    // A category from another device may have no entry in the local catalog.
    final imported = <String, ExpenseCategory>{};
    final expenses = <GroupExpense>[];
    for (final record in records) {
      final category = _importedCategory(record, imported);
      final expense = toDomain(group, record, category: category);
      expenses.add(expense);
    }
    return List.unmodifiable(expenses);
  }

  ExpenseCategory? _importedCategory(GroupExpenseRecord record, Map<String, ExpenseCategory> imported) {
    if (record.categoryId != null) return null;
    final key = record.categoryKey;
    if (key == null) return null;
    final name = record.categoryName;
    if (name == null) return null;

    ExpenseCategory createCategory() => ExpenseCategory(
      id: -record.id,
      name: name,
      emoji: record.categoryEmoji,
      isBuiltIn: record.categoryBuiltIn ?? false,
    );

    return imported.putIfAbsent(key, createCategory);
  }

  GroupExpense toDomain(HomeGroup group, GroupExpenseRecord expense, {ExpenseCategory? category}) {
    final day = expense.day.toUtc();
    final participants = group.participants.asMap();

    final payerName = participants[expense.payerIndex] ?? expense.payerName;
    final recipientName = participants[expense.transferRecipientIndex] ?? expense.transferRecipientName;

    return GroupExpense(
      stableId: expense.stableId,
      categoryEmoji: expense.categoryEmoji,
      categoryId: category?.id ?? expense.categoryId,
      sharedCategory: category,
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
