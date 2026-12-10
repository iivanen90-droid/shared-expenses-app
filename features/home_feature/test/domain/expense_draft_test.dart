import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/expense_draft.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';

void main() {
  final date = DateTime(2026, 11, 30);

  test('a draft keeps its participant selection when the original set changes', () {
    final selected = {2, 0};
    final draft = ExpenseDraft(
      title: 'Coffee',
      categoryEmoji: '☕',
      amount: '12,34',
      payerIndex: null,
      date: date,
      splitIndices: selected,
    );

    selected.clear();

    expect(draft.splitIndices, {2, 0});
    expect(draft.categoryId, isNull);
    expect(() => draft.splitIndices.add(1), throwsUnsupportedError);
    expect(() => draft.splitIndices.remove(0), throwsUnsupportedError);
  });

  test('a new expense preserves participant order and cannot be changed through its input list', () {
    final selected = [0, 2];
    final expense = NewGroupExpense(
      title: 'Coffee',
      categoryEmoji: '☕',
      amountInMinorUnits: 1234,
      categoryId: 7,
      payerIndex: 1,
      date: date,
      splitIndices: selected,
    );

    selected[0] = 1;
    selected.add(1);

    expect(expense.splitIndices, [0, 2]);
    expect(expense.categoryId, 7);
    expect(() => expense.splitIndices.add(1), throwsUnsupportedError);
    expect(() => expense.splitIndices[0] = 1, throwsUnsupportedError);
  });
}
