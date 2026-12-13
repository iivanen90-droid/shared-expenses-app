import 'package:common/common.dart';
import 'package:core/core.dart';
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
    final result = await _run(
      ExpenseCategoriesOperation.load,
      _interactor.load,
      updatedCategories: List<ExpenseCategory>.unmodifiable,
    );
    return result?.isRight() ?? false;
  }

  Future<bool> addCategory({required String name, required String emoji}) async {
    final result = await _run(ExpenseCategoriesOperation.add, () => _interactor.add(name: name, emoji: emoji));
    return result?.isRight() ?? false;
  }

  Future<void> reorderCategories(int from, int to) async {
    final reordered = [...state.categories];
    final category = reordered.removeAt(from);
    reordered.insert(to, category);

    await _run(
      ExpenseCategoriesOperation.reorder,
      () => _interactor.reorder([for (final category in reordered) category.id]),
      updatedCategories: (_) => List.unmodifiable(reordered),
    );
  }

  Future<CategoryRemovalResult?> removeCategory(int id, {required bool confirmUsed}) async {
    final result = await _run(
      ExpenseCategoriesOperation.remove,
      () => _interactor.remove(id, confirmUsed: confirmUsed),
      updatedCategories: (outcome) {
        final categories = state.categories;
        if (outcome != CategoryRemovalResult.removed) return categories;

        final remainingCategories = categories.where((category) => category.id != id);
        return List<ExpenseCategory>.unmodifiable(remainingCategories);
      },
    );
    return result?.match((_) => null, (outcome) => outcome);
  }

  Future<Either<ExpenseCategoriesFailure, T>?> _run<T>(
    ExpenseCategoriesOperation operation,
    Future<Either<ExpenseCategoriesFailure, T>> Function() action, {
    List<ExpenseCategory> Function(T)? updatedCategories,
  }) async {
    if (state.isBusy || isClosed) return null;
    final categories = state.categories;
    emit(ExpenseCategoriesState(categories: categories, isBusy: true));

    try {
      final result = await action();
      final nextState = result.match(
        (failure) {
          final error = (operation: operation, failure: failure);
          return ExpenseCategoriesState(categories: categories, error: error);
        },
        (value) {
          final nextCategories = updatedCategories?.call(value) ?? categories;
          return ExpenseCategoriesState(categories: nextCategories);
        },
      );
      emit(nextState);
      return result;
    } finally {
      if (state.isBusy) emit(ExpenseCategoriesState(categories: categories));
    }
  }
}
