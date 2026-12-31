import 'dart:async';

import 'package:common/common.dart';
import 'package:core/core.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/domain/interactor/sync_interactor.dart';
import 'package:home_feature/src/domain/repository/home_groups_repository.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';
import 'package:home_feature/src/ui/home/home_analytics.dart';

part 'home_cubit.freezed.dart';
part 'home_state.dart';

class HomeCubit extends SafeCubitWrapper<HomeState> {
  HomeCubit({required this._analytics, required this._interactor, this._sync}) : super(const HomeState());

  final HomeAnalytics _analytics;
  final HomeGroupsInteractor _interactor;
  final SyncInteractor? _sync;
  StreamSubscription<SyncStatus>? _syncSubscription;
  StreamSubscription<Either<GroupsStorageFailure, List<HomeGroup>>>? _subscription;
  bool _refreshing = false;

  void initialize() {
    _analytics.onOpened();
    final sync = _sync;
    if (_syncSubscription == null && sync != null) {
      final updates = sync.watch();
      _syncSubscription = updates.listen((status) {
        emit(state.copyWith(sync: status));
      });
    }
    retry();
  }

  void retrySync() => _sync?.retrySync();

  void acceptServer(SyncConflict choice) => _sync?.acceptServer(choice);

  void retry() {
    if (isClosed || _subscription != null) return;
    emit(HomeState(sync: _sync?.status));
    _subscription = _interactor.watchGroups().listen(
      (result) => result.match(
        (_) => emit(HomeState(status: HomeStatus.failed, sync: _sync?.status)),
        (groups) => emit(HomeState(status: HomeStatus.loaded, groups: groups, sync: _sync?.status)),
      ),
      onDone: () => _subscription = null,
    );
  }

  Future<void> refresh() async {
    if (isClosed || _refreshing) return;
    _refreshing = true;
    final subscription = _subscription;
    _subscription = null;
    try {
      await subscription?.cancel();
      if (!isClosed) retry();
    } finally {
      _refreshing = false;
    }
  }

  @override
  Future<void> close() async {
    await _syncSubscription?.cancel();
    await _subscription?.cancel();
    await super.close();
  }
}
