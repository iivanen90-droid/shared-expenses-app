import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/group_balances.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';

final class GroupBalancesInteractor {
  const GroupBalancesInteractor({required this._participants});

  final GroupParticipantRepository _participants;

  Future<int?> currentParticipant(HomeGroup group) async {
    if (group.isShared) {
      final key = group.sharedParticipantKey;
      if (key == null) return null;
      final index = group.participantIndexOf(key);
      return index < 0 ? null : index;
    }
    final index = await _participants.readCurrentParticipant(group);
    if (index == null) return null;

    final participantCount = group.participants.length;
    if (!_validIndex(index, participantCount)) return null;
    return index;
  }

  Future<bool> selectParticipant(HomeGroup group, int index) {
    if (group.isShared) return Future.value(false);
    final participantCount = group.participants.length;

    if (!_validIndex(index, participantCount)) {
      return Future.value(false);
    }

    return _participants.saveCurrentParticipant(group, index);
  }

  GroupBalances? calculate(HomeGroup group, List<GroupExpense> expenses) {
    final participantCount = group.participants.length;
    final totals = List.filled(participantCount, BigInt.zero);

    for (final expense in expenses) {
      final amount = expense.amountInMinorUnits;
      if (expense.currencyCode != group.currencyCode) return null;
      if (amount <= 0 || amount > maxExactMinorUnits) return null;

      final payerIndex = expense.payerIndex;
      if (!_validIndex(payerIndex, participantCount)) return null;

      final splitIndices = expense.splitParticipantIndices;
      final recipientIndex = expense.transferRecipientIndex;
      final paidAmount = BigInt.from(amount);
      if (recipientIndex != null) {
        if (!_validIndex(recipientIndex, participantCount)) return null;
        if (recipientIndex == payerIndex) return null;
        if (splitIndices.isNotEmpty) return null;

        totals[payerIndex] += paidAmount;
        totals[recipientIndex] -= paidAmount;
        continue;
      }

      if (splitIndices.isEmpty) return null;

      final uniqueSplitIndices = splitIndices.toSet();
      if (uniqueSplitIndices.length != splitIndices.length) return null;

      final allIndicesValid = splitIndices.every((index) => _validIndex(index, participantCount));
      if (!allIndicesValid) return null;

      totals[payerIndex] += paidAmount;

      final shares = equalExpenseShares(amount, splitIndices.length);
      for (final (splitPosition, participantIndex) in splitIndices.indexed) {
        final participantShare = BigInt.from(shares[splitPosition]);
        totals[participantIndex] -= participantShare;
      }
    }

    final limit = BigInt.from(maxExactMinorUnits);
    final exceedsLimit = totals.any((total) => total.abs() > limit);
    if (exceedsLimit) return null;

    final netAmounts = [for (final total in totals) total.toInt()];
    final settlements = _settle(netAmounts);
    return GroupBalances(netAmounts: List.unmodifiable(netAmounts), settlements: settlements);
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
    var debtorPosition = 0;
    var creditorPosition = 0;

    while (debtorPosition < debtors.length && creditorPosition < creditors.length) {
      final fromIndex = debtors[debtorPosition];
      final toIndex = creditors[creditorPosition];
      final owed = -remaining[fromIndex];
      final receivable = remaining[toIndex];
      final amount = owed < receivable ? owed : receivable;

      final settlement = GroupSettlement(fromIndex: fromIndex, toIndex: toIndex, amount: amount);
      settlements.add(settlement);
      remaining[fromIndex] += amount;
      remaining[toIndex] -= amount;

      if (remaining[fromIndex] == 0) debtorPosition++;
      if (remaining[toIndex] == 0) creditorPosition++;
    }
    return List.unmodifiable(settlements);
  }

  bool _validIndex(int index, int count) => index >= 0 && index < count;
}
