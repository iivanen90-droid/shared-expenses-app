import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/home/home_analytics.dart';
import 'package:home_feature/src/ui/home/state/home_cubit.dart';
import 'package:mocktail/mocktail.dart';

import 'sharing_fixture.dart';

class _Analytics extends Mock implements HomeAnalytics {}

class _Database extends Mock implements RemoteDatabase {}

void main() {
  group('personal group outbox', () {
    late Directory directory;
    late BoxHomeGroupsSource source;
    late HomeGroupsRepositoryImpl groups;
    late GroupExpensesRepositoryImpl expenses;
    late AuthSessionStore session;
    String? account;
    var failNextOpen = false;

    void open() {
      source = BoxHomeGroupsSource(
        storeOpener: () {
          if (failNextOpen) {
            failNextOpen = false;
            throw ObjectBoxException('First open failed');
          }
          return Store(getObjectBoxModel(), directory: directory.path);
        },
        currentAccount: () => account,
      );
      final remote = _Database();
      when(() => remote.currentUserId).thenAnswer((_) => account);
      when(() => remote.call(function: 'list_shared_groups', parameters: {})).thenAnswer((_) async => const Right([]));
      final categories = BoxExpenseCategoriesRepository(groupsSource: source);
      final sharing = sharingFixture(remote, source, categories);
      groups = HomeGroupsRepositoryImpl(
        source: source,
        mapper: const HomeGroupMapper(),
        sharing: sharing,
        session: session,
      );
      expenses = GroupExpensesRepositoryImpl(
        source: BoxGroupExpensesSource(groups: source),
        mapper: const GroupExpenseMapper(),
        sharing: sharing,
      );
    }

    setUp(() async {
      account = null;
      directory = await Directory.systemTemp.createTemp('local-sync-');
      session = AuthSessionStore();
      open();
    });

    tearDown(() async {
      await session.close();
      await source.close();
      Store.removeDbFiles(directory.path);
      await directory.delete();
    });

    Future<HomeGroup> create() async {
      final saved = await groups.create((name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['A', 'B']));
      return saved.getOrElse((_) => throw StateError('Create failed'));
    }

    final expense = NewGroupExpense(
      title: 'Bus',
      categoryEmoji: 'B',
      payerIndex: 0,
      splitIndices: [0, 1],
      amountInMinorUnits: 101,
      date: DateTime(2026, 1, 1),
      operationId: 'bus',
    );

    test('Retry reopens ObjectBox after the initial open fails with a session listener', () async {
      account = 'a';
      failNextOpen = true;
      final interactor = HomeGroupsInteractorImpl(repository: groups);
      final cubit = HomeCubit(analytics: _Analytics(), interactor: interactor);
      addTearDown(cubit.close);

      final failed = cubit.stream.firstWhere((state) => state.status == HomeStatus.failed);
      cubit.initialize();
      await failed;
      await Future<void>.delayed(Duration.zero);

      final loaded = cubit.stream.firstWhere((state) => state.status == HomeStatus.loaded);
      cubit.retry();
      await loaded.timeout(const Duration(seconds: 5));
      expect(cubit.state.groups, isEmpty);
    });

    test('an account change before the transaction leaves the guest group unclaimed', () async {
      final guest = await create();
      account = 'stale';
      final pendingClaim = source.claimGuestGroups('stale');
      account = 'a';
      await pendingClaim;
      expect((await source.getGroupById(guest.id))?.ownerId, isEmpty);
    });

    test('a guest group and its history are claimed once and stay private after sign-out', () async {
      final guest = await create();
      expect((await expenses.add(guest, expense)).isRight(), isTrue);
      expect(await source.pendingGroups('a'), isEmpty);
      final updates = groups.watchGroups().map((event) => event.getOrElse((_) => throw StateError('Watch failed')));
      final claimed = updates.firstWhere((list) => list.isNotEmpty && list.first.ownerId == 'a');
      await Future<void>.delayed(Duration.zero);
      account = 'a';
      session.update(AuthenticationStatus.signedIn);
      final owned = (await claimed).single;
      expect(owned.stableId, guest.stableId);
      final loaded = await expenses.load(owned);
      expect(loaded.toNullable()?.single.stableId, 'bus');
      final first = (await source.pendingGroups('a')).single;
      await groups.watchGroups().first;
      expect((await source.pendingGroups('a')).single.pendingChangeId, first.pendingChangeId);

      for (final other in ['b', null]) {
        account = other;
        expect((await groups.watchGroups().first).toNullable(), isEmpty);
        expect((await groups.getGroupById(owned.id)).toNullable(), isNull);
        expect((await expenses.load(owned)).isLeft(), isTrue);
        expect((await expenses.add(owned, expense)).isLeft(), isTrue);
      }
      expect((await expenses.load(guest)).isLeft(), isTrue);
      expect(await source.pendingGroups('b'), isEmpty);
    });

    test('removing a category respects ownership and queues the changed group', () async {
      account = 'a';
      final group = await create();
      final categories = BoxExpenseCategoriesRepository(groupsSource: source);
      final catalog = (await categories.load()).toNullable()!;
      final category = catalog.first;
      final linked = NewGroupExpense(
        title: 'Travel',
        categoryEmoji: category.emoji,
        categoryId: category.id,
        payerIndex: 0,
        splitIndices: [1],
        amountInMinorUnits: 321,
        date: DateTime(2026, 1, 1),
      );
      expect((await expenses.add(group, linked)).isRight(), isTrue);
      final snapshot = (await source.pendingGroups('a')).single;
      snapshot.remoteState = 'uploaded';
      await source.updateRemoteState(snapshot);

      account = 'b';
      expect((await categories.remove(category.id, confirmUsed: true)).isLeft(), isTrue);
      account = 'a';
      expect((await expenses.load(group)).toNullable()?.single.categoryId, category.id);
      expect(await source.pendingGroups('a'), isEmpty);

      expect((await categories.remove(category.id, confirmUsed: true)).isRight(), isTrue);
      expect((await expenses.load(group)).toNullable()?.single.categoryId, isNull);
      expect((await source.pendingGroups('a')).single.stableId, group.stableId);
    });

    test('a late acknowledgement cannot erase a newer operation across restart', () async {
      account = 'a';
      final group = await create();
      final initial = (await source.pendingGroups('a')).single;
      expect(initial.pendingChangeId, isNotEmpty);
      expect((await expenses.add(group, expense)).isRight(), isTrue);
      final queued = (await source.pendingGroups('a')).single;
      expect((await expenses.add(group, expense)).isLeft(), isTrue);
      initial.remoteState = 'uploaded';
      await source.updateRemoteState(initial);
      final changed = (await source.pendingGroups('a')).single;
      expect(changed.pendingChangeId, isNot(initial.pendingChangeId));
      expect(changed.pendingChangeId, queued.pendingChangeId);
      expect(changed.remoteState, 'pending');
      await source.close();
      open();
      final retry = (await source.pendingGroups('a')).single;
      expect(retry.pendingChangeId, changed.pendingChangeId);
      expect((await expenses.load(group)).toNullable()?.single.stableId, 'bus');
      retry.remoteState = 'uploaded';
      await source.updateRemoteState(retry);
      await source.updateRemoteState(retry);
      expect(await source.pendingGroups('a'), isEmpty);
      await source.close();
      open();
      expect(await source.pendingGroups('a'), isEmpty);
    });

    test('a legacy owned group is queued once and retains its identity', () async {
      final store = Store(getObjectBoxModel(), directory: directory.path);
      final legacy = HomeGroupRecord(
        stableId: 'legacy',
        name: 'Trip',
        emoji: 'T',
        currencyCode: 'UAH',
        ownerId: 'a',
        remoteState: 'uploaded',
        participants: ['A', 'B'],
      );
      store.box<HomeGroupRecord>().put(legacy);
      store.close();
      account = 'a';
      final migrated = (await source.pendingGroups('a')).single;
      expect(migrated.stableId, 'legacy');
      expect(migrated.pendingChangeId, isNotEmpty);
      await source.close();
      open();
      expect((await source.pendingGroups('a')).single.pendingChangeId, migrated.pendingChangeId);
    });
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
