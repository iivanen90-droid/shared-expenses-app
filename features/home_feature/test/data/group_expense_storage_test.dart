import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/expense_draft.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';

void main() {
  test('expenses and transfers survive reopening ObjectBox and stay in their original group', () async {
    final directory = await Directory.systemTemp.createTemp('tricount-expenses-test-');
    BoxHomeGroupsSource open() =>
        BoxHomeGroupsSource(storeOpener: () => Store(getObjectBoxModel(), directory: directory.path));
    final writer = open();
    final reader = open();
    addTearDown(() async {
      await writer.close();
      await reader.close();
      Store.removeDbFiles(directory.path);
      await directory.delete();
    });

    const mapper = HomeGroupMapper();
    final trip = HomeGroupRecord(
      stableId: 'trip',
      name: 'Trip',
      emoji: '🧳',
      currencyCode: 'UAH',
      participants: ['Alex', 'Alex', 'Sam'],
    );
    final tripRecord = await writer.insert(trip);
    final group = mapper.toDomain(tripRecord);

    final other = HomeGroupRecord(
      stableId: 'other',
      name: 'Other',
      emoji: '🏠',
      currencyCode: 'UAH',
      participants: ['Alex'],
    );
    final otherRecord = await writer.insert(other);
    final otherGroup = mapper.toDomain(otherRecord);

    final writeSource = BoxGroupExpensesSource(groups: writer);
    final repository = GroupExpensesRepositoryImpl(source: writeSource, mapper: const GroupExpenseMapper());
    final categories = BoxExpenseCategoriesRepository(groupsSource: writer);
    final categoryResult = await categories.load();
    final catalog = categoryResult.getOrElse((_) => throw StateError('Category load failed'));
    final category = catalog.first;
    final date = DateTime(2026, 11, 30);
    final draft = ExpenseDraft(
      title: 'Coffee',
      categoryEmoji: category.emoji,
      categoryId: category.id,
      amount: '100.00',
      payerIndex: 1,
      date: date,
      splitIndices: {0, 2},
    );
    final expenseToSave = GroupExpensesInteractorImpl(repository: repository)
        .prepare(group, draft, 2)
        .getOrElse((_) => throw StateError('Invalid draft'));
    expect(expenseToSave.categoryId, category.id);
    final result = await repository.add(group, expenseToSave);
    expect(result.isRight(), isTrue);
    final saved = await writeSource.load(group);
    final stableId = saved.single.stableId;
    expect(stableId, isNotEmpty);

    final transfer = GroupExpensesInteractorImpl(repository: repository)
        .prepareTransfer(group, draft, 2, recipientIndex: 2, currencyCode: group.currencyCode)
        .getOrElse((_) => throw StateError('Invalid transfer'));
    final transferResult = await repository.add(group, transfer);
    expect(transferResult.isRight(), isTrue);
    await writer.close();

    final readSource = BoxGroupExpensesSource(groups: reader);
    final reopened = GroupExpensesRepositoryImpl(source: readSource, mapper: const GroupExpenseMapper());
    final loaded = await reopened.load(group);
    final expenses = loaded.getOrElse((_) => throw StateError('Read failed'));
    expect(expenses, hasLength(2));
    final expense = expenses.singleWhere((item) => item.transferRecipientIndex == null);
    final reopenedTransfer = expenses.singleWhere((item) => item.transferRecipientIndex != null);
    expect(reopenedTransfer.stableId, isNot(stableId));
    expect(reopenedTransfer.amountInMinorUnits, 10000);
    expect(reopenedTransfer.payerIndex, 1);
    expect(reopenedTransfer.transferRecipientIndex, 2);
    expect(reopenedTransfer.transferRecipientName, 'Sam');
    expect(reopenedTransfer.splitParticipantIndices, isEmpty);
    expect(expense.stableId, stableId);
    expect(expense.title, 'Coffee');
    expect(expense.categoryId, category.id);
    expect(expense.occurredAt, date);
    expect(expense.amountInMinorUnits, 10000);
    expect(expense.currencyCode, 'UAH');
    expect(expense.payerIndex, 1);
    expect(expense.splitParticipantIndices, [0, 2]);
    final records = await readSource.load(group);
    final stored = records.singleWhere((item) => item.stableId == stableId);
    expect(stored.categoryId, category.id);
    expect(stored.payerName, 'Alex');
    final otherGroupResult = await reopened.load(otherGroup);
    final otherGroupExpenses = otherGroupResult.getOrElse((_) => throw StateError('Read failed'));
    expect(otherGroupExpenses, isEmpty);
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
