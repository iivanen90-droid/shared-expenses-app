import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/repository/sync_monitor.dart';

/// A confirmation belongs to one exact pending edit, never to a later change.
final class SyncPass {
  SyncPass({this.confirmed});

  final SyncConflict? confirmed;
  final conflicts = <SyncConflict>{};
  SyncConflict? get conflict => conflicts.firstOrNull;
  bool retryable = false;
  bool incomplete = false;
  bool blocked = false;

  void deferRefresh() {
    incomplete = true;
    retryable = true;
  }

  void reportFailure(GroupSharingFailure? failure) {
    incomplete = true;
    if (failure == GroupSharingFailure.connection) retryable = true;
  }

  SyncConflict? publicationFor(String account, String id) {
    final change = replacementFor(account, id, shared: false);
    if (change == null) return null;
    if (!conflicts.contains(confirmed)) return null;
    return confirmed;
  }

  String? replacementFor(String account, String id, {required bool shared}) {
    final choice = confirmed;
    if (choice == null) return null;
    if (choice.account != account) return null;
    if (choice.id != id) return null;
    if (choice.shared != shared) return null;
    return choice.changeId;
  }
}
