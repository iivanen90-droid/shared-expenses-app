import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_balances_interactor.dart';
import 'package:home_feature/src/domain/repository/group_participant_repository.dart';

const _group = HomeGroup(id: 1, name: 'Trip', emoji: '🧳', currencyCode: 'UAH', participants: ['Alex', 'Alex', 'Sam']);

GroupExpense _expense({
  required int amount,
  required int payer,
  required List<int> split,
  String currency = 'UAH',
  int? recipient,
}) => GroupExpense(
  stableId: 'expense',
  categoryEmoji: '🧾',
  title: 'Expense',
  payer: 'Alex',
  payerIndex: payer,
  splitParticipantIndices: split,
  occurredAt: DateTime(2026, 12, 11),
  amountInMinorUnits: amount,
  currencyCode: currency,
  transferRecipientIndex: recipient,
);

void main() {
  final interactor = GroupBalancesInteractor(participants: _ParticipantPreferences());

  test('rounding, duplicate names and a payer outside the split give exact transfers', () {
    final balances = interactor.calculate(_group, [
      _expense(amount: 10001, payer: 1, split: [0, 2]),
    ])!;

    expect(balances.netAmounts, [-5001, 10001, -5000]);
    final transfers = balances.settlements.map((item) => (item.fromIndex, item.toIndex, item.amount));
    expect(transfers, [(0, 1, 5001), (2, 1, 5000)]);
  });

  test('a recorded transfer reduces the debt by its exact amount', () {
    final balances = interactor.calculate(_group, [
      _expense(amount: 10001, payer: 1, split: [0]),
      _expense(amount: 4000, payer: 0, split: [], recipient: 1),
    ])!;

    expect(balances.netAmounts, [-6001, 6001, 0]);
    final transfer = balances.settlements.single;
    expect((transfer.fromIndex, transfer.toIndex, transfer.amount), (0, 1, 6001));
  });

  test('a full transfer settles the debt without adding a new expense', () {
    final balances = interactor.calculate(_group, [
      _expense(amount: 10001, payer: 1, split: [0]),
      _expense(amount: 10001, payer: 0, split: [], recipient: 1),
    ])!;

    expect(balances.netAmounts, [0, 0, 0]);
    expect(balances.settlements, isEmpty);
  });

  test('offsetting expenses and an empty list have no outstanding transfers', () {
    final settled = interactor.calculate(_group, [
      _expense(amount: 10000, payer: 0, split: [1]),
      _expense(amount: 10000, payer: 1, split: [0]),
    ])!;
    expect(settled.netAmounts, [0, 0, 0]);
    expect(settled.settlements, isEmpty);
    expect(interactor.calculate(_group, [])!.netAmounts, [0, 0, 0]);
  });

  final invalidExpenses = {
    'a duplicate participant in the split': _expense(amount: 10, payer: 1, split: [0, 0]),
    'a payer index outside the group': _expense(amount: 10, payer: 3, split: [0]),
    'a currency different from the group': _expense(amount: 10, payer: 1, split: [0], currency: 'JPY'),
    'a transfer to the sender': _expense(amount: 10, payer: 1, split: [], recipient: 1),
    'a transfer outside the group': _expense(amount: 10, payer: 1, split: [], recipient: 3),
    'a transfer containing split participants': _expense(amount: 10, payer: 1, split: [0], recipient: 2),
  };

  for (final entry in invalidExpenses.entries) {
    test('rejects an expense with ${entry.key}', () {
      expect(interactor.calculate(_group, [entry.value]), isNull);
    });
  }

  test('rejects unrepresentable net amounts and allows representable totals after offsetting', () {
    final large = _expense(amount: maxExactMinorUnits, payer: 1, split: [0]);
    expect(interactor.calculate(_group, [large, large]), isNull);
    final offset = _expense(amount: maxExactMinorUnits, payer: 0, split: [1]);
    expect(interactor.calculate(_group, [large, large, offset])!.netAmounts, [
      -maxExactMinorUnits,
      maxExactMinorUnits,
      0,
    ]);
  });
}

final class _ParticipantPreferences implements GroupParticipantRepository {
  @override
  Future<int?> readCurrentParticipant(HomeGroup group) async => null;

  @override
  Future<bool> saveCurrentParticipant(HomeGroup group, int index) async => true;
}
