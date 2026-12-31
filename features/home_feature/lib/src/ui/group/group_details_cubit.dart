import 'dart:async';

import 'package:common/common.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';
import 'package:home_feature/src/ui/group/group_details_state.dart';

final class GroupDetailsCubit extends SafeCubitWrapper<GroupDetailsState> {
  GroupDetailsCubit({required this._interactor, required this._expenses, required this._balances, this._sync})
    : super(const GroupDetailsState());

  final HomeGroupsInteractor _interactor;
  final GroupExpensesInteractor _expenses;
  final GroupBalancesInteractor _balances;

  final SyncMonitor? _sync;
  StreamSubscription<SyncPhase>? _subscription;
  int _generation = 0;

  @override
  Future<void> close() async {
    _generation++;
    await _subscription?.cancel();
    await super.close();
  }

  Future<void> initialize(int groupId) {
    _subscription ??= _sync?.updates.listen((phase) {
      if (phase == SyncPhase.syncing) return;
      final reset = phase == SyncPhase.idle;
      unawaited(_load(groupId, reset: reset));
    });
    return _load(groupId, reset: true);
  }

  Future<void> _load(int groupId, {required bool reset}) async {
    final generation = ++_generation;
    if (reset) emit(const GroupDetailsState());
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
    final currentParticipant = await _balances.currentParticipant(group);
    if (_generation != generation) return;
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

    emit(state.copyWith(savingParticipant: true));

    try {
      final saved = await _balances.selectParticipant(group, index);
      if (saved && state.group == group) {
        emit(state.copyWith(currentParticipant: index));
      }
      return saved;
    } finally {
      if (state.group == group) {
        emit(state.copyWith(savingParticipant: false));
      }
    }
  }
}
