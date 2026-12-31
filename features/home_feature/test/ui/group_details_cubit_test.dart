import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';
import 'package:home_feature/src/ui/group/group_details_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _Groups extends Mock implements HomeGroupsInteractor {}

class _Expenses extends Mock implements GroupExpensesInteractor {}

class _Participants extends Mock implements GroupParticipantRepository {}

class _Sync extends Mock implements SyncMonitor {}

void main() {
  for (final switchAccount in [false, true]) {
    final scenario = switchAccount ? 'ignores the previous account' : 'reads the new participant order';
    test('participant save during refresh $scenario', () async {
      const original = HomeGroup(
        id: 1,
        stableId: 'trip',
        ownerId: 'a',
        name: 'Trip',
        emoji: 'T',
        currencyCode: 'UAH',
        participants: ['A', 'B'],
      );
      final refreshed = HomeGroup(
        id: 1,
        stableId: 'trip',
        ownerId: switchAccount ? 'b' : 'a',
        name: 'Updated',
        emoji: 'T',
        currencyCode: 'UAH',
        participants: ['B', 'A'],
        participantKeys: [1, 0],
      );
      final groups = _Groups();
      final expenses = _Expenses();
      final participants = _Participants();
      final sync = _Sync();
      final events = StreamController<SyncPhase>();
      addTearDown(events.close);
      when(() => sync.phase).thenReturn(SyncPhase.synced);
      when(() => sync.updates).thenAnswer((_) => events.stream);
      when(() => groups.getGroupById(1)).thenAnswer((_) async => const Right(original));
      when(() => groups.getGroupById(1, localOnly: true)).thenAnswer((_) async => Right(refreshed));
      when(() => expenses.load(original)).thenAnswer((_) async => const Right([]));
      when(() => expenses.load(refreshed, localOnly: true)).thenAnswer((_) async => const Right([]));
      final saving = Completer<bool>();
      when(() => participants.saveCurrentParticipant(original, 1)).thenAnswer((_) => saving.future);
      when(() => participants.readCurrentParticipant(original)).thenAnswer((_) async => null);
      when(() => participants.readCurrentParticipant(refreshed)).thenAnswer((_) async {
        if (switchAccount || !saving.isCompleted) return null;
        return 0;
      });
      final balances = GroupBalancesInteractor(participants: participants);
      final interactor = SyncInteractor(monitor: sync);
      final cubit = GroupDetailsCubit(interactor: groups, expenses: expenses, balances: balances, sync: interactor);
      addTearDown(cubit.close);
      await cubit.initialize(1);
      final selection = cubit.selectParticipant(1);
      final reloaded = cubit.stream.firstWhere((state) => state.group == refreshed);
      events.add(SyncPhase.synced);
      await reloaded;
      expect(cubit.state.savingParticipant, !switchAccount);
      saving.complete(true);
      await selection;
      expect(cubit.state.savingParticipant, isFalse);
      expect(cubit.state.currentParticipant, switchAccount ? null : 0);
    });
  }
}
