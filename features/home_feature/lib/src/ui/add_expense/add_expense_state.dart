import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:home_feature/src/domain/entity/expense_draft.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';

part 'add_expense_state.freezed.dart';

enum AddExpenseStatus { loading, groupUnavailable, editing, saving, saved }

enum AddExpenseMode { expense, transfer }

@Freezed(toStringOverride: false, makeCollectionsUnmodifiable: false)
abstract class AddExpenseState with _$AddExpenseState {
  const AddExpenseState._();

  const factory AddExpenseState({
    required DateTime date,
    @Default(AddExpenseStatus.loading) AddExpenseStatus status,
    HomeGroup? group,
    @Default('') String title,
    ExpenseCategory? category,
    @Default('') String amount,
    @Default(AddExpenseMode.expense) AddExpenseMode mode,
    int? payerIndex,
    int? transferRecipientIndex,
    String? transferCurrencyCode,
    @Default(<int>{}) Set<int> splitIndices,
    @Default(<ExpenseField>{}) Set<ExpenseField> errors,
    @Default(false) bool saveFailed,
  }) = _AddExpenseState;

  String get categoryEmoji => category?.emoji ?? uncategorizedExpenseEmoji;

  ExpenseDraft get draft => draftForOperation(null);

  ExpenseDraft draftForOperation(String? operationId) => ExpenseDraft(
    operationId: operationId,
    title: title,
    categoryEmoji: categoryEmoji,
    categoryId: category?.id,
    amount: amount,
    payerIndex: payerIndex,
    date: date,
    splitIndices: splitIndices,
  );
}
