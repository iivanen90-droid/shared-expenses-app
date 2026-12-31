import 'package:home_feature/src/domain/repository/sync_monitor.dart';

export 'package:home_feature/src/domain/repository/sync_monitor.dart' show SyncPhase;

typedef SyncStatus = ({SyncPhase phase, SyncConflict? conflict});

final class SyncInteractor {
  const SyncInteractor({required this._monitor});

  final SyncMonitor _monitor;

  SyncStatus get status {
    final phase = _monitor.phase;
    final conflict = phase == SyncPhase.conflict ? _monitor.conflict : null;
    return (phase: phase, conflict: conflict);
  }

  Stream<SyncStatus> watch() {
    return _monitor.updates.map((phase) {
      // Preserve the sign-out boundary even if another session already started.
      if (phase == SyncPhase.idle) return (phase: phase, conflict: null);
      return status;
    });
  }

  void retrySync() => _monitor.retry();

  void acceptServer(SyncConflict choice) {
    if (status.conflict != choice) return;
    _monitor.acceptServer(choice);
  }
}
