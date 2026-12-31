import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/group_sync_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/model/group_expense_record.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/repository/group_sync.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/repository/live_group_sync.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/group_sync_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';
import 'package:home_feature/src/ui/home/home_analytics.dart';
import 'package:home_feature/src/ui/home/state/home_cubit.dart';
import 'package:mocktail/mocktail.dart';

import 'sharing_fixture.dart';

class _Analytics extends Mock implements HomeAnalytics {}

class _Database extends Mock implements RemoteDatabase {}

enum _PublicationScenario { confirmed, newEdit, offline, revoked, staleRevision, accountSwitch }

void main() {
  group('personal group outbox', () {
    late Directory directory;
    late BoxHomeGroupsSource source;
    late HomeGroupsRepositoryImpl groups;
    late GroupExpensesRepositoryImpl expenses;
    late BoxExpenseCategoriesRepository categories;
    late AuthSessionStore session;
    late _Database remote;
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
      remote = _Database();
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

    group('server reconciliation', () {
      late List<DatabaseRow> rows;
      late List<DatabaseRow> uploads;
      late Future<Either<DatabaseFailure, Object?>> Function(DatabaseRow) reply;

      late GroupSync worker;
      late GroupSyncSource local;

      void createWorker() {
        const sharedMapper = SharedGroupMapper();
        const mapper = GroupSyncMapper(groups: HomeGroupMapper(), shared: sharedMapper);
        local = GroupSyncSource(groups: source);
        worker = GroupSync(
          local: local,
          database: remote,
          categories: categories,
          mapper: mapper,
          sharedMapper: sharedMapper,
        );
      }

      LiveGroupSync liveSync() {
        final sharing = sharingFixture(remote, source, categories);
        final sync = LiveGroupSync(database: remote, worker: worker, sharing: sharing);
        addTearDown(sync.close);
        return sync;
      }

      void connect() {
        when(() => remote.watchSyncSignals('a')).thenAnswer((_) => const Stream.empty());
        createWorker();
        when(() => remote.call(function: 'list_personal_groups', parameters: {'p_account': 'a'}))
            .thenAnswer((_) async => Right(rows));
        when(
          () => remote.call(
            function: 'sync_personal_group',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((call) {
          final request = call.namedArguments[#parameters] as DatabaseRow;
          uploads.add(request);
          return reply(request);
        });
      }

      setUp(() {
        account = 'a';
        rows = [];
        uploads = [];
        reply = (_) async => const Right(1);
        connect();
      });

      Future<void> addExpense(HomeGroup group) async {
        final result = await expenses.add(group, expense);
        expect(result.isRight(), isTrue);
      }

      Future<SyncPhase> nextPhase(LiveGroupSync sync, SyncPhase expected) {
        final matching = sync.updates.firstWhere((phase) => phase == expected);
        return matching.timeout(const Duration(seconds: 8));
      }

      test('reconnect coalesces notifications and retries the same pending change', () async {
        await create();
        final feed = StreamController<bool>.broadcast();
        addTearDown(feed.close);
        when(() => remote.watchSyncSignals('a')).thenAnswer((_) => feed.stream);
        final sync = liveSync();
        final detach = sync.attach('a');
        final second = sync.attach('a');
        second();
        expect(feed.hasListener, isTrue);

        reply = (_) async => const Left(DatabaseFailure(DatabaseFailureKind.connection));
        final waiting = nextPhase(sync, SyncPhase.waiting);
        sync.retry();
        await waiting;
        final failedUpload = uploads.single;

        reply = (_) async => const Right(1);
        final completed = nextPhase(sync, SyncPhase.synced);
        feed.add(false);
        feed.add(true);
        feed.add(true);
        await completed;
        expect(uploads, [failedUpload, failedUpload]);

        detach();
        expect(feed.hasListener, isFalse);
        expect(sync.phase, SyncPhase.idle);
      });

      test('retry timer uploads offline work without a Realtime signal', () async {
        await create();
        final sync = liveSync();
        final detach = sync.attach('a');
        final completed = nextPhase(sync, SyncPhase.synced);
        reply = (_) async {
          if (uploads.length == 1) return const Left(DatabaseFailure(DatabaseFailureKind.connection));
          return const Right(1);
        };
        sync.retry();
        await completed;
        expect(uploads, hasLength(2));
        detach();
      });

      test('an old session cannot complete a pass after switching accounts', () async {
        await create();
        final sync = liveSync();
        final started = Completer<void>();
        final response = Completer<void>();
        reply = (_) async {
          started.complete();
          await response.future;
          return const Right(1);
        };
        final detach = sync.attach('a');
        sync.retry();
        await started.future;
        account = 'b';
        detach();
        response.complete();
        await Future<void>.delayed(Duration.zero);
        expect(sync.phase, SyncPhase.idle);
        account = 'a';
        final pending = await singlePendingGroup('a');
        expect(pending.syncRevision, 0);
      });

      test('server replacement requires confirmation for the exact pending edit', () async {
        final group = await create();
        final sync = liveSync();
        final detach = sync.attach('a');
        reply = (_) async => const Left(DatabaseFailure(DatabaseFailureKind.conflict));
        final conflict = nextPhase(sync, SyncPhase.conflict);
        sync.retry();
        await conflict;
        final firstConflict = sync.conflict;
        expect(firstConflict, isNotNull);
        final originalChoice = firstConflict!;
        final request = uploads.single;
        final payload = request['p_snapshot'] as DatabaseRow;
        final details = payload['group'] as DatabaseRow;
        rows.add({
          ...payload,
          'group': {...details, 'name': 'Other device'},
          'id': group.stableId,
          'revision': 1,
          'deleted': false,
          'change_id': 'other',
        });

        await addExpense(group);
        final changed = nextPhase(sync, SyncPhase.conflict);
        sync.acceptServer(originalChoice);
        await changed;
        final pending = await singlePendingGroup('a');
        expect(pending.name, 'Trip');
        expect(pending.pendingChangeId, isNot(originalChoice.changeId));

        final completed = nextPhase(sync, SyncPhase.synced);
        final latest = sync.conflict;
        expect(latest, isNotNull);
        sync.acceptServer(latest!);
        await completed;
        final restored = await source.getGroupById(group.id);
        expect(restored, isNotNull);
        final restoredGroup = restored!;
        expect(restoredGroup.name, 'Other device');
        expect(restoredGroup.pendingChangeId, '');
        expect(sync.conflict, isNull);
        detach();
      });

      test('connected retry continues for another group despite a conflict', () async {
        final first = await create();
        final second = await create();
        final feed = StreamController<bool>.broadcast();
        addTearDown(feed.close);
        when(() => remote.watchSyncSignals('a')).thenAnswer((_) => feed.stream);
        var attempts = 0;
        reply = (request) async {
          if (request['p_id'] == first.stableId) {
            return const Left(DatabaseFailure(DatabaseFailureKind.conflict));
          }
          expect(request['p_id'], second.stableId);
          attempts++;
          if (attempts == 1) return const Left(DatabaseFailure(DatabaseFailureKind.connection));
          return const Right(1);
        };
        final sync = liveSync();
        final detach = sync.attach('a');
        final initial = nextPhase(sync, SyncPhase.conflict);
        feed.add(true);
        await initial;
        expect(attempts, 1);

        await nextPhase(sync, SyncPhase.conflict);
        expect(attempts, 2);
        final pending = await singlePendingGroup('a');
        expect(pending.stableId, first.stableId);
        detach();
      });

      Completer<void> publishOnOtherDevice(HomeGroup group, _PublicationScenario scenario) {
        final row = <String, dynamic>{
          'id': group.stableId,
          'owner_id': 'a',
          'is_admin': true,
          'revision': 2,
          'name': 'Published',
          'emoji': 'T',
          'currency_code': 'UAH',
          'next_key': 2,
          'participants': [
            {'key': 0, 'name': 'A'},
            {'key': 1, 'name': 'B'},
          ],
        };
        final operation = <String, dynamic>{
          'id': 'coffee',
          'title': 'Coffee',
          'category_emoji': 'Cup',
          'payer_key': 0,
          'split_keys': [1],
          'day': '2026-12-01',
          'amount': 250,
          'currency_code': 'UAH',
        };
        reply = (_) async => const Left(DatabaseFailure(DatabaseFailureKind.conflict));
        when(() => remote.call(function: 'list_shared_groups', parameters: {})).thenAnswer((_) async => Right([row]));
        final switched = Completer<void>();
        final parameters = {'p_group_id': group.stableId};
        when(() => remote.call(function: 'get_shared_group', parameters: parameters)).thenAnswer((_) async {
          if (scenario == _PublicationScenario.staleRevision) return Right({...row, 'revision': 1});
          if (scenario == _PublicationScenario.revoked) {
            return const Left(DatabaseFailure(DatabaseFailureKind.permission));
          }
          return Right(row);
        });
        when(() => remote.call(function: 'load_shared_operations', parameters: parameters)).thenAnswer((_) async {
          if (scenario == _PublicationScenario.offline) {
            return const Left(DatabaseFailure(DatabaseFailureKind.connection));
          }
          if (scenario == _PublicationScenario.newEdit) await addExpense(group);
          if (scenario == _PublicationScenario.accountSwitch) {
            account = 'b';
            switched.complete();
          }
          return Right([operation]);
        });
        return switched;
      }

      for (final stale in [false, true]) {
        final outcome = stale ? 'rejects the earlier edit' : 'restores the confirmed deletion as shared';
        test('published tombstone: $outcome', () async {
          final group = await create();
          await addExpense(group);
          publishOnOtherDevice(group, _PublicationScenario.confirmed);
          if (!stale) await local.deletePersonalGroup(group);

          final sync = liveSync();
          final detach = sync.attach('a');
          addTearDown(detach);
          final initial = nextPhase(sync, SyncPhase.conflict);
          sync.retry();
          await initial;
          final choice = sync.conflict;
          expect(choice, isNotNull);

          if (stale) await local.deletePersonalGroup(group);
          final tombstone = await singlePendingGroup('a');
          expect(tombstone.deleted, isTrue);
          expect(tombstone.belongsTo('a'), isFalse);
          final changeId = tombstone.pendingChangeId;
          expect(changeId, isNotEmpty);
          final confirmation = choice!;
          if (stale) {
            expect(confirmation.changeId, isNot(changeId));
          } else {
            expect(confirmation.changeId, changeId);
          }

          final completed = sync.updates.firstWhere((phase) => phase != SyncPhase.syncing);
          sync.acceptServer(confirmation);
          final phase = await completed.timeout(const Duration(seconds: 3));
          final stored = await source.getGroupById(group.id);
          expect(stored, isNotNull);
          final record = stored!;
          if (stale) {
            expect(phase, SyncPhase.conflict);
            expect(record.deleted, isTrue);
            expect(record.pendingChangeId, changeId);
            expect(record.isShared, isFalse);
            expect(record.sharedOperations, isNull);
            return;
          }

          expect(phase, SyncPhase.synced);
          expect(record.deleted, isFalse);
          expect(record.isShared, isTrue);
          expect(record.belongsTo('a'), isTrue);
          expect(record.pendingChangeId, isEmpty);
          final shared = const HomeGroupMapper().toDomain(record);
          final result = await expenses.load(shared, localOnly: true);
          final operations = result.getOrElse((_) => throw StateError('Shared cache unavailable'));
          expect(operations.single.stableId, 'coffee');
        });
      }

      for (final scenario in _PublicationScenario.values) {
        test('personal group published elsewhere: ${scenario.name}', () async {
          final group = await create();
          if (scenario != _PublicationScenario.newEdit) await addExpense(group);
          final switched = publishOnOtherDevice(group, scenario);
          final sync = liveSync();
          final detach = sync.attach('a');
          final initial = nextPhase(sync, SyncPhase.conflict);
          sync.retry();
          await initial;
          final choice = sync.conflict;
          expect(choice, isNotNull);
          final completed = sync.updates.firstWhere((phase) => phase != SyncPhase.syncing);
          sync.acceptServer(choice!);
          if (scenario == _PublicationScenario.accountSwitch) {
            await switched.future.timeout(const Duration(seconds: 3));
            await Future<void>.delayed(Duration.zero);
            expect(account, 'b');
            account = 'a';
          } else {
            final phase = await completed.timeout(const Duration(seconds: 3));
            if (scenario == _PublicationScenario.confirmed) expect(phase, SyncPhase.synced);
          }
          detach();
          final stored = await source.getGroupById(group.id);
          expect(stored, isNotNull);
          final restored = stored!;
          final database = await source.openDatabase();
          final records = database.box<GroupExpenseRecord>();
          if (scenario == _PublicationScenario.confirmed) {
            expect(restored.isShared, isTrue);
            expect(restored.sharedOperations, contains('coffee'));
            expect(records.count(), 0);
          } else {
            expect(restored.isShared, isFalse);
            expect(restored.pendingChangeId, isNotEmpty);
            if (scenario == _PublicationScenario.newEdit) expect(restored.pendingChangeId, isNot(choice.changeId));
            expect(records.count(), 1);
          }
        });
      }

      test('opening Home after sign-in delivers guest history automatically', () async {
        account = null;
        final guest = await create();
        final added = await expenses.add(guest, expense);
        expect(added.isRight(), isTrue);
        expect(uploads, isEmpty);

        account = 'a';
        final repository = HomeGroupsRepositoryImpl(
          source: source,
          mapper: const HomeGroupMapper(),
          sharing: sharingFixture(remote, source, categories),
          session: session,
          sync: liveSync(),
        );
        final events = repository.watchGroups();
        final visible = events.map((result) => result.getOrElse((_) => throw StateError('Read failed')));
        final acknowledged = visible.firstWhere((list) {
          if (list.isEmpty) return false;
          return list.single.remoteState == GroupRemoteState.uploaded;
        });
        final saved = await acknowledged.timeout(const Duration(seconds: 5));
        expect(saved.single.stableId, guest.stableId);
        final request = uploads.single;
        expect(request['p_account'], 'a');
        final snapshot = request['p_snapshot'] as DatabaseRow;
        expect(snapshot['operations'], hasLength(1));
      });

      Future<void> expectSync({required bool success}) async {
        final completed = await worker.synchronize('a');
        expect(completed, success);
      }

      test('a lost response replays the same snapshot after restart', () async {
        final group = await create();
        await addCategorizedExpense(group);
        reply = (_) async => const Left(DatabaseFailure(DatabaseFailureKind.connection));
        await expectSync(success: false);

        await source.close();
        open();
        connect();
        reply = (_) async => const Right(1);
        await expectSync(success: true);
        expect(uploads, hasLength(2));
        expect(uploads.last, uploads.first);
        final queue = await source.pendingGroups('a');
        expect(queue, isEmpty);
      });

      test('a lost acknowledgement followed by an edit advances only the confirmed revision', () async {
        final group = await create();
        reply = (_) async => const Left(DatabaseFailure(DatabaseFailureKind.connection));
        await expectSync(success: false);
        final request = uploads.single;
        final original = request['p_snapshot'] as DatabaseRow;
        rows.add({
          ...original,
          'id': group.stableId,
          'revision': 1,
          'change_id': request['p_change'],
          'deleted': false,
        });
        await addExpense(group);
        reply = (_) async => const Right(2);
        await expectSync(success: true);
        final upload = uploads.last;
        final revision = upload['p_revision'];
        final snapshot = upload['p_snapshot'] as DatabaseRow;
        expect(revision, 1);
        expect(snapshot['operations'], hasLength(1));
        final pending = await source.pendingGroups('a');
        expect(pending, isEmpty);
      });

      test('an edit during upload keeps the next change on the acknowledged revision', () async {
        final group = await create();
        reply = (_) async {
          await addExpense(group);
          return const Right(1);
        };
        await expectSync(success: true);
        final pending = await singlePendingGroup('a');
        expect(pending.syncRevision, 1);
        final upload = uploads.single;
        final uploadedChangeId = upload['p_change'] as String;
        final pendingChangeId = pending.pendingChangeId;
        expect(pendingChangeId, isNotNull);
        expect(pendingChangeId, isNotEmpty);
        expect(pendingChangeId, isNot(uploadedChangeId));
      });

      test('an empty download after an account switch does not report success or upload', () async {
        await create();
        final before = await singlePendingGroup('a');
        final started = Completer<void>();
        final response = Completer<void>();
        when(() => remote.call(function: 'list_personal_groups', parameters: {'p_account': 'a'})).thenAnswer((_) async {
          started.complete();
          await response.future;
          return const Right([]);
        });

        final syncing = worker.synchronize('a');
        await started.future;
        account = 'b';
        response.complete();
        final completed = await syncing;

        expect(completed, isFalse);
        expect(uploads, isEmpty);
        account = 'a';
        final after = await singlePendingGroup('a');
        expect(after.pendingChangeId, before.pendingChangeId);
        expect(after.inFlightChangeId, isNull);
        expect(after.syncRevision, before.syncRevision);
      });

      test('a late response after switching accounts cannot acknowledge or download', () async {
        await create();
        reply = (_) async {
          account = 'b';
          return const Right(1);
        };
        await expectSync(success: false);
        account = 'a';
        final pending = await singlePendingGroup('a');
        expect(pending.syncRevision, 0);
      });

      test('a version conflict keeps local operations even when the server returns a tombstone', () async {
        final group = await create();
        await addExpense(group);
        rows.add({'id': group.stableId, 'revision': 2, 'deleted': true});
        reply = (_) async => const Left(DatabaseFailure(DatabaseFailureKind.conflict));
        await expectSync(success: false);
        final loaded = await expenses.load(group);
        final records = loaded.getOrElse((_) => throw StateError('Read failed'));
        expect(records.single.stableId, 'bus');
        final pending = await singlePendingGroup('a');
        expect(pending.syncRevision, 0);
      });

      test('pull restores participant keys, operations and categories then applies remote removals', () async {
        final group = await create();
        final categoryId = await addCategorizedExpense(group);
        await expectSync(success: true);
        final upload = uploads.single;
        final payload = upload['p_snapshot'] as DatabaseRow;
        final operations = payload['operations'] as List;
        final operation = operations.single as DatabaseRow;
        operation['id'] = 'another-operation';
        final row = <String, dynamic>{...payload, 'id': 'another-device', 'revision': 1, 'deleted': false};
        rows.add(row);
        await expectSync(success: true);
        final stream = groups.watchGroups();
        final result = await stream.first;
        final visible = result.getOrElse((_) => throw StateError('Read failed'));
        final imported = visible.firstWhere((item) => item.stableId == 'another-device');
        expect(imported.participantKeys, [0, 1]);
        final loaded = await expenses.load(imported);
        final records = loaded.getOrElse((_) => throw StateError('Read failed'));
        expect(records.single.categoryId, categoryId);
        expect(records.single.amountInMinorUnits, 321);

        rows[0] = {...row, 'revision': 2, 'operations': []};
        await expectSync(success: true);
        final cleared = await expenses.load(imported);
        final remaining = cleared.getOrElse((_) => throw StateError('Read failed'));
        expect(remaining, isEmpty);

        rows[0] = {'id': imported.stableId, 'revision': 3, 'deleted': true};
        await expectSync(success: true);
        final lookup = await groups.getGroupById(imported.id);
        expect(lookup.isRight(), isTrue);
        expect(lookup.toNullable(), isNull);
      });

      test('updating and removing a personal operation sends the new snapshot with its original identity', () async {
        final group = await create();
        await addExpense(group);
        await expectSync(success: true);
        final storage = BoxGroupExpensesSource(groups: source);
        final records = await storage.load(group);
        final operation = records.single;
        operation.amountInMinorUnits = 999;
        await storage.update(group, operation);

        reply = (_) async => const Right(2);
        await expectSync(success: true);
        final updateUpload = uploads.last;
        final changed = updateUpload['p_snapshot'] as DatabaseRow;
        final operations = changed['operations'] as List;
        final updated = operations.single as DatabaseRow;
        expect(updated['id'], 'bus');
        expect(updated['amount'], 999);

        await storage.remove(group, operation);
        reply = (_) async => const Right(3);
        await expectSync(success: true);
        final removalUpload = uploads.last;
        final cleared = removalUpload['p_snapshot'] as DatabaseRow;
        expect(cleared['operations'], isEmpty);
      });

      test('local deletion sends a tombstone and hides the group', () async {
        final group = await create();
        await local.deletePersonalGroup(group);
        await expectSync(success: true);
        final upload = uploads.single;
        final snapshot = upload['p_snapshot'];
        expect(snapshot, isNull);
        final stream = groups.watchGroups();
        final visible = await stream.first;
        final groupsAfterRemoval = visible.getOrElse((_) => throw StateError('Read failed'));
        expect(groupsAfterRemoval, isEmpty);
        final queue = await source.pendingGroups('a');
        expect(queue, isEmpty);
      });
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
