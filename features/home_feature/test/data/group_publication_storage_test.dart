import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/objectbox.g.dart';
import 'package:home_feature/src/data/mapper/group_expense_mapper.dart';
import 'package:home_feature/src/data/mapper/home_group_mapper.dart';
import 'package:home_feature/src/data/mapper/shared_group_mapper.dart';
import 'package:home_feature/src/data/repository/box_expense_categories_repository.dart';
import 'package:home_feature/src/data/repository/group_expenses_repository_impl.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/repository/home_groups_repository_impl.dart';
import 'package:home_feature/src/data/source/group_expenses_source.dart';
import 'package:home_feature/src/data/source/home_groups_source.dart';
import 'package:home_feature/src/data/source/shared_groups_local_source.dart';
import 'package:home_feature/src/data/source/shared_groups_remote_source.dart';
import 'package:home_feature/src/domain/entity/group_edit.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';
import 'package:mocktail/mocktail.dart';

class _Database extends Mock implements RemoteDatabase {}

class _Categories extends Mock implements ExpenseCategoriesRepository {}

NewGroupExpense _coffeeExpense(int amount) {
  return NewGroupExpense(
    title: 'Coffee',
    categoryEmoji: 'Cup',
    amountInMinorUnits: amount,
    payerIndex: 0,
    date: DateTime(2026, 12, 10),
    splitIndices: [1],
  );
}

GroupSharingRepositoryImpl _sharing(
  RemoteDatabase database,
  BoxHomeGroupsSource source,
  ExpenseCategoriesRepository categories,
) {
  return GroupSharingRepositoryImpl(
    local: SharedGroupsLocalSource(groups: source),
    remote: SharedGroupsRemoteSource(database: database),
    categories: categories,
    groupsMapper: const HomeGroupMapper(),
    expensesMapper: const GroupExpenseMapper(),
    mapper: const SharedGroupMapper(),
    links: const GroupInviteLink(
      AuthConfiguration(
        url: 'https://project.supabase.co',
        publishableKey: 'sb_publishable_test',
        environment: EnvironmentType.dev,
      ),
    ),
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
    late GroupSharingRepositoryImpl sharing;

    setUp(() {
      database = _Database();
      when(() => database.currentUserId).thenReturn('owner');
      categories = _Categories();
      final source = BoxHomeGroupsSource();
      addTearDown(source.close);
      sharing = _sharing(database, source, categories);
    });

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
        const edit = PreparedGroupEdit(updatedGroup: sharedGroup, updatedIndices: {});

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
        final failure = result.swap().toNullable();
        final expectsConflict = kind == DatabaseFailureKind.conflict;

        expect(failure?.operationConflict, expectsConflict);
      });
    }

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
  });

  test('publication preserves history and identity on retry and hides the shared group on account change', () async {
    final directory = await Directory.systemTemp.createTemp('tricount-sharing-test-');
    final source = BoxHomeGroupsSource(storeOpener: () => Store(getObjectBoxModel(), directory: directory.path));
    final session = AuthSessionStore();
    addTearDown(() async {
      await session.close();
      await source.close();
      Store.removeDbFiles(directory.path);
      await directory.delete();
    });

    final database = _Database();
    String? account = 'owner';
    when(() => database.currentUserId).thenAnswer((_) => account);
    when(() => database.call(function: 'list_shared_groups', parameters: {})).thenAnswer((_) async => const Right([]));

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
    final sharing = _sharing(database, source, BoxExpenseCategoriesRepository(groupsSource: source));
    final groups = HomeGroupsRepositoryImpl(source: source, mapper: groupMapper, sharing: sharing, session: session);
    final expenses = GroupExpensesRepositoryImpl(
      source: BoxGroupExpensesSource(openDatabase: source.openDatabase),
      mapper: expenseMapper,
      sharing: sharing,
    );
    final created = await groups.create((name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['Alex', 'Sam']));
    final group = created.getOrElse((_) => throw StateError('Group not created'));
    final expense = _coffeeExpense(101);
    expect((await expenses.add(group, expense)).isRight(), isTrue);

    final failed = await sharing.createInvitation(group, 1);
    expect(failed, const Left<GroupSharingFailure, CreatedGroupInvitation>(GroupSharingFailure.connection));
    final storedPending = await source.getGroupById(group.id);
    expect(storedPending?.sharedAccountId, account);
    expect(storedPending?.isShared, isFalse);
    expect((await expenses.add(group, expense)).isLeft(), isTrue);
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
