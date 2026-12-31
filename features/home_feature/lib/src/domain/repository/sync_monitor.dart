import 'package:home_feature/src/domain/entity/sync_conflict.dart';

export 'package:home_feature/src/domain/entity/sync_conflict.dart';

enum SyncPhase { idle, syncing, waiting, failed, synced, conflict, blocked }

abstract interface class SyncMonitor {
  SyncPhase get phase;
  SyncConflict? get conflict;
  Stream<SyncPhase> get updates;
  void retry();
  void acceptServer(SyncConflict conflict);
}
