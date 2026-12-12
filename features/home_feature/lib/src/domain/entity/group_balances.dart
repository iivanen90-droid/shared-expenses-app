final class GroupBalances {
  const GroupBalances({required this.netAmounts, required this.settlements});

  /// Net amounts in minor units, indexed by the original group participant order.
  final List<int> netAmounts;
  final List<GroupSettlement> settlements;
}

final class GroupSettlement {
  const GroupSettlement({required this.fromIndex, required this.toIndex, required this.amount});

  final int fromIndex;
  final int toIndex;
  final int amount;
}
