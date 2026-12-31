import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/group_insights.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_insights_interactor.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_cubit.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_state.dart';
import 'package:mocktail/mocktail.dart';

class _Monitor extends Mock implements SyncMonitor {}

class _Groups extends Mock implements HomeGroupsRepository {}

class _Expenses extends Mock implements GroupExpensesRepository {}

class _Categories extends Mock implements ExpenseCategoriesRepository {}

const _group = HomeGroup(id: 1, name: 'Trip', emoji: 'Trip', currencyCode: 'UAH', participants: ['Alex', 'Sam']);
const _categories = [
  ExpenseCategory(id: 1, name: 'Coffee', emoji: 'Cup', isBuiltIn: false),
  ExpenseCategory(id: 2, name: 'Tea', emoji: 'Cup', isBuiltIn: false),
];

GroupExpense _expense(DateTime date, int amount, {int? categoryId, int? recipient, String currency = 'UAH'}) =>
    GroupExpense(
      stableId: 'expense',
      categoryEmoji: 'Cup',
      categoryId: categoryId,
      title: 'Expense',
      payer: 'Alex',
      payerIndex: 0,
      splitParticipantIndices: recipient == null ? [1] : [],
      occurredAt: date,
      amountInMinorUnits: amount,
      currencyCode: currency,
      transferRecipientIndex: recipient,
    );

GroupInsightsData _data(List<GroupExpense> expenses) =>
    GroupInsightsData(currencyCode: 'UAH', expenses: expenses, categories: _categories);

