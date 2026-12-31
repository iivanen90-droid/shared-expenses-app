import 'package:core/core.dart';
import 'package:home_feature/src/domain/entity/expense_amount.dart';
import 'package:home_feature/src/domain/entity/expense_draft.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/entity/new_group_expense.dart';
import 'package:home_feature/src/domain/repository/group_expenses_repository.dart';

enum ExpenseField { title, amount, payer, split, recipient, currency }

abstract interface class GroupExpensesInteractor {
  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> load(HomeGroup group, {bool localOnly = false});
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense);
  Either<Set<ExpenseField>, NewGroupExpense> prepare(HomeGroup group, ExpenseDraft draft, int fractionDigits);
  Either<Set<ExpenseField>, NewGroupExpense> prepareTransfer(
    HomeGroup group,
    ExpenseDraft draft,
    int fractionDigits, {
    required int? recipientIndex,
    required String currencyCode,
  });
}

final class GroupExpensesInteractorImpl implements GroupExpensesInteractor {
  const GroupExpensesInteractorImpl({required this._repository});

  final GroupExpensesRepository _repository;

  @override
  Future<Either<ExpensesStorageFailure, List<GroupExpense>>> load(HomeGroup group, {bool localOnly = false}) =>
      _repository.load(group, localOnly: localOnly);

  @override
  Future<Either<ExpensesStorageFailure, Unit>> add(HomeGroup group, NewGroupExpense expense) =>
      _repository.add(group, expense);

  @override
  Either<Set<ExpenseField>, NewGroupExpense> prepare(HomeGroup group, ExpenseDraft draft, int fractionDigits) {
    final title = draft.title.trim();
    final amount = parseExpenseAmount(draft.amount, fractionDigits);
    final payer = draft.payerIndex;
    final count = group.participants.length;
    final errors = {
      if (title.isEmpty) ExpenseField.title,
      if (amount == null) ExpenseField.amount,
      if (payer == null || payer < 0 || payer >= count) ExpenseField.payer,
      if (draft.splitIndices.isEmpty || draft.splitIndices.any((index) => index < 0 || index >= count))
        ExpenseField.split,
    };
    if (amount == null || payer == null || errors.isNotEmpty) return Left(errors);
    return Right(
      NewGroupExpense(
        title: title,
        categoryEmoji: draft.categoryEmoji,
        categoryId: draft.categoryId,
        operationId: draft.operationId,
        amountInMinorUnits: amount,
        payerIndex: payer,
        date: draft.date,
        splitIndices: draft.splitIndices.toList()..sort(),
      ),
    );
  }

  @override
  Either<Set<ExpenseField>, NewGroupExpense> prepareTransfer(
    HomeGroup group,
    ExpenseDraft draft,
    int fractionDigits, {
    required int? recipientIndex,
    required String currencyCode,
  }) {
    final title = draft.title.trim();
    final amount = parseExpenseAmount(draft.amount, fractionDigits);
    final sender = draft.payerIndex;
    final count = group.participants.length;

    bool isValidParticipantIndex(int? index) {
      if (index == null) return false;
      if (index < 0) return false;
      return index < count;
    }

    final errors = <ExpenseField>{};

    if (title.isEmpty) errors.add(ExpenseField.title);
    if (amount == null) errors.add(ExpenseField.amount);
    if (!isValidParticipantIndex(sender)) errors.add(ExpenseField.payer);
    if (!isValidParticipantIndex(recipientIndex)) errors.add(ExpenseField.recipient);
    if (recipientIndex == sender) errors.add(ExpenseField.recipient);
    if (currencyCode != group.currencyCode) errors.add(ExpenseField.currency);

    if (amount == null) return Left(errors);
    if (sender == null) return Left(errors);
    if (recipientIndex == null) return Left(errors);
    if (errors.isNotEmpty) return Left(errors);

    return Right(
      NewGroupExpense(
        title: title,
        categoryEmoji: draft.categoryEmoji,
        categoryId: draft.categoryId,
        operationId: draft.operationId,
        amountInMinorUnits: amount,
        payerIndex: sender,
        date: draft.date,
        splitIndices: const [],
        transferRecipientIndex: recipientIndex,
      ),
    );
  }
}
