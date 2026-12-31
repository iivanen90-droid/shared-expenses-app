import 'package:common/common.dart';
import 'package:uuid/uuid.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/add_expense/add_expense_state.dart';

final class AddExpenseCubit extends SafeCubitWrapper<AddExpenseState> {
  AddExpenseCubit({required this._groups, required this._expenses}) : super(AddExpenseState(date: DateTime.now()));

  final HomeGroupsInteractor _groups;
  final GroupExpensesInteractor _expenses;
  String? _operationId;

  Future<void> initialize(int groupId) async {
    _operationId = null;
    emit(state.copyWith(status: AddExpenseStatus.loading));
    final result = await _groups.getGroupById(groupId);
    final group = result.getOrElse((_) => null);
    if (group == null || group.sharingPending) {
      emit(state.copyWith(status: AddExpenseStatus.groupUnavailable));
      return;
    }
    emit(
      state.copyWith(
        status: AddExpenseStatus.editing,
        group: group,
        splitIndices: Set<int>.unmodifiable(group.participants.asMap().keys),
      ),
    );
  }

  void changeTitle(String value) => _edit(state.copyWith(title: value), ExpenseField.title);
  void changeAmount(String value) => _edit(state.copyWith(amount: value), ExpenseField.amount);
  void chooseCategory(ExpenseCategory? category) => _edit(state.copyWith(category: category));
  void chooseMode(AddExpenseMode mode) {
    var recipient = state.transferRecipientIndex;

    if (recipient == state.payerIndex) {
      recipient = null;
    }

    _edit(state.copyWith(mode: mode, errors: const {}, transferRecipientIndex: recipient));
  }

  void choosePayer(int? index) {
    var recipient = state.transferRecipientIndex;

    if (state.mode == AddExpenseMode.transfer) {
      if (recipient == index) {
        recipient = null;
      }
    }

    final updatedState = state.copyWith(payerIndex: index, transferRecipientIndex: recipient);
    _edit(updatedState, ExpenseField.payer);
  }

  void chooseTransferRecipient(int? index) {
    final updatedState = state.copyWith(transferRecipientIndex: index);
    _edit(updatedState, ExpenseField.recipient);
  }

  void chooseTransferCurrency(String code) {
    final updatedState = state.copyWith(transferCurrencyCode: code);
    _edit(updatedState, ExpenseField.currency);
  }

  void chooseDate(DateTime date) => _edit(state.copyWith(date: date));

  void chooseParticipant(int index, {required bool selected}) {
    final indices = {...state.splitIndices};
    if (selected) {
      indices.add(index);
    } else {
      indices.remove(index);
    }
    _edit(state.copyWith(splitIndices: Set.unmodifiable(indices)), ExpenseField.split);
  }

  void _edit(AddExpenseState updated, [ExpenseField? editedField]) {
    if (state.status != AddExpenseStatus.editing) return;
    emit(
      updated.copyWith(
        errors: Set.unmodifiable(updated.errors.where((error) => error != editedField)),
        saveFailed: false,
      ),
    );
  }

  Future<void> submit(int fractionDigits) async {
    final group = state.group;
    if (group == null || state.status != AddExpenseStatus.editing) return;

    if (group.isShared && _operationId == null) {
      _operationId = const Uuid().v4();
    }

    final draft = state.draftForOperation(_operationId);
    final prepared = switch (state.mode) {
      AddExpenseMode.expense => _expenses.prepare(group, draft, fractionDigits),
      AddExpenseMode.transfer => _expenses.prepareTransfer(
        group,
        draft,
        fractionDigits,
        recipientIndex: state.transferRecipientIndex,
        currencyCode: state.transferCurrencyCode ?? group.currencyCode,
      ),
    };
    await prepared.match(
      (errors) async {
        emit(state.copyWith(errors: Set.unmodifiable(errors), saveFailed: false));
      },
      (expense) async {
        emit(state.copyWith(status: AddExpenseStatus.saving, errors: const {}, saveFailed: false));
        final result = await _expenses.add(group, expense);

        final nextState = result.match((failure) {
          if (failure.operationConflict) {
            return state.copyWith(status: AddExpenseStatus.operationConflict);
          }
          return state.copyWith(status: AddExpenseStatus.editing, saveFailed: true);
        }, (_) => state.copyWith(status: AddExpenseStatus.saved));
        emit(nextState);
      },
    );
  }
}
