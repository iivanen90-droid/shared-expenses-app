import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/repository/sync_pass.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/group_insights.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';
import 'package:home_feature/src/domain/interactor/group_insights_interactor.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:mocktail/mocktail.dart';

import 'sharing_fixture.dart';

class _Database extends Mock implements RemoteDatabase {}

class _Categories extends Mock implements ExpenseCategoriesRepository {}

NewGroupExpense _coffeeExpense(int amount, {int? categoryId}) {
  return NewGroupExpense(
    title: 'Coffee',
    categoryId: categoryId,
    categoryEmoji: 'Cup',
    amountInMinorUnits: amount,
    payerIndex: 0,
    date: DateTime(2026, 12, 10),
    splitIndices: [1],
  );
}

void main() {
  const sharedGroup = HomeGroup(
    id: 1,
    stableId: 'trip',
    name: 'Trip',
    emoji: 'T',
    currencyCode: 'UAH',
    participants: ['Alex', 'Sam'],
    isShared: true,
    sharedAdmin: true,
    sharedAccountId: 'owner',
  );

  group('shared group requests', () {
    late _Database database;
    late _Categories categories;
    late BoxHomeGroupsSource source;
    late GroupSharingRepositoryImpl sharing;

    late Directory directory;
    late String account;

    void open() {
      source = BoxHomeGroupsSource(
        currentAccount: () => account,
        storeOpener: () => Store(getObjectBoxModel(), directory: directory.path),
      );
      sharing = sharingFixture(database, source, categories);
    }

    setUp(() async {
      database = _Database();
      account = 'owner';
      when(() => database.currentUserId).thenAnswer((_) => account);
      categories = _Categories();
      directory = await Directory.systemTemp.createTemp('shared-outbox-');
      open();
      addTearDown(() async {
        await source.close();
        Store.removeDbFiles(directory.path);
        await directory.delete();
      });
      final record = HomeGroupRecord(
        name: 'Trip',
        emoji: 'T',
        currencyCode: 'UAH',
        participants: ['Alex', 'Sam'],
        stableId: 'trip',
        sharedAccountId: 'owner',
        ownerId: 'owner',
        sharedAdmin: true,
        isShared: true,
      );
      record.sharedOperations = '[]';
      await source.insert(record);
    });

    DatabaseRow membership(int revision) => {
      'id': 'trip',
      'owner_id': 'owner',
      'is_admin': true,
      'revision': revision,
      'name': 'Trip',
      'emoji': 'T',
      'currency_code': 'UAH',
      'next_key': 2,
      'participants': [
        {'key': 0, 'name': 'Alex'},
        {'key': 1, 'name': 'Sam'},
      ],
    };

    const offline = Left<DatabaseFailure, Object?>(DatabaseFailure(DatabaseFailureKind.connection));
    const edit = PreparedGroupEdit(updatedGroup: sharedGroup, updatedIndices: {});

    for (final enqueue in [false, true]) {
      final outcome = enqueue ? 'protects a newly queued expense' : 'accepts the server version';
      test('confirming a shared edit conflict $outcome', () async {
        var online = false;
        final row = membership(1);
        row['name'] = 'Remote';
        when(
          () => database.call(
            function: 'edit_shared_group',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async {
          if (!online) return offline;
          return const Right({'status': 'conflict'});
        });
        when(() => database.call(function: 'list_shared_groups', parameters: {})).thenAnswer((_) async => Right([row]));
        when(
          () => database.call(
            function: 'get_shared_group',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => Right(row));
        when(
          () => database.call(
            function: 'load_shared_operations',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => const Right([]));

        final saved = await sharing.saveEdit(sharedGroup, edit);
        expect(saved.isRight(), isTrue);
        online = true;
        final first = SyncPass();
        await sharing.refreshGroups(pass: first);
        final conflict = first.conflict;
        expect(conflict, isNotNull);

        if (enqueue) {
          final expense = _coffeeExpense(100);
          final added = await sharing.addExpense(sharedGroup, expense);
          expect(added.isRight(), isTrue);
        }

        final confirmation = SyncPass(confirmed: conflict!);
        await sharing.refreshGroups(pass: confirmation);
        final stored = await source.getGroupById(sharedGroup.id);
        expect(stored, isNotNull);
        final storedGroup = stored!;
        if (enqueue) {
          expect(confirmation.blocked, isTrue);
          expect(storedGroup.name, 'Trip');
          expect(storedGroup.pendingChangeId, conflict.changeId);
          expect(storedGroup.queuedOperations, contains('Coffee'));
        } else {
          expect(confirmation.incomplete, isFalse);
          expect(storedGroup.name, 'Remote');
          expect(storedGroup.pendingChangeId, anyOf(isNull, isEmpty));
        }
      });
    }

    for (final detail in [false, true]) {
      final origin = detail ? 'detail' : 'list';
      test('a delayed $origin never replays a direct edit in flight', () async {
        final started = Completer<void>();
        final release = Completer<void>();
        final editing = Completer<void>();
        final commit = Completer<void>();
        final function = detail ? 'get_shared_group' : 'list_shared_groups';
        final old = membership(0);
        final updated = membership(1);
        updated['name'] = 'Updated';
        when(
          () => database.call(
            function: function,
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async {
          if (!started.isCompleted) started.complete();
          await release.future;
          if (detail) return Right(old);
          return Right([old]);
        });
        var requests = 0;
        when(
          () => database.call(
            function: 'edit_shared_group',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async {
          requests++;
          if (requests > 1) return const Right({'status': 'conflict'});
          editing.complete();
          await commit.future;
          return Right({'status': 'ok', 'group': updated});
        });

        final record = await source.getGroupById(sharedGroup.id);
        expect(record, isNotNull);
        final background = detail ? sharing.refreshGroup(record!) : sharing.refreshGroups();
        await started.future;
        final saving = sharing.saveEdit(sharedGroup, edit);
        await editing.future;
        release.complete();
        await background;
        commit.complete();
        final result = await saving;
        expect(requests, 1);
        final saved = result.getOrElse((_) => throw StateError('Direct edit failed'));
        expect(saved.name, 'Updated');
        final stored = await source.getGroupById(sharedGroup.id);
        expect(stored, isNotNull);
        final group = stored!;
        expect(group.sharedRevision, 1);
        expect(group.name, 'Updated');
        expect(group.pendingChangeId, isEmpty);
      });
    }

    test('a stale list entry retries without skipping the next group', () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final first = membership(0);
      final second = membership(1);
      second['id'] = 'other';
      second['name'] = 'Other';
      when(() => database.call(function: 'list_shared_groups', parameters: {})).thenAnswer((_) async {
        started.complete();
        await release.future;
        return Right([first, second]);
      });
      when(
        () => database.call(
          function: 'get_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => Right(membership(2)));
      when(
        () => database.call(
          function: 'load_shared_operations',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => const Right([]));

      final pass = SyncPass();
      final listing = sharing.refreshGroups(pass: pass);
      await started.future;
      final record = await source.getGroupById(sharedGroup.id);
      final refreshed = await sharing.refreshGroup(record!);
      expect(refreshed, isNotNull);
      expect(refreshed!.sharedRevision, 2);
      release.complete();
      await listing;

      final databaseStore = await source.openDatabase();
      final box = databaseStore.box<HomeGroupRecord>();
      final groups = box.getAll();
      final other = groups.singleWhere((group) => group.stableId == 'other');
      expect(other.name, 'Other');
      expect(other.sharedOperations, '[]');
      expect(pass.incomplete, isTrue);
      expect(pass.retryable, isTrue);
    });

    test('an offline edit cannot return a group after an account switch', () async {
      final started = Completer<void>();
      final response = Completer<void>();
      when(
        () => database.call(
          function: 'edit_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async {
        started.complete();
        await response.future;
        return offline;
      });

      final saving = sharing.saveEdit(sharedGroup, edit);
      await started.future;
      account = 'other';
      response.complete();

      final result = await saving;
      expect(result, const Left<GroupEditFailure, HomeGroup>(GroupEditFailure.unavailable));
    });

    test('switching accounts during replay stops conflict lookup and hides the old group', () async {
      final started = Completer<void>();
      final response = Completer<void>();
      var retrying = false;
      when(
        () => database.call(
          function: 'get_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => Right(membership(0)));
      when(
        () => database.call(
          function: 'edit_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async {
        if (!retrying) return offline;
        started.complete();
        await response.future;
        return const Right({'status': 'conflict'});
      });
      final saved = await sharing.saveEdit(sharedGroup, edit);
      expect(saved.isRight(), isTrue);
      final pending = await source.getGroupById(sharedGroup.id);
      retrying = true;
      final refreshing = sharing.refreshGroup(pending!);
      await started.future;
      account = 'other';
      response.complete();

      final refreshed = await refreshing;
      expect(refreshed, isNull);
      verify(
        () => database.call(
          function: 'get_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).called(1);
    });

    for (final single in [false, true]) {
      final request = single ? 'group' : 'membership list';
      test('a delayed $request cannot undo revocation, but a fresh membership restores access', () async {
        final started = Completer<void>();
        final response = Completer<void>();
        final row = membership(1);
        final memberships = <DatabaseRow>[];
        when(() => database.call(function: 'list_shared_groups', parameters: {})).thenAnswer((_) async {
          if (single || started.isCompleted) return Right(memberships);
          started.complete();
          await response.future;
          return Right([row]);
        });
        when(
          () => database.call(
            function: 'get_shared_group',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async {
          started.complete();
          await response.future;
          return Right(row);
        });
        when(
          () => database.call(
            function: 'load_shared_operations',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => const Right([]));
        when(
          () => database.call(
            function: 'add_shared_operation',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => offline);
        final expense = _coffeeExpense(101);
        final added = await sharing.addExpense(sharedGroup, expense);
        expect(added.isRight(), isTrue);
        final original = await source.getGroupById(sharedGroup.id);
        final queued = original!.queuedOperations;
        expect(queued, isNotEmpty);

        Future<HomeGroup?> delayedRefresh() async {
          if (single) return sharing.refreshGroup(original);
          await sharing.refreshGroups();
          return null;
        }

        final stale = delayedRefresh();
        await started.future;
        await sharing.refreshGroups();
        final revoked = await source.getGroupById(sharedGroup.id);
        expect(revoked, isNotNull);
        final hasAccessAfterRevocation = revoked!.belongsTo(account);
        expect(hasAccessAfterRevocation, isFalse);

        response.complete();
        final result = await stale;
        final hidden = await source.getGroupById(sharedGroup.id);
        expect(hidden, isNotNull);
        final hasAccessAfterResponse = hidden!.belongsTo(account);
        expect(hasAccessAfterResponse, isFalse);
        expect(result, isNull);
        expect(hidden.queuedOperations, queued);

        memberships.add(row);
        await sharing.refreshGroups();
        final restored = await source.getGroupById(sharedGroup.id);
        expect(restored, isNotNull);
        final hasRestoredAccess = restored!.belongsTo(account);
        expect(hasRestoredAccess, isTrue);
        expect(restored.queuedOperations, queued);
      });
    }

    test('revocation rejects a foreign group and ignores a late success after sign-out', () async {
      String? account = 'other';
      when(() => database.currentUserId).thenAnswer((_) => account);
      var calls = 0;
      when(
        () => database.call(
          function: 'revoke_group_invitations',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async {
        calls++;
        account = null;
        return const Right({'status': 'ok'});
      });
      final denied = await sharing.revokeInvitations(sharedGroup);
      expect(denied.isLeft(), isTrue);
      expect(calls, 0);
      account = 'owner';
      final late = await sharing.revokeInvitations(sharedGroup);
      expect(late.isLeft(), isTrue);
      expect(calls, 1);
    });

    const failures = {
      'history': GroupEditFailure.participantHasHistory,
      'occupied': GroupEditFailure.participantOccupied,
      'conflict': GroupEditFailure.conflict,
    };
    for (final entry in failures.entries) {
      test('group edit preserves the server reason: ${entry.key}', () async {
        when(
          () => database.call(
            function: 'edit_shared_group',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => Right({'status': entry.key}));

        final result = await sharing.saveEdit(sharedGroup, edit);

        expect(result, Left<GroupEditFailure, HomeGroup>(entry.value));
      });
    }

    for (final kind in [DatabaseFailureKind.conflict, DatabaseFailureKind.connection]) {
      test('adding a shared expense distinguishes ${kind.name}', () async {
        when(
          () => database.call(
            function: 'add_shared_operation',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => Left(DatabaseFailure(kind)));
        final expense = _coffeeExpense(100);

        final result = await sharing.addExpense(sharedGroup, expense);
        if (kind == DatabaseFailureKind.conflict) {
          final failureResult = result.swap();
          final failure = failureResult.toNullable();
          expect(failure?.operationConflict, isTrue);
          return;
        }

        expect(result.isRight(), isTrue);
        when(
          () => database.call(
            function: 'load_shared_operations',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => const Left(DatabaseFailure(DatabaseFailureKind.connection)));
        final loaded = await sharing.loadExpenses(sharedGroup);
        final cached = loaded.getOrElse((_) => throw StateError('Missing offline operation'));
        expect(cached.single.amountInMinorUnits, 100);
      });
    }

    for (final initialCache in [null, '[]']) {
      final scenario = initialCache == null ? 'first load' : 'refresh';
      test('a delayed $scenario preserves a concurrently confirmed operation offline', () async {
        if (initialCache == null) {
          final database = await source.openDatabase();
          final groups = database.box<HomeGroupRecord>();
          final stored = groups.get(sharedGroup.id)!;
          stored.sharedOperations = null;
          groups.put(stored, mode: PutMode.update);
        }

        final started = Completer<void>();
        final response = Completer<void>();
        when(
          () => database.call(
            function: 'load_shared_operations',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async {
          if (started.isCompleted) return offline;
          started.complete();
          await response.future;
          return const Right([]);
        });
        when(
          () => database.call(
            function: 'add_shared_operation',
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((_) async => const Right({'status': 'ok'}));

        final loading = sharing.loadExpenses(sharedGroup);
        await started.future;
        final expense = _coffeeExpense(101);
        final added = await sharing.addExpense(sharedGroup, expense);
        expect(added.isRight(), isTrue);
        response.complete();
        final loaded = await loading;
        final visible = loaded.getOrElse((_) => throw StateError('Missing operation'));
        expect(visible.single.amountInMinorUnits, 101);

        await source.close();
        open();
        final result = await sharing.loadExpenses(sharedGroup);
        final cached = result.getOrElse((_) => throw StateError('Missing offline cache'));
        expect(cached.single.amountInMinorUnits, 101);
      });
    }

    test('offline and confirmed expenses share one Insights category after restart', () async {
      const category = ExpenseCategory(id: 7, name: 'Coffee', emoji: 'Cup', isBuiltIn: false);
      when(categories.load).thenAnswer((_) async => const Right([category]));
      final uploads = <DatabaseRow>[];
      var online = false;
      when(
        () => database.call(
          function: 'add_shared_operation',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((call) async {
        final parameters = call.namedArguments[#parameters] as DatabaseRow;
        uploads.add(parameters['p_operation'] as DatabaseRow);
        if (!online) return offline;
        return const Right({'status': 'ok'});
      });
      final server = <DatabaseRow>[];
      when(
        () => database.call(
          function: 'load_shared_operations',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => server.isEmpty ? offline : Right(server));

      Future<void> checkInsights(int amount, {int? serverId}) async {
        final result = await sharing.loadExpenses(sharedGroup);
        final loaded = result.getOrElse((_) => throw StateError('Missing expenses'));
        final groups = HomeGroupsRepositoryImpl(source: source, mapper: const HomeGroupMapper(), sharing: sharing);
        final expenses = GroupExpensesRepositoryImpl(
          source: BoxGroupExpensesSource(groups: source),
          mapper: const GroupExpenseMapper(),
          sharing: sharing,
        );
        final insights = GroupInsightsInteractorImpl(groups: groups, expenses: expenses, categories: categories);
        final data = GroupInsightsData(currencyCode: 'UAH', expenses: loaded, categories: const []);
        final calculated = insights.calculate(data, const GroupInsightsPeriod.all());
        final summary = calculated.getOrElse((_) => throw StateError('Missing Insights'));
        final bucket = summary.categories.single;
        expect(bucket.category?.name, 'Coffee');
        expect(bucket.amount, amount);
        if (serverId != null) expect(bucket.category?.id, serverId);
      }

      final first = await sharing.addExpense(sharedGroup, _coffeeExpense(101, categoryId: 7));
      expect(first.isRight(), isTrue);
      await source.close();
      open();
      await checkInsights(101);

      online = true;
      final second = await sharing.addExpense(sharedGroup, _coffeeExpense(102, categoryId: 7));
      expect(second.isRight(), isTrue);
      await checkInsights(203);
      for (final operation in uploads) {
        server.add({
          ...operation,
          'category': {'id': 90, 'name': 'Coffee', 'emoji': 'Cup', 'is_built_in': false},
        });
        await checkInsights(203, serverId: 90);
      }
    });

    test('a queued shared operation survives restart, is replayed once and disappears on revocation', () async {
      final attempts = <DatabaseRow>[];
      when(
        () => database.call(
          function: 'add_shared_operation',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((call) async {
        final parameters = call.namedArguments[#parameters] as DatabaseRow;
        attempts.add(parameters['p_operation'] as DatabaseRow);
        if (attempts.length == 1) return offline;
        return const Right({'status': 'ok'});
      });
      final expense = _coffeeExpense(101);
      final added = await sharing.addExpense(sharedGroup, expense);
      expect(added.isRight(), isTrue);
      await source.close();
      open();

      final row = membership(1);
      final memberships = [row];
      when(() => database.call(function: 'list_shared_groups', parameters: {}))
          .thenAnswer((_) async => Right(memberships));
      when(
        () => database.call(
          function: 'load_shared_operations',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => Right([attempts.first]));
      await sharing.refreshGroups();
      await sharing.refreshGroups();
      expect(attempts, hasLength(2));
      expect(attempts.last, attempts.first);
      final stored = await source.getGroupById(1);
      expect(stored?.queuedOperations, '[]');

      memberships.clear();
      await sharing.refreshGroups();
      final revoked = await source.getGroupById(1);
      expect(revoked, isNotNull);
      final hasAccess = revoked!.belongsTo('owner');
      expect(hasAccess, isFalse);
      expect(revoked.sharedOperations, isNull);
    });

    test('an offline owner edit is saved locally and retried before loading operations', () async {
      final row = membership(0);
      var connected = false;
      when(
        () => database.call(
          function: 'get_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => Right(row));
      when(
        () => database.call(
          function: 'edit_shared_group',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((call) async {
        if (!connected) return offline;
        final request = call.namedArguments[#parameters] as DatabaseRow;
        final details = request['p_group'] as DatabaseRow;
        return Right({
          'status': 'ok',
          'group': {...row, ...details, 'revision': 1},
        });
      });
      const updated = HomeGroup(
        id: 1,
        stableId: 'trip',
        name: 'Updated',
        emoji: 'T',
        currencyCode: 'UAH',
        participants: ['Alex', 'Sam'],
        isShared: true,
        sharedAccountId: 'owner',
      );
      const edit = PreparedGroupEdit(updatedGroup: updated, updatedIndices: {});
      final result = await sharing.saveEdit(sharedGroup, edit);
      final savedGroup = result.getOrElse((_) => throw StateError('Edit failed'));
      expect(savedGroup.name, 'Updated');
      await source.close();
      open();
      final pending = await source.getGroupById(1);
      expect(pending?.pendingChangeId, isNotEmpty);

      connected = true;
      final refreshed = await sharing.refreshGroup(pending!);
      expect(refreshed?.name, 'Updated');
      expect(refreshed?.sharedRevision, 1);
      final stored = await source.getGroupById(1);
      expect(stored?.pendingChangeId, '');
    });

    test('uncategorized expenses and transfers skip the category catalog', () async {
      when(
        () => database.call(
          function: 'add_shared_operation',
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async => const Right({'status': 'ok'}));

      for (final recipient in <int?>[null, 1]) {
        final expense = NewGroupExpense(
          title: 'Payment',
          categoryEmoji: '',
          amountInMinorUnits: 101,
          payerIndex: 0,
          date: DateTime(2026, 12, 10),
          splitIndices: recipient == null ? [1] : [],
          transferRecipientIndex: recipient,
        );
        final result = await sharing.addExpense(sharedGroup, expense);
        expect(result.isRight(), isTrue);
      }
      verifyNever(categories.load);
    });
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');

  for (final stage in ['categories', 'database']) {
    test('account switch during $stage leaves the guest group unchanged', () async {
      final directory = await Directory.systemTemp.createTemp('publication-switch-');
      final store = Store(getObjectBoxModel(), directory: directory.path);
      final box = store.box<HomeGroupRecord>();
      final guest = HomeGroupRecord(
        stableId: 'guest',
        name: 'Trip',
        emoji: 'T',
        currencyCode: 'UAH',
        participants: ['Alex'],
        pendingChangeId: '',
      );
      final id = box.put(guest);
      final group = const HomeGroupMapper().toDomain(guest);
      final waiting = Completer<void>();
      final resume = Completer<void>();
      var account = 'owner';
      var opened = false;
      final source = BoxHomeGroupsSource(
        currentAccount: () => account,
        storeOpener: () async {
          opened = true;
          if (stage == 'database') {
            waiting.complete();
            await resume.future;
          }
          return store;
        },
      );
      addTearDown(() async {
        await source.close();
        if (!opened) store.close();
        Store.removeDbFiles(directory.path);
        await directory.delete();
      });
      final database = _Database();
      when(() => database.currentUserId).thenAnswer((_) => account);
      final categories = _Categories();
      when(() => categories.load()).thenAnswer((_) async {
        if (stage == 'categories') {
          waiting.complete();
          await resume.future;
        }
        return const Right([]);
      });
      final sharing = sharingFixture(database, source, categories);

      final publication = sharing.createInvitation(group, null);
      await waiting.future;
      account = 'other';
      resume.complete();
      final result = await publication;

      expect(result.isLeft(), isTrue);
      final stored = box.get(id)!;
      expect(stored.ownerId, isEmpty);
      expect(stored.sharedAccountId, isEmpty);
      expect(stored.remoteState, guest.remoteState);
      expect(stored.pendingChangeId, isEmpty);
      expect(opened, stage == 'database');
      verifyNever(
        () => database.call(
          function: 'create_group_invitation',
          parameters: any(named: 'parameters'),
        ),
      );
    }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
  }

  test('publication preserves history and identity on retry and hides the shared group on account change', () async {
    final directory = await Directory.systemTemp.createTemp('tricount-sharing-test-');
    String? account = 'owner';
    final source = BoxHomeGroupsSource(
      currentAccount: () => account,
      storeOpener: () => Store(getObjectBoxModel(), directory: directory.path),
    );
    final session = AuthSessionStore();
    addTearDown(() async {
      await session.close();
      await source.close();
      Store.removeDbFiles(directory.path);
      await directory.delete();
    });

    final database = _Database();
    when(() => database.currentUserId).thenAnswer((_) => account);
    when(() => database.call(function: 'list_shared_groups', parameters: {}))
        .thenAnswer((_) async => const Left(DatabaseFailure(DatabaseFailureKind.connection)));

    var attempts = 0;
    List<DatabaseRow>? publishedOperations;
    when(
      () => database.call(
        function: 'create_group_invitation',
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((invocation) async {
      final parameters = invocation.namedArguments[#parameters] as DatabaseRow;
      final snapshot = parameters['p_group'] as DatabaseRow;
      publishedOperations = (parameters['p_operations'] as List).cast<DatabaseRow>();
      attempts++;
      if (attempts == 1) return const Left(DatabaseFailure(DatabaseFailureKind.connection));

      final sharedGroup = {
        ...snapshot,
        'id': parameters['p_group_id'],
        'owner_id': 'owner',
        'is_admin': true,
        'revision': 1,
        'member_key': null,
      };
      return Right({'status': 'ok', 'token': 'a' * 64, 'expires_at': '2027-01-01T00:00:00Z', 'group': sharedGroup});
    });

    const groupMapper = HomeGroupMapper();
    const expenseMapper = GroupExpenseMapper();
    final categories = BoxExpenseCategoriesRepository(groupsSource: source);
    final sharing = sharingFixture(database, source, categories);
    final groups = HomeGroupsRepositoryImpl(source: source, mapper: groupMapper, sharing: sharing, session: session);
    final expenseSource = BoxGroupExpensesSource(groups: source);
    final expenses = GroupExpensesRepositoryImpl(source: expenseSource, mapper: expenseMapper, sharing: sharing);
    final created = await groups.create((name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['Alex', 'Sam']));
    final group = created.getOrElse((_) => throw StateError('Group not created'));
    final expense = _coffeeExpense(101);
    final added = await expenses.add(group, expense);
    expect(added.isRight(), isTrue);

    final failed = await sharing.createInvitation(group, 1);
    expect(failed, const Left<GroupSharingFailure, CreatedGroupInvitation>(GroupSharingFailure.connection));
    final storedPending = await source.getGroupById(group.id);
    expect(storedPending?.sharedAccountId, account);
    expect(storedPending?.isShared, isFalse);
    final blocked = await expenses.add(group, expense);
    expect(blocked.isLeft(), isTrue);
    final history = await expenseSource.load(group);
    expect(history.single.amountInMinorUnits, 101);
    final firstOperations = publishedOperations;

    final retried = await sharing.createInvitation(group, 1);
    final published = retried.getOrElse((_) => throw StateError('Publication failed'));
    expect(published.group.id, group.id);
    expect(published.group.isShared, isTrue);
    expect(published.group.sharedRevision, 1);
    expect(published.invitation.expiresAt, DateTime.utc(2027));
    expect(publishedOperations, firstOperations);

    final operation = publishedOperations?.single;
    expect(operation?['amount'], 101);
    expect(operation?['split_keys'], [1]);
    final stored = await source.getGroupById(group.id);
    expect(stored?.id, group.id);
    expect(stored?.isShared, isTrue);

    final rows = <DatabaseRow>[];
    final delayed = Completer<Either<DatabaseFailure, Object?>>();
    var delayNext = true;
    when(
      () => database.call(
        function: 'load_shared_operations',
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((_) async {
      if (delayNext) {
        delayNext = false;
        return delayed.future;
      }
      return Right(rows);
    });
    final shared = published.group;
    final older = sharing.loadExpenses(shared);
    final partial = await sharing.loadExpenses(shared);
    expect(partial.isRight(), isTrue);
    final retained = await expenseSource.load(shared);
    expect(retained.single.stableId, history.single.stableId);

    final publishedRow = publishedOperations!.single;
    rows.add({...publishedRow, 'amount': 999});
    final different = await sharing.loadExpenses(shared);
    expect(different.isRight(), isTrue);
    final mismatched = await expenseSource.load(shared);
    expect(mismatched.single.amountInMinorUnits, 101);
    delayed.complete(Right([publishedRow]));
    final stale = await older;
    expect(stale.isRight(), isTrue);
    final afterStale = await expenseSource.load(shared);
    expect(afterStale, hasLength(1));

    rows[0] = {...publishedRow, 'payer_key': 1};
    final changedPayer = await sharing.loadExpenses(shared);
    expect(changedPayer.isRight(), isTrue);
    final afterMismatch = await expenseSource.load(shared);
    expect(afterMismatch, hasLength(1));

    rows[0] = publishedRow;
    account = 'another-account';
    final denied = await sharing.loadExpenses(shared);
    expect(denied.isLeft(), isTrue);
    account = 'owner';
    final beforeLoad = await expenseSource.load(shared);
    expect(beforeLoad, hasLength(1));

    final loaded = await sharing.loadExpenses(shared);
    final confirmed = loaded.getOrElse((_) => throw StateError('History unavailable'));
    expect(confirmed.single.amountInMinorUnits, 101);
    final remaining = await expenseSource.load(shared);
    expect(remaining, isEmpty);
    when(
      () => database.call(
        function: 'load_shared_operations',
        parameters: any(named: 'parameters'),
      ),
    ).thenAnswer((_) async => const Left(DatabaseFailure(DatabaseFailureKind.connection)));
    final cached = await sharing.loadExpenses(shared);
    final offlineExpenses = cached.getOrElse((_) => throw StateError('Missing cache'));
    expect(offlineExpenses.single.stableId, history.single.stableId);

    Future<List<HomeGroup>> loadVisibleGroups() async {
      final result = await groups.watchGroups().first;
      return result.getOrElse((_) {
        throw StateError('Groups unavailable');
      });
    }

    final visibleGroups = await loadVisibleGroups();
    final visibleIds = visibleGroups.map((item) => item.id);
    expect(visibleIds, [group.id]);

    account = 'another-account';
    final hiddenGroups = await loadVisibleGroups();
    expect(hiddenGroups, isEmpty);

    final result = await groups.getGroupById(group.id);
    final foundGroup = result.getOrElse((_) {
      throw StateError('Group lookup failed');
    });
    expect(foundGroup, isNull);
  }, skip: Platform.environment['TRICOUNT_TEST_OBJECTBOX'] != '1');
}
