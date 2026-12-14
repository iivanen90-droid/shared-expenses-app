import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:home_feature/src/domain/entity/expense_draft.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';

part 'add_expense_state.freezed.dart';

enum AddExpenseStatus { loading, groupUnavailable, editing, saving, saved }

@Freezed(toStringOverride: false, makeCollectionsUnmodifiable: false)
abstract class AddExpenseState with _$AddExpenseState {
  const AddExpenseState._();

  const factory AddExpenseState({
    required DateTime date,
    @Default(AddExpenseStatus.loading) AddExpenseStatus status,
    HomeGroup? group,
    @Default('') String title,
    @Default('🧾') String categoryEmoji,
    @Default('') String amount,
    int? payerIndex,
    @Default(<int>{}) Set<int> splitIndices,
    @Default(<ExpenseField>{}) Set<ExpenseField> errors,
    @Default(false) bool saveFailed,
  }) = _AddExpenseState;

  ExpenseDraft get draft => ExpenseDraft(
    title: title,
    categoryEmoji: categoryEmoji,
    amount: amount,
    payerIndex: payerIndex,
    date: date,
    splitIndices: splitIndices,
  );
}
