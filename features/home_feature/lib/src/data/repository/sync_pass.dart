import 'package:home_feature/src/domain/repository/sync_monitor.dart';

/// A confirmation belongs to one exact pending edit, never to a later change.
final class SyncPass {
  SyncPass({this.confirmed});

  final SyncConflict? confirmed;
  SyncConflict? conflict;
  bool incomplete = false;
  bool blocked = false;

  String? replacementFor(String account, String id, {required bool shared}) {
    final choice = confirmed;
    if (choice == null || choice.account != account) return null;
    if (choice.id != id || choice.shared != shared) return null;
    return choice.changeId;
  }
}
