import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

T _success<T>(Either<ExpenseCategoriesFailure, T> result) =>
    result.getOrElse((failure) => throw StateError('Category operation failed: $failure'));

void main() {
  test('reports storage errors while unexpected errors still propagate', () async {
    final unavailable = BoxExpenseCategoriesRepository(
      groupsSource: BoxHomeGroupsSource(storeOpener: () async => throw ObjectBoxException('Test storage error')),
    );
    final result = await unavailable.load();
    expect(result.match((failure) => failure, (_) => null), ExpenseCategoriesFailure.storage);

    final unexpected = BoxExpenseCategoriesRepository(
      groupsSource: BoxHomeGroupsSource(storeOpener: () async => throw StateError('Test bug')),
    );
    await expectLater(unexpected.load(), throwsStateError);
  });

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

    final categories = BoxExpenseCategoriesRepository(groupsSource: writer);
    final defaults = _success(await categories.load());
    expect(defaults, isNotEmpty);
    expect(defaults.map((category) => category.id), everyElement(greaterThan(0)));
    _success(await categories.add(name: '  Coffee  ', emoji: '☕'));
    _success(await categories.add(name: 'Tea', emoji: '☕'));
    final withCustom = _success(await categories.load());
    final coffee = withCustom.singleWhere((category) => category.name == 'Coffee');
    final tea = withCustom.singleWhere((category) => category.name == 'Tea');
    final reordered = withCustom.reversed.map((category) => category.id).toList();
    _success(await categories.reorder(reordered));

    final invalidOrders = [
      reordered.skip(1).toList(),
      [reordered[1], ...reordered.skip(1)],
      [0, ...reordered.skip(1)],
    ];
    for (final order in invalidOrders) {
      final result = await categories.reorder(order);
      expect(result.match((failure) => failure, (_) => null), ExpenseCategoriesFailure.orderChanged);
      final current = await categories.load();
      final currentCategories = _success(current);
      final currentIds = currentCategories.map((category) => category.id);
      expect(currentIds, reordered);
    }

    final group = await writer.insert(
      HomeGroupRecord(stableId: 'trip', name: 'Trip', emoji: '🧳', currencyCode: 'UAH', participants: ['Alex']),
    );
    final savedGroup = const HomeGroupMapper().toDomain(group);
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
    final writeExpenses = BoxGroupExpensesSource(groups: writer);
    await writeExpenses.insert(savedGroup, expense('linked', coffee.id));
    await writeExpenses.insert(savedGroup, expense('same-emoji', tea.id));
    await writeExpenses.insert(savedGroup, expense('legacy', null));
    final unconfirmed = await categories.remove(coffee.id, confirmUsed: false);
    final unconfirmedResult = _success(unconfirmed);
    expect(unconfirmedResult, CategoryRemovalResult.confirmationRequired);

    final beforeRemoval = await writeExpenses.load(savedGroup);
    final linked = beforeRemoval.singleWhere((item) => item.stableId == 'linked');
    expect(linked.categoryId, coffee.id);
    await writer.close();

    final reopened = BoxExpenseCategoriesRepository(groupsSource: reader);
    final restored = await reopened.load();
    final restoredCategories = _success(restored);
    final restoredIds = restoredCategories.map((category) => category.id);
    expect(restoredIds, reordered);

    final confirmed = await reopened.remove(coffee.id, confirmUsed: true);
    final confirmedResult = _success(confirmed);
    expect(confirmedResult, CategoryRemovalResult.removed);
    final readExpenses = BoxGroupExpensesSource(groups: reader);
    await readExpenses.insert(savedGroup, expense('stale-selection', coffee.id));
    final records = await readExpenses.load(savedGroup);
    final stored = {for (final item in records) item.stableId: item};
    expect(stored['linked']!.categoryId, isNull);
    expect(stored['linked']!.categoryEmoji, uncategorizedExpenseEmoji);
    expect(stored['linked']!.amountInMinorUnits, 4199);
    expect(stored['linked']!.splitParticipantIndices, [0]);
    expect(stored['legacy']!.categoryEmoji, '☕');
    expect(stored['same-emoji']!.categoryId, tea.id);
    expect(stored['stale-selection']!.categoryId, isNull);
    expect(stored['stale-selection']!.categoryEmoji, uncategorizedExpenseEmoji);

    final teaRemoval = await reopened.remove(tea.id, confirmUsed: true);
    final teaResult = _success(teaRemoval);
    expect(teaResult, CategoryRemovalResult.removed);
    for (final category in defaults) {
      final removal = await reopened.remove(category.id, confirmUsed: false);
      final removalResult = _success(removal);
      expect(removalResult, CategoryRemovalResult.removed);
    }
    final remaining = await reopened.load();
    final remainingCategories = _success(remaining);
    expect(remainingCategories, isEmpty);
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
