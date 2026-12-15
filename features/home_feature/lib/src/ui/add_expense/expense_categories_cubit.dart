import 'package:common/common.dart';
import 'package:home_feature/src/domain/entity/expense_category.dart';
import 'package:home_feature/src/domain/interactor/expense_categories_interactor.dart';
import 'package:home_feature/src/domain/repository/expense_categories_repository.dart';

enum ExpenseCategoriesOperation { load, add, reorder, remove }

typedef ExpenseCategoriesError = ({ExpenseCategoriesOperation operation, ExpenseCategoriesFailure failure});

final class ExpenseCategoriesState {
  const ExpenseCategoriesState({this.categories = const [], this.isBusy = false, this.error});

  final List<ExpenseCategory> categories;
  final bool isBusy;
  final ExpenseCategoriesError? error;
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

  Future<CategoryRemovalResult?> removeCategory(int id, {required bool confirmUsed}) async {
    if (!_startOperation()) return null;

    try {
      final result = await _interactor.remove(id, confirmUsed: confirmUsed);
      return result.match<CategoryRemovalResult?>(
        (failure) {
          _emitFailure(ExpenseCategoriesOperation.remove, failure);
          return null;
        },
        (outcome) {
          final categories = state.categories;
          if (outcome == CategoryRemovalResult.removed) {
            final remaining = categories.where((category) => category.id != id);
            emit(ExpenseCategoriesState(categories: List.unmodifiable(remaining)));
          } else {
            emit(ExpenseCategoriesState(categories: categories));
          }
          return outcome;
        },
      );
    } finally {
      _clearBusy();
    }
  }

  bool _startOperation() {
    if (state.isBusy || isClosed) return false;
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
