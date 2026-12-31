import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/home_feature.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/repository/local_group_participant_repository.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:mocktail/mocktail.dart';

import 'sharing_fixture.dart';

class _Database extends Mock implements RemoteDatabase {}

class _Preferences extends Mock implements PreferencesStorage {}

void main() {
  late BoxHomeGroupsSource groups;
  late GroupSharingRepositoryImpl sharing;
  late BoxGroupExpensesSource operations;
  late HomeGroupsInteractor interactor;
  late HomeGroup original;

  const retainedParticipants = <GroupParticipantEdit>[
    (key: 0, name: 'Owner'),
    (key: 2, name: 'Alex'),
    (key: 3, name: 'Sam'),
  ];

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp('tricount-edit-group-');
    groups = BoxHomeGroupsSource(
      currentAccount: () => 'owner-test',
      storeOpener: () => Store(getObjectBoxModel(), directory: directory.path),
    );
    operations = BoxGroupExpensesSource(groups: groups);
    final database = _Database();
    when(() => database.currentUserId).thenReturn('owner-test');
    final categories = BoxExpenseCategoriesRepository(groupsSource: groups);
    sharing = sharingFixture(database, groups, categories);
    const mapper = HomeGroupMapper();
    final repository = HomeGroupsRepositoryImpl(source: groups, mapper: mapper, sharing: sharing);
    interactor = HomeGroupsInteractorImpl(repository: repository);
    addTearDown(() async {
      await groups.close();
      Store.removeDbFiles(directory.path);
      await directory.delete();
    });

    final record = await groups.insert(
      HomeGroupRecord(
        stableId: 'edit-trip',
        name: 'Trip',
        emoji: '🧳',
        currencyCode: 'UAH',
        participants: ['Owner', 'Unused', 'Alex', 'Sam'],
        ownerId: 'owner-test',
        remoteState: GroupRemoteState.uploaded.name,
      ),
    );
    original = mapper.toDomain(record);
  });

  test('removal preserves the identity of payers, split participants and transfer recipients', () async {
    await operations.insert(original, _operation(id: 'expense', payer: 2, split: [3]));
    final afterExpense = await groups.pendingGroups('owner-test');
    final beforeTransfer = afterExpense.single;
    await operations.insert(original, _operation(id: 'transfer', payer: 3, recipient: 2));
    final afterTransfer = await groups.pendingGroups('owner-test');
    final beforeEdit = afterTransfer.single;
    expect(beforeEdit.pendingChangeId, isNot(beforeTransfer.pendingChangeId));

    final preferences = _Preferences();
    when(() => preferences.readInt(key: 'group-balances.participant.stable.edit-trip')).thenAnswer((_) async => 2);
    final currentParticipant = LocalGroupParticipantRepository(preferences: preferences);

    final draft = _edit([...retainedParticipants, (key: null, name: 'New')]);
    final result = await interactor.saveEdit(original, draft);
    final updated = result.getOrElse((failure) => throw StateError('Edit failed: $failure'));
    expect(updated.name, 'Updated trip');
    expect(updated.currencyCode, 'UAH');
    expect(updated.remoteState, GroupRemoteState.pending);
    final storedGroup = await groups.getGroupById(original.id);
    expect(storedGroup, isNotNull);
    final stored = storedGroup!;
    expect(stored.ownerId, 'owner-test');
    final changeId = stored.pendingChangeId;
    expect(changeId, isNotNull);
    expect(changeId, isNotEmpty);
    expect(changeId, isNot(beforeEdit.pendingChangeId));
    expect(updated.participants, ['Owner', 'Alex', 'Sam', 'New']);
    final selectedIndex = await currentParticipant.readCurrentParticipant(updated);
    expect(selectedIndex, 1);
    expect(updated.participantIndexOf(1), -1);
    expect(updated.adminParticipantKey, 0);

    await expectLater(operations.load(original), throwsStateError);
    final records = await operations.load(updated);
    final expense = records.singleWhere((record) => record.stableId == 'expense');
    expect(expense.payerIndex, 1);
    expect(expense.splitParticipantIndices, [2]);
    final transfer = records.singleWhere((record) => record.stableId == 'transfer');
    expect(transfer.payerIndex, 2);
    expect(transfer.transferRecipientIndex, 1);

    final renameAdmin = _edit([
      (key: 0, name: 'Changed'),
      (key: 2, name: 'Alex'),
      (key: 3, name: 'Sam'),
      (key: 4, name: 'New'),
    ]);
    final protected = await interactor.saveEdit(updated, renameAdmin);
    expect(protected, const Left<GroupEditFailure, HomeGroup>(GroupEditFailure.ownParticipant));
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');

  test('renamed participants appear in stored expenses and transfers after reloading the group', () async {
    final expense = _operation(id: 'expense', payer: 2, split: [3]);
    expense.payerName = 'Alex';
    await operations.insert(original, expense);

    final transfer = _operation(id: 'transfer', payer: 3, recipient: 2);
    transfer.payerName = 'Sam';
    transfer.transferRecipientName = 'Alex';
    await operations.insert(original, transfer);

    final draft = _edit([
      (key: 0, name: 'Owner'),
      (key: 1, name: 'Unused'),
      (key: 2, name: 'Alexander'),
      (key: 3, name: 'Samuel'),
    ]);
    final result = await interactor.saveEdit(original, draft);
    expect(result.isRight(), isTrue);

    final storedGroup = await groups.getGroupById(original.id);
    final updated = const HomeGroupMapper().toDomain(storedGroup!);
    final repository = GroupExpensesRepositoryImpl(
      source: operations,
      mapper: const GroupExpenseMapper(),
      sharing: sharing,
    );
    final loaded = await repository.load(updated);
    final expenses = loaded.getOrElse((failure) => throw StateError('Load failed: $failure'));

    final savedExpense = expenses.singleWhere((item) => item.stableId == 'expense');
    expect(savedExpense.payer, 'Alexander');
    expect(savedExpense.transferRecipientName, isNull);

    final savedTransfer = expenses.singleWhere((item) => item.stableId == 'transfer');
    expect(savedTransfer.payer, 'Samuel');
    expect(savedTransfer.transferRecipientName, 'Alexander');
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');

  test('participant keys are never reused and an outdated counter rejects a stale edit', () async {
    Future<HomeGroup> save(HomeGroup group, List<GroupParticipantEdit> participants) async {
      final result = await interactor.saveEdit(group, _edit(participants));
      return result.getOrElse((failure) => throw StateError('Edit failed: $failure'));
    }

    final baseline = await save(original, retainedParticipants);
    final withNew = await save(baseline, [...retainedParticipants, (key: null, name: 'Temporary')]);
    expect(withNew.participantKeys.last, 4);

    final afterRemoval = await save(withNew, retainedParticipants);
    expect(afterRemoval.participantKeys, baseline.participantKeys);
    expect(afterRemoval.nextParticipantKey, 5);

    final loaded = await interactor.getGroupById(original.id);
    final reloaded = loaded.getOrElse((_) => null);
    expect(reloaded?.nextParticipantKey, 5);

    final newParticipants = [...retainedParticipants, (key: null, name: 'New')];
    final stale = await interactor.saveEdit(baseline, _edit(newParticipants));
    expect(stale, const Left<GroupEditFailure, HomeGroup>(GroupEditFailure.conflict));

    final fresh = await save(afterRemoval, newParticipants);
    expect(fresh.participantKeys.last, 5);
    expect(fresh.nextParticipantKey, 6);
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');

  final blockedOperations = [
    _operation(id: 'expense', payer: 2, split: [1]),
    _operation(id: 'transfer-sender', payer: 1, recipient: 2),
    _operation(id: 'transfer-recipient', payer: 2, recipient: 1),
  ];

  for (final operation in blockedOperations) {
    test('blocks participant removal: ${operation.stableId}', () async {
      final draft = _edit(retainedParticipants);
      await operations.insert(original, operation);

      final result = await interactor.saveEdit(original, draft);
      expect(result, const Left<GroupEditFailure, HomeGroup>(GroupEditFailure.participantHasHistory));

      final unchanged = await groups.getGroupById(original.id);
      expect(unchanged?.name, 'Trip');
      expect(unchanged?.participants, original.participants);

      final records = await operations.load(original);
      final stored = records.single;

      expect(stored.payerIndex, operation.payerIndex);
      expect(stored.splitParticipantIndices, operation.splitParticipantIndices);
      expect(stored.transferRecipientIndex, operation.transferRecipientIndex);
    }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
  }
}

GroupEdit _edit(List<GroupParticipantEdit> participants) =>
    GroupEdit(name: 'Updated trip', emoji: '🚆', participants: participants, adminIndex: 0);

GroupExpenseRecord _operation({required String id, required int payer, List<int> split = const [], int? recipient}) {
  return GroupExpenseRecord(
    stableId: id,
    groupStableId: 'edit-trip',
    categoryEmoji: '🧾',
    title: id,
    payerIndex: payer,
    payerName: 'Payer',
    day: DateTime.utc(2026, 12, 16),
    amountInMinorUnits: 1000,
    currencyCode: 'UAH',
    splitParticipantIndices: split,
    transferRecipientIndex: recipient,
    transferRecipientName: recipient == null ? null : 'Recipient',
  );
}
