import 'dart:convert';

import 'package:core/core.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

final class SharedGroupMapper {
  const SharedGroupMapper();

  DatabaseRow groupPayload(HomeGroupRecord group) {
    final names = group.participants;
    var keys = group.participantKeys;

    if (keys.isEmpty) {
      keys = List.generate(names.length, (index) => index);
    }

    final participants = <DatabaseRow>[];
    var nextKey = group.nextParticipantKey;

    for (final (index, key) in keys.indexed) {
      final name = names[index];
      participants.add({'key': key, 'name': name});

      if (key >= nextKey) {
        nextKey = key + 1;
      }
    }

    return {
      'name': group.name,
      'emoji': group.emoji,
      'currency_code': group.currencyCode,
      'participants': participants,
      'next_key': nextKey,
      'admin_key': group.adminParticipantKey,
    };
  }

  HomeGroupRecord fromGroup(DatabaseRow row, String account) {
    final participants = <String>[];
    final keys = <int>[];
    final entries = row['participants'] as List;
    for (final entry in entries) {
      final participant = entry as Map<String, dynamic>;
      participants.add(participant['name'] as String);
      keys.add(participant['key'] as int);
    }
    return HomeGroupRecord(
      name: row['name'] as String,
      emoji: row['emoji'] as String,
      currencyCode: row['currency_code'] as String,
      participants: participants,
      participantKeys: keys,
      nextParticipantKey: row['next_key'] as int,
      adminParticipantKey: row['admin_key'] as int?,
      stableId: row['id'] as String,
      ownerId: row['owner_id'] as String,
      remoteState: GroupRemoteState.uploaded.name,
      sharedAccountId: account,
      pendingChangeId: '',
      isShared: true,
      sharedRevision: row['revision'] as int,
      sharedAdmin: row['is_admin'] as bool,
      sharedParticipantKey: row['member_key'] as int?,
    );
  }

  GroupInvitationPreview fromInvitationPreview(DatabaseRow row) {
    final alreadyMember = row['status'] == 'already_member';

    return GroupInvitationPreview(
      name: row['name'] as String,
      emoji: row['emoji'] as String,
      participantName: row['participant_name'] as String?,
      alreadyMember: alreadyMember,
    );
  }

  List<DatabaseRow> operationsPayload({
    required HomeGroup group,
    required List<GroupExpenseRecord> operations,
    required Map<int, ExpenseCategory> categories,
    required String account,
  }) {
    final rows = <DatabaseRow>[];

    for (final operation in operations) {
      final category = categories[operation.categoryId];
      final row = operationPayload(group: group, record: operation, category: category, account: account);
      rows.add(row);
    }

    return rows;
  }

  DatabaseRow operationPayload({
    required HomeGroup group,
    required GroupExpenseRecord record,
    required ExpenseCategory? category,
    required String account,
  }) {
    final splitKeys = <int>[];
    for (final index in record.splitParticipantIndices) {
      final participantKey = group.participantKeyAt(index);
      splitKeys.add(participantKey);
    }

    final utcDay = record.day.toUtc();
    final isoDate = utcDay.toIso8601String();
    final day = isoDate.substring(0, 10);

    final recipient = record.transferRecipientIndex;
    final expenseCategory = recipient == null ? category : null;
    String? categoryKey;
    if (expenseCategory != null) {
      categoryKey = categoryKeyFor(expenseCategory, account);
    }

    final payerKey = group.participantKeyAt(record.payerIndex);
    int? recipientKey;
    if (recipient != null) {
      recipientKey = group.participantKeyAt(recipient);
    }

    return {
      'id': record.stableId,
      'title': record.title,
      'category_emoji': record.categoryEmoji,
      'category_key': record.categoryKey ?? categoryKey,
      'category_name': record.categoryName ?? expenseCategory?.name,
      'category_builtin': record.categoryBuiltIn ?? expenseCategory?.isBuiltIn,
      'payer_key': payerKey,
      'recipient_key': recipientKey,
      'split_keys': splitKeys,
      'day': day,
      'amount': record.amountInMinorUnits,
      'currency_code': record.currencyCode,
    };
  }

  String categoryKeyFor(ExpenseCategory category, String account) {
    if (category.isBuiltIn) {
      return 'builtin:${category.name}';
    }

    return jsonEncode([account, category.id, category.name, category.emoji]);
  }

  // The server assigns positive IDs. Pending categories only need a unique
  // identity within this group snapshot, including rows received out of order.
  List<GroupExpense> fromOperations(HomeGroup group, List<DatabaseRow> rows, Map<String, ExpenseCategory> categories) {
    for (final row in rows) {
      if (row['recipient_key'] != null) continue;
      final key = row['category_key'] as String?;
      final data = row['category'] as DatabaseRow?;
      if (key == null || data == null) continue;
      categories.putIfAbsent(key, () => _serverCategory(data));
    }

    final expenses = <GroupExpense>[];
    for (final row in rows) {
      final expense = fromOperation(group, row, categories: categories);
      expenses.add(expense);
    }
    return expenses;
  }

  ExpenseCategory _serverCategory(DatabaseRow data) => ExpenseCategory(
    id: data['id'] as int,
    name: data['name'] as String,
    emoji: data['emoji'] as String,
    isBuiltIn: data['is_built_in'] as bool,
  );

  ExpenseCategory? _category(DatabaseRow row, Map<String, ExpenseCategory> categories) {
    final key = row['category_key'] as String?;
    if (key != null) {
      final known = categories[key];
      if (known != null) return known;
    }

    final data = row['category'] as DatabaseRow?;
    if (data != null) return _serverCategory(data);
    if (key == null || key.isEmpty) return null;
    final name = row['category_name'] as String?;
    if (name == null || name.trim().isEmpty) return null;

    final category = ExpenseCategory(
      id: -categories.length - 1,
      name: name,
      emoji: row['category_emoji'] as String,
      isBuiltIn: row['category_builtin'] as bool? ?? false,
    );
    categories[key] = category;
    return category;
  }

  GroupExpense fromOperation(HomeGroup group, DatabaseRow row, {Map<String, ExpenseCategory>? categories}) {
    int participantIndex(int key) {
      final index = group.participantIndexOf(key);
      if (index < 0) throw const FormatException('Unknown participant key');
      return index;
    }

    final payerKey = row['payer_key'] as int;
    final payerIndex = participantIndex(payerKey);

    final recipientKey = row['recipient_key'] as int?;
    int? recipientIndex;
    String? recipientName;
    if (recipientKey != null) {
      recipientIndex = participantIndex(recipientKey);
      recipientName = group.participants[recipientIndex];
    }

    final rawSplitKeys = row['split_keys'] as List;
    final splitKeys = rawSplitKeys.cast<int>();
    final splits = <int>[];
    for (final key in splitKeys) {
      final index = participantIndex(key);
      splits.add(index);
    }

    final rawDate = row['day'] as String;
    final date = DateTime.parse(rawDate);
    final occurredAt = DateTime(date.year, date.month, date.day);
    final category = recipientIndex == null ? _category(row, categories ?? {}) : null;
    return GroupExpense(
      stableId: row['id'] as String,
      categoryEmoji: row['category_emoji'] as String,
      categoryId: category?.id,
      sharedCategory: category,
      title: row['title'] as String,
      payer: group.participants[payerIndex],
      payerIndex: payerIndex,
      splitParticipantIndices: List.unmodifiable(splits),
      occurredAt: occurredAt,
      amountInMinorUnits: row['amount'] as int,
      currencyCode: row['currency_code'] as String,
      transferRecipientIndex: recipientIndex,
      transferRecipientName: recipientName,
    );
  }
}
