import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_expenses_interactor.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/edit_group/edit_group_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _Groups extends Mock implements HomeGroupsInteractor {}

class _Expenses extends Mock implements GroupExpensesInteractor {}

void main() {
  test('draft IDs remain unique when adding, removing and selecting participants', () async {
    const group = HomeGroup(id: 1, name: 'Trip', emoji: 'Trip', currencyCode: 'UAH', participants: ['Alex', 'Sam']);
    final groups = _Groups();
    final expenses = _Expenses();
    when(() => groups.getGroupById(group.id)).thenAnswer((_) async => const Right(group));
    when(() => expenses.load(group)).thenAnswer((_) async => const Right([]));

    final cubit = EditGroupCubit(groups: groups, expenses: expenses);
    addTearDown(cubit.close);
    await cubit.initialize(group.id);

    cubit.addParticipant();
    final first = cubit.state.participants.last;
    cubit.addParticipant();
    final second = cubit.state.participants.last;

    expect(first.key, isNull);
    expect(second.key, isNull);
    expect(first.id, isNot(second.id));

    cubit.renameParticipant(first, 'First');
    cubit.renameParticipant(second, 'Second');
    cubit.selectAdmin(second.id);

    expect(cubit.removeParticipant(first), isNull);
    cubit.addParticipant();
    final third = cubit.state.participants.last;
    expect(third.id, isNot(first.id));
    expect(third.id, isNot(second.id));

    final selected = cubit.state.participants.singleWhere(cubit.state.isSelectedAdmin);
    expect(selected.id, second.id);
    expect(selected.name, 'Second');

    expect(cubit.removeParticipant(selected), isNull);
    expect(cubit.state.adminId, isNull);
  });
}
