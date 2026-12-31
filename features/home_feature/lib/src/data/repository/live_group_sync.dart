import 'dart:async';

import 'package:core/core.dart';
import 'package:home_feature/src/data/model/home_group_record.dart';
import 'package:home_feature/src/data/repository/group_sharing_repository_impl.dart';
import 'package:home_feature/src/data/repository/group_sync.dart';
import 'package:home_feature/src/data/repository/sync_pass.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';

/// One feed per signed-in account, shared by all Home subscriptions.
final class LiveGroupSync implements SyncMonitor {
  LiveGroupSync({required this._database, required this._worker, required this._sharing});

  final RemoteDatabase _database;
  final GroupSync _worker;
  final GroupSharingRepositoryImpl _sharing;
  final _updates = StreamController<SyncPhase>.broadcast();
  _Session? _session;

  @override
  Stream<SyncPhase> get updates => _updates.stream;
  @override
  SyncPhase get phase {
    final session = _session;
    if (session == null) return SyncPhase.idle;
    final isCurrent = _current(session);
    if (!isCurrent) return SyncPhase.idle;
    return session.phase;
  }

  @override
  SyncConflict? get conflict {
    if (phase != SyncPhase.conflict) return null;
    return _session?.conflict;
  }

  bool _current(_Session session) {
    if (_session != session) return false;
    return session.account == _database.currentUserId;
  }

  void _publish(_Session session, SyncPhase phase) {
    session.phase = phase;
    _updates.add(phase);
  }

  void Function() attach(String account) {
    if (_session?.account != account) {
      _detach();
      final session = _Session(account);
      _session = session;
      _listen(session);
    }
    final active = _session!;
    active.listeners++;
    return () {
      active.listeners--;
      if (active == _session && active.listeners == 0) _detach();
    };
  }

  void _listen(_Session session) {
    void signal(bool connected) {
      if (!_current(session)) return;
      session.connected = connected;
      if (connected) {
        _queueRefresh(session);
      } else {
        _scheduleRetry(session);
      }
    }

    try {
      final feed = _database.watchSyncSignals(session.account);
      session.feed = feed.listen(signal, onError: (_) => signal(false), onDone: () => signal(false));
    } on Object {
      // HTTP reconciliation remains available when Realtime is unavailable.
      signal(false);
    }
  }

  // A local write and several Realtime events can represent one transaction.
  void _queueRefresh(_Session session) {
    session.burst ??= Timer(const Duration(milliseconds: 350), () {
      session.burst = null;
      _request(session);
    });
  }

  void _detach() {
    final old = _session;
    if (old == null) return;
    _session = null;
    old.burst?.cancel();
    old.timer?.cancel();
    final cancellation = old.feed?.cancel();
    unawaited(cancellation);
    _updates.add(SyncPhase.idle);
  }

  Future<void> close() async {
    _detach();
    await _updates.close();
  }

  void requestForChanges(String account, List<HomeGroupRecord> records, {required bool initial}) {
    final session = _session;
    if (session == null) return;
    if (session.account != account) return;
    var changed = initial;
    final pending = <int, String>{};
    for (final record in records) {
      if (record.sharedAccountId.isEmpty) {
        if (record.ownerId != account) continue;
      } else {
        if (!record.isShared) continue;
        final hasAccess = record.belongsTo(account);
        if (!hasAccess) continue;
      }
      final change = record.pendingChangeId ?? '';
      final queue = record.queuedOperations ?? '[]';
      if (change.isEmpty && queue == '[]') continue;
      final token = '$change:$queue';
      pending[record.id] = token;
      final previousToken = session.pending[record.id];
      if (previousToken != token) changed = true;
    }
    session.pending = pending;
    if (!changed) return;
    if (initial) {
      _request(session);
    } else {
      _queueRefresh(session);
    }
  }

  @override
  void retry() {
    final session = _session;
    if (session != null) _request(session);
  }

  @override
  void acceptServer(SyncConflict conflict) {
    final session = _session;
    if (session == null) return;
    if (conflict != this.conflict) return;
    session.confirmed = conflict;
    _request(session);
  }

  void _request(_Session session) {
    if (!_current(session)) return;
    session.burst?.cancel();
    session.burst = null;
    session.timer?.cancel();
    session.timer = null;
    session.requested = true;
    if (session.running) return;
    final draining = _drain(session);
    unawaited(draining);
  }

  Future<void> _drain(_Session session) async {
    session.running = true;
    try {
      while (_current(session) && session.requested) {
        session.requested = false;
        _publish(session, SyncPhase.syncing);
        final pass = SyncPass(confirmed: session.confirmed);
        session.confirmed = null;
        await _worker.synchronize(session.account, pass: pass);
        if (!_current(session)) return;
        try {
          await _sharing.refreshGroups(pass: pass);
        } on Object {
          pass.incomplete = true;
        }
        if (!_current(session)) return;
        session.retryable = pass.retryable;
        if (!pass.retryable) session.failures = 0;
        session.conflict = pass.conflict;
        if (pass.conflict != null) {
          _publish(session, SyncPhase.conflict);
        } else if (pass.blocked) {
          _publish(session, SyncPhase.blocked);
        } else if (pass.incomplete) {
          final phase = pass.retryable ? SyncPhase.waiting : SyncPhase.failed;
          _publish(session, phase);
        } else {
          _publish(session, SyncPhase.synced);
        }
      }
    } finally {
      session.running = false;
      if (_current(session)) _scheduleRetry(session);
    }
  }

  void _scheduleRetry(_Session session) {
    if (session.timer != null) return;
    if (session.running) return;
    const delays = [5, 10, 20, 40, 60];
    final failed = session.retryable;
    if (session.connected && !failed) return;
    final seconds = failed ? delays[session.failures] : delays.last;
    if (failed && session.failures < delays.length - 1) session.failures++;
    session.timer = Timer(Duration(seconds: seconds), () => _request(session));
  }
}

final class _Session {
  _Session(this.account);

  final String account;
  StreamSubscription<bool>? feed;
  Timer? timer;
  Timer? burst;
  int listeners = 0;
  int failures = 0;
  bool retryable = false;
  bool connected = false;
  bool running = false;
  bool requested = false;
  Map<int, String> pending = {};
  SyncPhase phase = SyncPhase.idle;
  SyncConflict? conflict;
  SyncConflict? confirmed;
}
