import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

void main() {
  test('category order survives reopening and removal preserves linked and legacy expenses', () async {
    final directory = await Directory.systemTemp.createTemp('tricount-categories-test-');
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

    final categories = BoxExpenseCategoriesRepository(openDatabase: writer.openDatabase);
    final defaults = await categories.load();
    expect(defaults, isNotEmpty);
    expect(defaults.map((category) => category.id), everyElement(greaterThan(0)));
    await categories.add(name: '  Coffee  ', emoji: '☕');
    await categories.add(name: 'Tea', emoji: '☕');
    final withCustom = await categories.load();
    final coffee = withCustom.singleWhere((category) => category.name == 'Coffee');
    final tea = withCustom.singleWhere((category) => category.name == 'Tea');
    final reordered = withCustom.reversed.map((category) => category.id).toList();
    await categories.reorder(reordered);

    final invalidOrders = [
      reordered.skip(1).toList(),
      [reordered[1], ...reordered.skip(1)],
      [0, ...reordered.skip(1)],
    ];
    for (final order in invalidOrders) {
      await expectLater(categories.reorder(order), throwsStateError);
      expect((await categories.load()).map((category) => category.id), reordered);
    }

    final group = await writer.insert(
      HomeGroupRecord(stableId: 'trip', name: 'Trip', emoji: '🧳', currencyCode: 'UAH', participants: ['Alex']),
    );
    GroupExpenseRecord expense(String id, int? categoryId) => GroupExpenseRecord(
      stableId: id,
      groupStableId: group.stableId,
      categoryId: categoryId,
      categoryEmoji: '☕',
      title: id,
      payerIndex: 0,
      payerName: 'Alex',
      day: DateTime.utc(2026, 12, 9),
      amountInMinorUnits: 4199,
      currencyCode: 'UAH',
      splitParticipantIndices: [0],
    );
    final writeExpenses = BoxGroupExpensesSource(openDatabase: writer.openDatabase);
    await writeExpenses.insert(group.id, group.participants, expense('linked', coffee.id));
    await writeExpenses.insert(group.id, group.participants, expense('same-emoji', tea.id));
    await writeExpenses.insert(group.id, group.participants, expense('legacy', null));
    expect(await categories.remove(coffee.id, confirmUsed: false), CategoryRemovalResult.confirmationRequired);
    expect(
      (await writeExpenses.load(group.stableId)).singleWhere((item) => item.stableId == 'linked').categoryId,
      coffee.id,
    );
    await writer.close();

    final reopened = BoxExpenseCategoriesRepository(openDatabase: reader.openDatabase);
    expect((await reopened.load()).map((category) => category.id), reordered);
    expect(await reopened.remove(coffee.id, confirmUsed: true), CategoryRemovalResult.removed);
    final readExpenses = BoxGroupExpensesSource(openDatabase: reader.openDatabase);
    await readExpenses.insert(group.id, group.participants, expense('stale-selection', coffee.id));
    final stored = {for (final item in await readExpenses.load(group.stableId)) item.stableId: item};
    expect(stored['linked']!.categoryId, isNull);
    expect(stored['linked']!.categoryEmoji, uncategorizedExpenseEmoji);
    expect(stored['linked']!.amountInMinorUnits, 4199);
    expect(stored['linked']!.splitParticipantIndices, [0]);
    expect(stored['legacy']!.categoryEmoji, '☕');
    expect(stored['same-emoji']!.categoryId, tea.id);
    expect(stored['stale-selection']!.categoryId, isNull);
    expect(stored['stale-selection']!.categoryEmoji, uncategorizedExpenseEmoji);

    expect(await reopened.remove(tea.id, confirmUsed: true), CategoryRemovalResult.removed);
    for (final category in defaults) {
      expect(await reopened.remove(category.id, confirmUsed: false), CategoryRemovalResult.removed);
    }
    expect(await reopened.load(), isEmpty);
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
