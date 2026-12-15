import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/interactor/expense_categories_interactor.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

enum ExpenseCategoriesOperation { load, add, reorder, remove }

typedef ExpenseCategoriesError = ({ExpenseCategoriesOperation operation, ExpenseCategoriesFailure failure});

final class ExpenseCategoriesState {
  const ExpenseCategoriesState({
    this.categories = const [],
    this.isBusy = false,
    this.error,
    this.pendingRemoval,
    this.removedCategoryId,
  });

  final List<ExpenseCategory> categories;
  final bool isBusy;
  final ExpenseCategoriesError? error;
  final ExpenseCategory? pendingRemoval;
  final int? removedCategoryId;

  bool get isInteractionBlocked => isBusy || pendingRemoval != null;
}

final class ExpenseCategoriesCubit extends SafeCubitWrapper<ExpenseCategoriesState> {
  ExpenseCategoriesCubit({required this._interactor}) : super(const ExpenseCategoriesState());

  final ExpenseCategoriesInteractor _interactor;

  Future<bool> loadCategories() async {
    if (!_startOperation()) return false;

    try {
      final result = await _interactor.load();
      return result.match<bool>(
        (failure) {
          _emitFailure(ExpenseCategoriesOperation.load, failure);
          return false;
        },
        (categories) {
          emit(ExpenseCategoriesState(categories: List.unmodifiable(categories)));
          return true;
        },
      );
    } finally {
      _clearBusy();
    }
  }

  Future<bool> addCategory({required String name, required String emoji}) async {
    if (!_startOperation()) return false;

    try {
      final result = await _interactor.add(name: name, emoji: emoji);
      final failure = result.match<ExpenseCategoriesFailure?>((failure) => failure, (_) => null);
      if (failure != null) {
        _emitFailure(ExpenseCategoriesOperation.add, failure);
        return false;
      }

      await _refreshAfterAdd();
      return true;
    } finally {
      _clearBusy();
    }
  }

  Future<void> _refreshAfterAdd() async {
    try {
      final result = await _interactor.load();
      result.match(
        (failure) => _emitFailure(ExpenseCategoriesOperation.load, failure),
        (categories) => emit(ExpenseCategoriesState(categories: List.unmodifiable(categories))),
      );
    } on Object catch (error, stackTrace) {
      // The write already succeeded. A read failure must not invite another save.
      addError(error, stackTrace);
      _emitFailure(ExpenseCategoriesOperation.load, ExpenseCategoriesFailure.storage);
    }
  }

  Future<void> reorderCategories(int from, int to) async {
    if (!_startOperation()) return;

    try {
      final reordered = [...state.categories];
      final category = reordered.removeAt(from);
      reordered.insert(to, category);

      final ids = [for (final category in reordered) category.id];
      final result = await _interactor.reorder(ids);
      result.match(
        (failure) => _emitFailure(ExpenseCategoriesOperation.reorder, failure),
        (_) => emit(ExpenseCategoriesState(categories: List.unmodifiable(reordered))),
      );
    } finally {
      _clearBusy();
    }
  }

  Future<void> requestRemoval(ExpenseCategory category) async {
    if (!_startOperation()) return;

    await _removeCategory(category, confirmUsed: false);
  }

  Future<void> answerRemovalConfirmation({required bool confirmed}) async {
    final category = state.pendingRemoval;
    if (isClosed || category == null) return;

    emit(ExpenseCategoriesState(categories: state.categories, isBusy: confirmed));
    if (!confirmed) return;

    await _removeCategory(category, confirmUsed: true);
  }

  Future<void> _removeCategory(ExpenseCategory category, {required bool confirmUsed}) async {
    try {
      final result = await _interactor.remove(category.id, confirmUsed: confirmUsed);
      result.match((failure) => _emitFailure(ExpenseCategoriesOperation.remove, failure), (outcome) {
        final categories = state.categories;
        if (outcome == CategoryRemovalResult.confirmationRequired) {
          emit(ExpenseCategoriesState(categories: categories, pendingRemoval: category));
          return;
        }

        final remaining = categories.where((item) => item.id != category.id);
        emit(ExpenseCategoriesState(categories: List.unmodifiable(remaining), removedCategoryId: category.id));
      });
    } finally {
      _clearBusy();
    }
  }

  bool _startOperation() {
    if (isClosed || state.isInteractionBlocked) return false;
    emit(ExpenseCategoriesState(categories: state.categories, isBusy: true));
    return true;
  }

  void _emitFailure(ExpenseCategoriesOperation operation, ExpenseCategoriesFailure failure) {
    final error = (operation: operation, failure: failure);
    emit(ExpenseCategoriesState(categories: state.categories, error: error));
  }

  void _clearBusy() {
    if (state.isBusy) emit(ExpenseCategoriesState(categories: state.categories));
  }
}
