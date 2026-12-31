enum SyncPhase { idle, syncing, waiting, synced, conflict, blocked }

typedef SyncConflict = ({String account, String id, String name, String changeId, bool shared});

abstract interface class SyncMonitor {
  SyncPhase get phase;
  SyncConflict? get conflict;
  Stream<SyncPhase> get updates;
  void retry();
  void acceptServer(SyncConflict conflict);
}
