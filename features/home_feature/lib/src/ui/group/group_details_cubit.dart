import 'package:common/common.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/group/group_details_state.dart';

final class GroupDetailsCubit extends SafeCubitWrapper<GroupDetailsState> {
  GroupDetailsCubit({required this._interactor, required this._expenses}) : super(const GroupDetailsState());

  final HomeGroupsInteractor _interactor;
  final GroupExpensesInteractor _expenses;

  Future<void> initialize(int groupId) async {
    emit(const GroupDetailsState());
    final result = await _interactor.getGroupById(groupId);

    if (result.isLeft()) {
      emit(const GroupDetailsState(status: GroupDetailsStatus.failed));
      return;
    }

    final group = result.getOrElse((_) => null);
    if (group == null) {
      emit(const GroupDetailsState(status: GroupDetailsStatus.missing));
      return;
    }

    final expenses = await _expenses.load(group);
    emit(
      GroupDetailsState(
        status: GroupDetailsStatus.ready,
        group: group,
        expenses: expenses.getOrElse((_) => const []),
        expensesFailed: expenses.isLeft(),
      ),
    );
  }

  Future<void> refreshExpenses() async {
    final group = state.group;
    if (group == null) return;
    final result = await _expenses.load(group);
    if (state.group != group) return;
    result.match(
      (_) => emit(state.copyWith(expensesFailed: true)),
      (expenses) => emit(state.copyWith(expenses: expenses, expensesFailed: false)),
    );
  }
}
