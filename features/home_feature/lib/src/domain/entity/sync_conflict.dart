final class SyncConflict {
  const SyncConflict({
    required this.account,
    required this.id,
    required this.name,
    required this.changeId,
    required this.shared,
  });

  final String account;
  final String id;
  final String name;
  final String changeId;
  final bool shared;

  @override
  bool operator ==(Object other) {
    if (other is! SyncConflict) return false;
    return account == other.account &&
        id == other.id &&
        name == other.name &&
        changeId == other.changeId &&
        shared == other.shared;
  }

  @override
  int get hashCode => Object.hash(account, id, name, changeId, shared);
}
