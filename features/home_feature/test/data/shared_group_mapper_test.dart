import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

void main() {
  const mapper = SharedGroupMapper();
  const group = HomeGroup(
    id: 1,
    name: 'Trip',
    emoji: 'T',
    currencyCode: 'UAH',
    stableId: 'trip',
    participants: ['Alex', 'Sam'],
    participantKeys: [40, 7],
  );

  test('shared operations encode stable participant keys and decode after reordering', () {
    final expenseRecord = GroupExpenseRecord(
      stableId: 'expense',
      groupStableId: 'trip',
      categoryEmoji: 'Cup',
      categoryId: 12,
      title: 'Coffee',
      payerIndex: 0,
      payerName: 'Alex',
      day: DateTime.utc(2026, 12, 10),
      amountInMinorUnits: 101,
      currencyCode: 'UAH',
      splitParticipantIndices: [1],
    );
    const category = ExpenseCategory(id: 12, name: 'Coffee', emoji: 'Cup', isBuiltIn: false);
    final operationData = mapper.operationPayload(
      group: group,
      record: expenseRecord,
      category: category,
      account: 'account',
    );
    expect(operationData['payer_key'], 40);
    expect(operationData['split_keys'], [7]);
    expect(operationData['category_key'], '["account",12,"Coffee","Cup"]');

    const reordered = HomeGroup(
      id: 1,
      name: 'Trip',
      emoji: 'T',
      currencyCode: 'UAH',
      stableId: 'trip',
      participants: ['Sam', 'Alex'],
      participantKeys: [7, 40],
    );
    final converted = mapper.fromOperation(reordered, {
      ...operationData,
      'category': {'id': 99, 'name': 'Coffee', 'emoji': 'Cup', 'is_built_in': false},
    });
    expect(converted.payer, 'Alex');
    expect(converted.payerIndex, 1);
    expect(converted.splitParticipantIndices, [0]);
    expect(converted.amountInMinorUnits, 101);
    expect(converted.sharedCategory?.id, 99);
  });

  test('invitation preview distinguishes a named participant from an existing member', () {
    const details = {'name': 'Trip', 'emoji': 'T'};
    final targeted = mapper.fromInvitationPreview({...details, 'status': 'ok', 'participant_name': 'Sam'});

    expect(targeted.name, 'Trip');
    expect(targeted.emoji, 'T');
    expect(targeted.participantName, 'Sam');
    expect(targeted.alreadyMember, isFalse);

    final member = mapper.fromInvitationPreview({...details, 'status': 'already_member'});
    expect(member.alreadyMember, isTrue);
    expect(member.participantName, isNull);
  });
}
