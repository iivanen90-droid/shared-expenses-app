import 'dart:async';

import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/group_insights.dart';
import 'package:home_feature/src/domain/entity/group_insights_period.dart';
import 'package:home_feature/src/domain/interactor/group_insights_interactor.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/ui/group_insights/group_insights_state.dart';

final class GroupInsightsCubit extends SafeCubitWrapper<GroupInsightsState> {
  GroupInsightsCubit({required this._interactor, this._sync})
    : super(
        GroupInsightsState(
          // Open Insights on the current calendar month.
          period: GroupInsightsPeriod.month(DateTime.now()),
          status: GroupInsightsStatus.loading,
        ),
      );

  final GroupInsightsInteractor _interactor;
  GroupInsightsData? _data;

  final SyncInteractor? _sync;
  StreamSubscription<SyncStatus>? _subscription;
  int _generation = 0;

  @override
  Future<void> close() async {
    _generation++;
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
      _data = null;
      final loadingState = GroupInsightsState(period: state.period, status: GroupInsightsStatus.loading);
      emit(loadingState);
    }

    final result = await _interactor.load(groupId, localOnly: !reset);
    if (_generation != generation) return;
    final period = state.period;
    result.match(
      (_) {
        _data = null;
        final failedState = GroupInsightsState(period: period, status: GroupInsightsStatus.loadFailed);
        emit(failedState);
      },
      (data) {
        _data = data;
        _showPeriod(period);
      },
    );
  }

  void selectMode(InsightsPeriodMode mode) {
    final anchor = state.period.start ?? DateTime.now();
    final period = switch (mode) {
      InsightsPeriodMode.month => GroupInsightsPeriod.month(anchor),
      InsightsPeriodMode.year => GroupInsightsPeriod.year(anchor),
      InsightsPeriodMode.all => const GroupInsightsPeriod.all(),
      InsightsPeriodMode.custom => state.period,
    };
    _showPeriod(period);
  }

  void selectRange(DateTime start, DateTime end) {
    final period = GroupInsightsPeriod.custom(start, end);
    _showPeriod(period);
  }

  void movePeriod(int offset) {
    if (!state.period.canNavigate) return;

    final period = state.period.move(offset);
    _showPeriod(period);
  }

  void _showPeriod(GroupInsightsPeriod period) {
    final data = _data;
    if (data == null) return;

    final result = _interactor.calculate(data, period);
    final nextState = result.match(
      (_) {
        return GroupInsightsState(period: period, status: GroupInsightsStatus.invalidAmounts);
      },
      (summary) {
        return GroupInsightsState(period: period, status: GroupInsightsStatus.ready, summary: summary);
      },
    );

    emit(nextState);
  }
}
