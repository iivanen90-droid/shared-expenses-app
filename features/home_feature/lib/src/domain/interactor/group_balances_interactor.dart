import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/group_balances.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';

final class GroupBalancesInteractor {
  const GroupBalancesInteractor({required this._participants});

  final GroupParticipantRepository _participants;

  Future<int?> currentParticipant(HomeGroup group) async {
    final index = await _participants.readCurrentParticipant(group);
    return index != null && _validIndex(index, group.participants.length) ? index : null;
  }

  Future<bool> selectParticipant(HomeGroup group, int index) {
    if (!_validIndex(index, group.participants.length)) return Future.value(false);
    return _participants.saveCurrentParticipant(group, index);
  }

  GroupBalances? calculate(HomeGroup group, List<GroupExpense> expenses) {
    final count = group.participants.length;
    final totals = List.filled(count, BigInt.zero);

    for (final expense in expenses) {
      final amount = expense.amountInMinorUnits;
      final indices = expense.splitParticipantIndices;
      if (expense.currencyCode != group.currencyCode || amount <= 0 || amount > maxExactMinorUnits) return null;
      if (!_validIndex(expense.payerIndex, count) || indices.isEmpty) return null;
      if (indices.toSet().length != indices.length || !indices.every((index) => _validIndex(index, count))) {
        return null;
      }

      totals[expense.payerIndex] += BigInt.from(amount);
      final shares = equalExpenseShares(amount, indices.length);
      for (final (position, index) in indices.indexed) {
        totals[index] -= BigInt.from(shares[position]);
      }
    }

    final limit = BigInt.from(maxExactMinorUnits);
    if (totals.any((amount) => amount.abs() > limit)) return null;
    final amounts = [for (final total in totals) total.toInt()];
    return GroupBalances(netAmounts: List.unmodifiable(amounts), settlements: _settle(amounts));
  }

  List<GroupSettlement> _settle(List<int> amounts) {
    final debtors = <int>[];
    final creditors = <int>[];
    for (final (index, amount) in amounts.indexed) {
      if (amount < 0) debtors.add(index);
      if (amount > 0) creditors.add(index);
    }

    final remaining = [...amounts];
    final settlements = <GroupSettlement>[];
    var debtor = 0;
    var creditor = 0;
    while (debtor < debtors.length && creditor < creditors.length) {
      final from = debtors[debtor];
      final to = creditors[creditor];
      final owed = -remaining[from];
      final receivable = remaining[to];
      final amount = owed < receivable ? owed : receivable;

      settlements.add(GroupSettlement(fromIndex: from, toIndex: to, amount: amount));
      remaining[from] += amount;
      remaining[to] -= amount;
      if (remaining[from] == 0) debtor++;
      if (remaining[to] == 0) creditor++;
    }
    return List.unmodifiable(settlements);
  }

  bool _validIndex(int index, int count) => index >= 0 && index < count;
}