void main() {
  late _Groups groups;
  late _Expenses expenses;
  late _Categories categories;
  late GroupInsightsInteractorImpl interactor;

  setUp(() {
    groups = _Groups();
    expenses = _Expenses();
    categories = _Categories();
    interactor = GroupInsightsInteractorImpl(groups: groups, expenses: expenses, categories: categories);
  });

  GroupInsightsCubit createCubit({SyncInteractor? sync}) {
    when(() => groups.getGroupById(1)).thenAnswer((_) async => const Right(_group));

    final cubit = GroupInsightsCubit(interactor: interactor, sync: sync);
    addTearDown(cubit.close);
    return cubit;
  }

  test('calendar periods include both boundaries and move across leap months and years', () {
    final february = GroupInsightsPeriod.month(DateTime(2024, 2, 16));
    expect(february.contains(DateTime(2024, 2, 1)), isTrue);
    expect(february.contains(DateTime(2024, 2, 29, 23, 59)), isTrue);
    expect(february.contains(DateTime(2024, 3, 1)), isFalse);
    expect(february.move(1).start, DateTime.utc(2024, 3));
    expect(february.move(-1).start, DateTime.utc(2024, 1));

    final december = GroupInsightsPeriod.month(DateTime(2024, 12));
    expect(december.move(1).start, DateTime.utc(2025, 1));
    final year = GroupInsightsPeriod.year(DateTime(2024, 6));
    expect(year.contains(DateTime(2024, 12, 31, 23, 59)), isTrue);
    expect(year.move(-1).start, DateTime.utc(2023));

    final custom = GroupInsightsPeriod.custom(DateTime(2024, 2, 29), DateTime(2024, 3, 1));
    expect(custom.contains(DateTime(2024, 2, 29)), isTrue);
    expect(custom.contains(DateTime(2024, 3, 1, 23, 59)), isTrue);
    expect(custom.contains(DateTime(2024, 3, 2)), isFalse);
    expect(custom.canNavigate, isFalse);
  });

  test('exact totals group by category identity and exclude transfers and dates outside the period', () {
    final first = DateTime(2024, 2, 1);
    final last = DateTime(2024, 2, 29);
    final data = _data([
      _expense(first, 101, categoryId: 1),
      _expense(last, 99, categoryId: 1),
      _expense(first, 300, categoryId: 2),
      _expense(last, 500),
      _expense(last, 100, categoryId: 99),
      _expense(first, 10000, recipient: 1),
      _expense(DateTime(2024, 3, 1), 1000, categoryId: 1),
    ]);

    final result = interactor.calculate(data, GroupInsightsPeriod.month(first));
    final summary = result.getOrElse((_) => throw StateError('Calculation failed'));
    expect(summary.total, 1100);
    expect(summary.currencyCode, 'UAH');
    final totals = summary.categories.map((item) => (item.category?.id, item.amount));
    expect(totals, [(null, 600), (2, 300), (1, 200)]);
  });

  test('empty periods and transfers-only periods return zero with no categories', () {
    final date = DateTime(2024, 2, 1);
    final cases = <GroupInsightsPeriod, GroupInsightsData>{
      const GroupInsightsPeriod.all(): _data([_expense(date, 800, recipient: 1)]),
      GroupInsightsPeriod.month(DateTime(2024, 3)): _data([_expense(date, 800)]),
    };

    for (final entry in cases.entries) {
      final result = interactor.calculate(entry.value, entry.key);
      final summary = result.getOrElse((_) => throw StateError('Calculation failed'));

      expect(summary.total, 0);
      expect(summary.categories, isEmpty);
    }
  });

  test('mixed currencies and sums outside the exact range are rejected', () {
    final date = DateTime(2024, 2, 1);
    const period = GroupInsightsPeriod.all();
    final invalidCases = {
      'different currency': _data([_expense(date, 100, currency: 'USD')]),
      'amount overflow': _data([_expense(date, maxExactMinorUnits), _expense(date, 1)]),
    };

    for (final entry in invalidCases.entries) {
      final result = interactor.calculate(entry.value, period);

      expect(
        result,
        const Left<GroupInsightsFailure, GroupInsights>(GroupInsightsFailure.invalidAmounts),
        reason: entry.key,
      );
    }

    final exact = _data([_expense(date, maxExactMinorUnits)]);

    final result = interactor.calculate(exact, period);
    final summary = result.getOrElse((_) => throw StateError('Calculation failed'));

    expect(summary.total, maxExactMinorUnits);
  });

  test('Cubit defaults to current month and updates totals for year, all and a custom inclusive range', () async {
    final now = DateTime.now();
    final current = DateTime(now.year, now.month);
    final previousYear = DateTime(now.year - 1, 12, 31);
    final savedExpenses = [_expense(current, 100), _expense(previousYear, 200)];
    when(() => expenses.load(_group)).thenAnswer((_) async => Right(savedExpenses));
    when(categories.load).thenAnswer((_) async => const Right(_categories));

    final cubit = createCubit();
    await cubit.initialize(1);
    expect(cubit.state.period.mode, InsightsPeriodMode.month);
    expect(cubit.state.summary?.total, 100);

    cubit.movePeriod(-1);
    final previousMonth = DateTime.utc(now.year, now.month - 1);
    expect(cubit.state.period.start, previousMonth);
    cubit.movePeriod(1);
    cubit.selectMode(InsightsPeriodMode.year);
    expect(cubit.state.summary?.total, 100);
    cubit.selectMode(InsightsPeriodMode.all);
    expect(cubit.state.summary?.total, 300);
    cubit.selectRange(previousYear, previousYear);
    expect(cubit.state.period.mode, InsightsPeriodMode.custom);
    expect(cubit.state.summary?.total, 200);
    verify(() => expenses.load(_group)).called(1);
  });

  test('sync reloads Insights without losing the chosen period and clears revoked data', () async {
    final events = StreamController<SyncPhase>.broadcast();
    addTearDown(events.close);
    final sync = _Monitor();
    when(() => sync.phase).thenReturn(SyncPhase.synced);
    when(() => sync.updates).thenAnswer((_) => events.stream);
    final interactor = SyncInteractor(monitor: sync);
    final cubit = createCubit(sync: interactor);
    final date = DateTime(2024, 2, 5);
    var amount = 100;
    when(() => expenses.load(_group)).thenAnswer((_) async => Right([_expense(date, amount)]));
    when(categories.load).thenAnswer((_) async => const Right(_categories));
    await cubit.initialize(1);
    cubit.selectRange(date, date);
    expect(cubit.state.summary?.total, 100);

    when(() => groups.getGroupById(1, localOnly: true)).thenAnswer((_) async => const Right(_group));
    when(() => expenses.load(_group, localOnly: true)).thenAnswer((_) async => Right([_expense(date, amount)]));
    amount = 200;
    final refreshed = cubit.stream.first;
    events.add(SyncPhase.synced);
    final state = await refreshed;
    expect(state.period.mode, InsightsPeriodMode.custom);
    expect(state.summary?.total, 200);

    when(() => groups.getGroupById(1, localOnly: true)).thenAnswer((_) async => const Right(null));
    final revoked = cubit.stream.first;
    events.add(SyncPhase.synced);
    final hidden = await revoked;
    expect(hidden.status, GroupInsightsStatus.loadFailed);
    expect(hidden.summary, isNull);
  });

  test('Cubit retries after category loading fails', () async {
    when(() => expenses.load(_group)).thenAnswer((_) async => const Right([]));
    when(categories.load).thenAnswer((_) async => const Left(ExpenseCategoriesFailure.storage));

    final cubit = createCubit();
    await cubit.initialize(1);
    expect(cubit.state.status, GroupInsightsStatus.loadFailed);

    when(categories.load).thenAnswer((_) async => const Right(_categories));
    await cubit.initialize(1);
    expect(cubit.state.status, GroupInsightsStatus.ready);
    expect(cubit.state.summary?.total, 0);
  });
}
