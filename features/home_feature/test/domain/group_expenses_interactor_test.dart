import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_draft.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';
import 'package:mocktail/mocktail.dart';

class _GroupExpensesRepository extends Mock implements GroupExpensesRepository {}

void main() {
  final repository = _GroupExpensesRepository();
  final interactor = GroupExpensesInteractorImpl(repository: repository);
  const group = HomeGroup(
    id: 1,
    stableId: 'trip',
    name: 'Trip',
    emoji: '🧳',
    currencyCode: 'UAH',
    participants: ['Alex', 'Alex', 'Sam'],
  );
  final date = DateTime(2026, 11, 30);

  ExpenseDraft draft({
    String title = ' Coffee ',
    String amount = '12,34',
    int? payerIndex = 1,
    Set<int> splitIndices = const {2, 0},
  }) => ExpenseDraft(
    title: title,
    categoryEmoji: '☕',
    amount: amount,
    payerIndex: payerIndex,
    date: date,
    splitIndices: splitIndices,
  );

  test('prepare trims the title, converts the amount and orders participants without changing the draft', () {
    final input = draft();
    final expense = interactor.prepare(group, input, 2).getOrElse((_) => throw StateError('Invalid draft'));

    expect(expense.title, 'Coffee');
    expect(expense.categoryEmoji, '☕');
    expect(expense.amountInMinorUnits, 1234);
    expect(expense.payerIndex, 1);
    expect(expense.date, date);
    expect(expense.splitIndices, [0, 2]);
    expect(input.title, ' Coffee ');
    expect(input.splitIndices.toList(), [2, 0]);
    expect(() => expense.splitIndices.clear(), throwsUnsupportedError);
    verifyZeroInteractions(repository);
  });

  test('prepare respects the currency fraction digits', () {
    final expense = interactor
        .prepare(group, draft(amount: '12.345'), 3)
        .getOrElse((_) => throw StateError('Invalid draft'));

    expect(expense.amountInMinorUnits, 12345);
    expect(interactor.prepare(group, draft(amount: '12.345'), 2).isLeft(), isTrue);
  });

  test('prepare reports all invalid fields before creating an expense', () {
    final result = interactor.prepare(group, draft(title: ' ', amount: '0', payerIndex: null, splitIndices: {}), 2);

    result.match(
      (errors) => expect(errors, {ExpenseField.title, ExpenseField.amount, ExpenseField.payer, ExpenseField.split}),
      (_) => fail('An invalid draft must not become a new expense'),
    );
  });

  for (final payer in [-1, 3]) {
    test('prepare rejects payer index $payer outside the group', () {
      interactor
          .prepare(group, draft(payerIndex: payer), 2)
          .match((errors) => expect(errors, {ExpenseField.payer}), (_) => fail('An invalid payer must be rejected'));
    });
  }

  for (final indices in [
    <int>{},
    {-1},
    {0, 3},
  ]) {
    test('prepare rejects invalid participant selection $indices', () {
      interactor
          .prepare(group, draft(splitIndices: indices), 2)
          .match(
            (errors) => expect(errors, {ExpenseField.split}),
            (_) => fail('An invalid participant selection must be rejected'),
          );
    });
  }
}
