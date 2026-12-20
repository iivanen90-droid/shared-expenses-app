import 'dart:convert';

import 'package:core/core.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

final class SharedGroupMapper {
  const SharedGroupMapper();

  DatabaseRow groupPayload(HomeGroupRecord group) {
    final keys = group.participantKeys.isEmpty
        ? List.generate(group.participants.length, (index) => index)
        : group.participantKeys;
    final participants = <DatabaseRow>[];
    var nextKey = group.nextParticipantKey;
    for (var index = 0; index < keys.length; index++) {
      final key = keys[index];
      if (key >= nextKey) nextKey = key + 1;
      participants.add({'key': key, 'name': group.participants[index]});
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
      isShared: true,
      sharedRevision: row['revision'] as int,
      sharedAdmin: row['is_admin'] as bool,
      sharedParticipantKey: row['member_key'] as int?,
    );
  }

  DatabaseRow operationPayload(HomeGroup group, GroupExpenseRecord record, ExpenseCategory? category, String account) {
    final recipient = record.transferRecipientIndex;
    final splitKeys = record.splitParticipantIndices.map(group.participantKeyAt).toList();
    final day = record.day.toUtc().toIso8601String().substring(0, 10);
    String? categoryKey;
    if (recipient == null && category != null) {
      categoryKey = category.isBuiltIn
          ? 'builtin:${category.name}'
          : jsonEncode([account, category.id, category.name, category.emoji]);
    }
    return {
      'id': record.stableId,
      'title': record.title,
      'category_emoji': record.categoryEmoji,
      'category_key': categoryKey,
      'category_name': categoryKey == null ? null : category?.name,
      'category_builtin': categoryKey == null ? null : category?.isBuiltIn,
      'payer_key': group.participantKeyAt(record.payerIndex),
      'recipient_key': recipient == null ? null : group.participantKeyAt(recipient),
      'split_keys': splitKeys,
      'day': day,
      'amount': record.amountInMinorUnits,
      'currency_code': record.currencyCode,
    };
  }

  GroupExpense fromOperation(HomeGroup group, DatabaseRow row) {
    int participantIndex(int key) {
      final index = group.participantIndexOf(key);
      if (index < 0) throw const FormatException('Unknown participant key');
      return index;
    }

    final payerIndex = participantIndex(row['payer_key'] as int);
    final recipientKey = row['recipient_key'] as int?;
    final recipientIndex = recipientKey == null ? null : participantIndex(recipientKey);
    final splits = (row['split_keys'] as List).cast<int>().map(participantIndex).toList();
    final date = DateTime.parse(row['day'] as String);
    final categoryData = row['category'] as Map<String, dynamic>?;
    ExpenseCategory? category;
    if (categoryData != null) {
      category = ExpenseCategory(
        id: categoryData['id'] as int,
        name: categoryData['name'] as String,
        emoji: categoryData['emoji'] as String,
        isBuiltIn: categoryData['is_built_in'] as bool,
      );
    }
    return GroupExpense(
      stableId: row['id'] as String,
      categoryEmoji: row['category_emoji'] as String,
      categoryId: category?.id,
      sharedCategory: category,
      title: row['title'] as String,
      payer: group.participants[payerIndex],
      payerIndex: payerIndex,
      splitParticipantIndices: List.unmodifiable(splits),
      occurredAt: DateTime(date.year, date.month, date.day),
      amountInMinorUnits: row['amount'] as int,
      currencyCode: row['currency_code'] as String,
      transferRecipientIndex: recipientIndex,
      transferRecipientName: recipientIndex == null ? null : group.participants[recipientIndex],
    );
  }
}
