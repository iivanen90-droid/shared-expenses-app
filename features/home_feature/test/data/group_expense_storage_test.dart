import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';

void main() {
  test('expenses survive reopening ObjectBox and stay in their original group', () async {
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
    final group = mapper.toDomain(
      await writer.insert(
        HomeGroupRecord(
          stableId: 'trip',
          name: 'Trip',
          emoji: '🧳',
          currencyCode: 'UAH',
          participants: ['Alex', 'Alex', 'Sam'],
        ),
      ),
    );
    final otherGroup = mapper.toDomain(
      await writer.insert(
        HomeGroupRecord(stableId: 'other', name: 'Other', emoji: '🏠', currencyCode: 'UAH', participants: ['Alex']),
      ),
    );
    final writeSource = BoxGroupExpensesSource(openDatabase: writer.openDatabase);
    final repository = GroupExpensesRepositoryImpl(source: writeSource, mapper: const GroupExpenseMapper());
    final date = DateTime(2026, 11, 30);
    final result = await repository.add(
      group,
      NewGroupExpense(
        title: 'Coffee',
        categoryEmoji: '☕',
        amountInMinorUnits: 10000,
        payerIndex: 1,
        date: date,
        splitIndices: [0, 2],
      ),
    );
    expect(result.isRight(), isTrue);
    final stableId = (await writeSource.load(group.stableId)).single.stableId;
    expect(stableId, isNotEmpty);
    await writer.close();

    final readSource = BoxGroupExpensesSource(openDatabase: reader.openDatabase);
    final reopened = GroupExpensesRepositoryImpl(source: readSource, mapper: const GroupExpenseMapper());
    final expenses = (await reopened.load(group)).getOrElse((_) => throw StateError('Read failed'));
    final expense = expenses.single;
    expect(expense.stableId, stableId);
    expect(expense.title, 'Coffee');
    expect(expense.occurredAt, date);
    expect(expense.amountInMinorUnits, 10000);
    expect(expense.currencyCode, 'UAH');
    expect(expense.payerIndex, 1);
    expect(expense.splitParticipantIndices, [0, 2]);
    final stored = (await readSource.load(group.stableId)).single;
    expect(stored.payerIndex, 1);
    expect(stored.payerName, 'Alex');
    expect(stored.splitParticipantIndices, [0, 2]);
    expect((await reopened.load(otherGroup)).getOrElse((_) => throw StateError('Read failed')), isEmpty);
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
