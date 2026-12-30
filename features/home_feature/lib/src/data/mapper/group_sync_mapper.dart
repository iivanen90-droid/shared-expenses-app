import 'package:core/core.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

typedef GroupSnapshot = ({HomeGroupRecord group, List<GroupExpenseRecord> operations});

final class GroupSyncMapper {
  const GroupSyncMapper({required this._groups, required this._shared});

  final HomeGroupMapper _groups;
  final SharedGroupMapper _shared;

  DatabaseRow encode(GroupSnapshot snapshot, Map<int, ExpenseCategory> categories) {
    final record = snapshot.group;
    final group = _groups.toDomain(record);
    final operations = _shared.operationsPayload(
      group: group,
      operations: snapshot.operations,
      categories: categories,
      account: record.ownerId,
    );
    final groupPayload = _shared.groupPayload(record);
    return {'group': groupPayload, 'operations': operations};
  }

  GroupSnapshot decode(DatabaseRow row, String account, Map<String, int> categoryIds) {
    final revision = row['revision'] as int;
    final id = row['id'] as String;
    final details = row['group'] as DatabaseRow;
    final groupData = <String, dynamic>{
      ...details,
      'id': id,
      'owner_id': account,
      // Personal groups use syncRevision below and have no shared revision.
      'revision': 0,
      'is_admin': false,
    };

    final group = _shared.fromGroup(groupData, account);
    group.sharedAccountId = '';
    group.isShared = false;
    group.syncRevision = revision;

    final domain = _groups.toDomain(group);
    final rows = row['operations'] as List;
    final operations = <GroupExpenseRecord>[];
    for (final item in rows) {
      final operationData = item as DatabaseRow;
      final operation = _operation(domain, operationData, categoryIds);
      operations.add(operation);
    }
    return (group: group, operations: operations);
  }

  GroupExpenseRecord _operation(HomeGroup group, DatabaseRow row, Map<String, int> categoryIds) {
    final expense = _shared.fromOperation(group, row);
    final day = expense.occurredAt;
    final utcDay = DateTime.utc(day.year, day.month, day.day);
    final key = row['category_key'] as String?;
    return GroupExpenseRecord(
      stableId: expense.stableId,
      groupStableId: group.stableId,
      categoryId: categoryIds[key],
      categoryKey: key,
      categoryName: row['category_name'] as String?,
      categoryBuiltIn: row['category_builtin'] as bool?,
      categoryEmoji: expense.categoryEmoji,
      title: expense.title,
      payerIndex: expense.payerIndex,
      payerName: expense.payer,
      day: utcDay,
      amountInMinorUnits: expense.amountInMinorUnits,
      currencyCode: expense.currencyCode,
      splitParticipantIndices: expense.splitParticipantIndices,
      transferRecipientIndex: expense.transferRecipientIndex,
      transferRecipientName: expense.transferRecipientName,
    );
  }
}
