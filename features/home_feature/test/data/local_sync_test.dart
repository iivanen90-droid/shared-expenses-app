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
    late BoxExpenseCategoriesRepository categories;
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
      categories = BoxExpenseCategoriesRepository(groupsSource: source);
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
      final draft = (name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['A', 'B']);
      final saved = await groups.create(draft);
      return saved.getOrElse((_) => throw StateError('Create failed'));
    }

    Future<HomeGroupRecord> singlePendingGroup(String owner) async {
      final pending = await source.pendingGroups(owner);
      return pending.single;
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
      final stored = await source.getGroupById(guest.id);
      expect(stored?.ownerId, isEmpty);
    });

    test('a guest group and its history are claimed once and stay private after sign-out', () async {
      final guest = await create();
      final added = await expenses.add(guest, expense);
      expect(added.isRight(), isTrue);
      final pendingBeforeSignIn = await source.pendingGroups('a');
      expect(pendingBeforeSignIn, isEmpty);

      final events = groups.watchGroups();
      final updates = events.map((event) => event.getOrElse((_) => throw StateError('Watch failed')));
      final claimed = updates.firstWhere((list) {
        if (list.isEmpty) return false;
        final firstGroup = list.first;
        return firstGroup.ownerId == 'a';
      });
      await Future<void>.delayed(Duration.zero);
      account = 'a';
      session.update(AuthenticationStatus.signedIn);
      final claimedGroups = await claimed;
      final owned = claimedGroups.single;
      expect(owned.stableId, guest.stableId);
      final loaded = await expenses.load(owned);
      final savedExpenses = loaded.getOrElse((_) => throw StateError('Read failed'));
      final savedExpense = savedExpenses.single;
      expect(savedExpense.stableId, 'bus');

      final first = await singlePendingGroup('a');
      final repeatedWatch = groups.watchGroups();
      await repeatedWatch.first;
      final repeated = await singlePendingGroup('a');
      expect(repeated.pendingChangeId, first.pendingChangeId);

      for (final other in ['b', null]) {
        account = other;
        final groupEvents = groups.watchGroups();
        final event = await groupEvents.first;
        final visible = event.getOrElse((_) => throw StateError('Watch failed'));
        expect(visible, isEmpty);
        final lookup = await groups.getGroupById(owned.id);
        expect(lookup.isRight(), isTrue);
        expect(lookup.toNullable(), isNull);

        final read = await expenses.load(owned);
        expect(read.isLeft(), isTrue);
        final write = await expenses.add(owned, expense);
        expect(write.isLeft(), isTrue);
      }

      final staleRead = await expenses.load(guest);
      expect(staleRead.isLeft(), isTrue);
      final otherQueue = await source.pendingGroups('b');
      expect(otherQueue, isEmpty);
    });

    Future<int> addCategorizedExpense(HomeGroup group) async {
      final result = await categories.load();
      final catalog = result.getOrElse((_) => throw StateError('Category load failed'));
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
      final added = await expenses.add(group, linked);
      expect(added.isRight(), isTrue);
      return category.id;
    }

    test('removing a category respects ownership and queues the changed group', () async {
      account = 'a';
      final group = await create();
      final categoryId = await addCategorizedExpense(group);
      final snapshot = await singlePendingGroup('a');
      snapshot.remoteState = GroupRemoteState.uploaded.name;
      await source.updateRemoteState(snapshot);

      account = 'b';
      final denied = await categories.remove(categoryId, confirmUsed: true);
      expect(denied.isLeft(), isTrue);

      account = 'a';
      final beforeRemoval = await expenses.load(group);
      final originalExpenses = beforeRemoval.getOrElse((_) => throw StateError('Read failed'));
      final original = originalExpenses.single;
      expect(original.categoryId, categoryId);
      final unchangedQueue = await source.pendingGroups('a');
      expect(unchangedQueue, isEmpty);

      final removed = await categories.remove(categoryId, confirmUsed: true);
      expect(removed.isRight(), isTrue);
      final afterRemoval = await expenses.load(group);
      final records = afterRemoval.getOrElse((_) => throw StateError('Read failed'));
      final updated = records.single;
      expect(updated.categoryId, isNull);
      final pending = await singlePendingGroup('a');
      expect(pending.stableId, group.stableId);
    });

    test('category removal ignores unrelated groups with a different case-sensitive ID', () async {
      Future<HomeGroupRecord> insertGroup(String id) {
        final record = HomeGroupRecord(
          stableId: id,
          ownerId: account!,
          name: 'Trip',
          emoji: 'T',
          currencyCode: 'UAH',
          participants: ['A', 'B'],
        );
        return source.insert(record);
      }

      account = 'a';
      final personal = await insertGroup('trip');
      final group = const HomeGroupMapper().toDomain(personal);
      final categoryId = await addCategorizedExpense(group);
      account = 'b';
      final other = await insertGroup('TRIP');

      account = 'a';
      final removed = await categories.remove(categoryId, confirmUsed: true);
      expect(removed.isRight(), isTrue);
      final unchanged = await source.getGroupById(other.id);
      expect(unchanged?.pendingChangeId, other.pendingChangeId);
    });

    for (final duplicate in [false, true]) {
      final scenario = duplicate ? 'a duplicate ID masking a missing group' : 'a missing group';
      test('category removal preserves expenses with $scenario', () async {
        account = 'a';
        final retained = await create();
        final missing = await create();
        final categoryId = await addCategorizedExpense(retained);
        await addCategorizedExpense(missing);

        final database = await source.openDatabase();
        final box = database.box<HomeGroupRecord>();
        box.remove(missing.id);
        if (duplicate) {
          final copy = box.get(retained.id)!;
          copy.id = 0;
          box.put(copy, mode: PutMode.insert);
        }

        final result = await categories.remove(categoryId, confirmUsed: true);
        expect(result.isLeft(), isTrue);
        final loaded = await expenses.load(retained);
        final records = loaded.getOrElse((_) => throw StateError('Read failed'));
        expect(records.single.categoryId, categoryId);
      });
    }

    test('a late acknowledgement cannot erase a newer operation across restart', () async {
      account = 'a';
      final group = await create();
      final initial = await singlePendingGroup('a');
      expect(initial.pendingChangeId, isNotEmpty);

      final added = await expenses.add(group, expense);
      expect(added.isRight(), isTrue);
      final queued = await singlePendingGroup('a');
      final duplicate = await expenses.add(group, expense);
      expect(duplicate.isLeft(), isTrue);

      initial.remoteState = GroupRemoteState.uploaded.name;
      await source.updateRemoteState(initial);
      final changed = await singlePendingGroup('a');
      expect(changed.pendingChangeId, isNot(initial.pendingChangeId));
      expect(changed.pendingChangeId, queued.pendingChangeId);
      expect(changed.remoteState, GroupRemoteState.pending.name);

      await source.close();
      open();
      final retry = await singlePendingGroup('a');
      expect(retry.pendingChangeId, changed.pendingChangeId);
      final loaded = await expenses.load(group);
      final storedExpenses = loaded.getOrElse((_) => throw StateError('Read failed'));
      final stored = storedExpenses.single;
      expect(stored.stableId, 'bus');

      retry.remoteState = GroupRemoteState.uploaded.name;
      await source.updateRemoteState(retry);
      await source.updateRemoteState(retry);
      final acknowledged = await source.pendingGroups('a');
      expect(acknowledged, isEmpty);

      await source.close();
      open();
      final reopened = await source.pendingGroups('a');
      expect(reopened, isEmpty);
    });

    test('a legacy owned group is queued once and retains its identity', () async {
      final store = Store(getObjectBoxModel(), directory: directory.path);
      final legacy = HomeGroupRecord(
        stableId: 'legacy',
        name: 'Trip',
        emoji: 'T',
        currencyCode: 'UAH',
        ownerId: 'a',
        remoteState: GroupRemoteState.uploaded.name,
        participants: ['A', 'B'],
      );
      final box = store.box<HomeGroupRecord>();
      box.put(legacy);
      store.close();
      account = 'a';
      final migrated = await singlePendingGroup('a');
      expect(migrated.stableId, 'legacy');
      expect(migrated.pendingChangeId, isNotEmpty);

      await source.close();
      open();
      final reopened = await singlePendingGroup('a');
      expect(reopened.pendingChangeId, migrated.pendingChangeId);
    });
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
