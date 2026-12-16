import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:home_feature/src/domain/entity/group_balances.dart';
import 'package:home_feature/src/domain/entity/group_expense.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';

part 'group_details_state.freezed.dart';

enum GroupDetailsStatus { loading, ready, missing, failed }

@Freezed(makeCollectionsUnmodifiable: false)
abstract class GroupDetailsState with _$GroupDetailsState {
  const factory GroupDetailsState({
    @Default(GroupDetailsStatus.loading) GroupDetailsStatus status,
    HomeGroup? group,
    @Default(<GroupExpense>[]) List<GroupExpense> expenses,
    @Default(false) bool expensesFailed,
    GroupBalances? balances,
    int? currentParticipant,
    @Default(false) bool savingParticipant,
  }) = _GroupDetailsState;
}
