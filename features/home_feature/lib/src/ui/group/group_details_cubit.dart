import 'dart:async';

import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/ui/group/group_details_state.dart';

final class GroupDetailsCubit extends SafeCubitWrapper<GroupDetailsState> {
  GroupDetailsCubit({required this._interactor, required this._expenses, required this._balances, this._sync})
    : super(const GroupDetailsState());

  final HomeGroupsInteractor _interactor;
  final GroupExpensesInteractor _expenses;
  final GroupBalancesInteractor _balances;

  final SyncInteractor? _sync;
  StreamSubscription<SyncStatus>? _subscription;
  int _generation = 0;
  int _selectionGeneration = 0;

  bool _sameGroup(HomeGroup? current, HomeGroup expected) {
    if (current == null) return false;
    if (current.id != expected.id) return false;
    if (current.stableId != expected.stableId) return false;
    if (current.ownerId != expected.ownerId) return false;
    return current.sharedAccountId == expected.sharedAccountId;
  }

  @override
  Future<void> close() async {
    _generation++;
    _selectionGeneration++;
    await _subscription?.cancel();
    await super.close();
  }

  Future<void> initialize(int groupId) {
    final sync = _sync;
    if (_subscription == null && sync != null) {
      final updates = sync.watch();
      _subscription = updates.listen((status) {
        final phase = status.phase;
        if (phase == SyncPhase.syncing) return;
        final reset = phase == SyncPhase.idle;
        final loading = _load(groupId, reset: reset);
        unawaited(loading);
      });
    }
    return _load(groupId, reset: true);
  }

  Future<void> _load(int groupId, {required bool reset}) async {
    final generation = ++_generation;
    if (reset) {
      _selectionGeneration++;
      emit(const GroupDetailsState());
    }
    final result = await _interactor.getGroupById(groupId, localOnly: !reset);
    if (_generation != generation) return;

    if (result.isLeft()) {
      emit(const GroupDetailsState(status: GroupDetailsStatus.failed));
      return;
    }

    final group = result.getOrElse((_) => null);
    if (group == null) {
      emit(const GroupDetailsState(status: GroupDetailsStatus.missing));
      return;
    }

    final expenses = await _expenses.load(group, localOnly: !reset);
    if (_generation != generation) return;
    final selection = _selectionGeneration;
    var currentParticipant = await _balances.currentParticipant(group);
    if (_generation != generation) return;
    // A save can finish while this snapshot is reading the previous preference.
    if (selection != _selectionGeneration) {
      currentParticipant = await _balances.currentParticipant(group);
    }
    if (_generation != generation) return;
    final sameGroup = _sameGroup(state.group, group);
    if (!sameGroup) _selectionGeneration++;
    final loadedExpenses = expenses.getOrElse((_) => const []);
    final expensesFailed = expenses.isLeft();
    final balances = expensesFailed ? null : _balances.calculate(group, loadedExpenses);

    emit(
      GroupDetailsState(
        status: GroupDetailsStatus.ready,
        group: group,
        expenses: loadedExpenses,
        expensesFailed: expensesFailed,
        balances: balances,
        currentParticipant: currentParticipant,
        savingParticipant: sameGroup && state.savingParticipant,
      ),
    );
  }

  Future<void> refreshExpenses() async {
    final group = state.group;
    if (group == null) return;
    if (group.isShared || group.sharingPending) {
      await initialize(group.id);
      return;
    }
    final generation = ++_generation;
    final result = await _expenses.load(group);
    if (_generation != generation) return;
    if (state.group != group) return;
    final nextState = result.match(
      (_) {
        return state.copyWith(expensesFailed: true, balances: null);
      },
      (expenses) {
        final balances = _balances.calculate(group, expenses);
        return state.copyWith(expenses: expenses, expensesFailed: false, balances: balances);
      },
    );

    emit(nextState);
  }

  Future<bool> selectParticipant(int index) async {
    final group = state.group;
    if (group == null) return false;
    if (state.savingParticipant) return false;

    final selection = ++_selectionGeneration;
    emit(state.copyWith(savingParticipant: true));
    try {
      final saved = await _balances.selectParticipant(group, index);
      if (!saved) return false;

      // A refresh may have reordered participants while the key was being saved.
      while (selection == _selectionGeneration) {
        final snapshot = state.group;
        if (snapshot == null) return false;
        final isSameGroup = _sameGroup(snapshot, group);
        if (!isSameGroup) return false;
        final generation = _generation;
        final current = await _balances.currentParticipant(snapshot);
        if (selection != _selectionGeneration) return false;
        if (generation != _generation) continue;
        if (snapshot != state.group) continue;
        emit(state.copyWith(currentParticipant: current));
        return true;
      }
      return false;
    } finally {
      if (selection == _selectionGeneration) {
        _selectionGeneration++;
        if (_sameGroup(state.group, group)) {
          emit(state.copyWith(savingParticipant: false));
        }
      }
    }
  }
}
