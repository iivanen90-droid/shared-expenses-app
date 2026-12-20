import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_sharing_interactor.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';
import 'package:home_feature/src/ui/join_group/join_group_cubit.dart';
import 'package:home_feature/src/ui/join_group/join_group_state.dart';

class _Sharing implements GroupSharingRepository {
  @override
  bool isSignedIn = true;
  int previews = 0;
  int joins = 0;
  Completer<Either<GroupSharingFailure, HomeGroup>>? joining;
  GroupInvitationPreview previewValue = const GroupInvitationPreview(
    name: 'Trip',
    emoji: 'T',
    participantName: 'Alex',
    alreadyMember: false,
  );

  @override
  Future<Either<GroupSharingFailure, GroupInvitationPreview>> preview(String token) async {
    previews++;
    return Right(previewValue);
  }

  @override
  Future<Either<GroupSharingFailure, HomeGroup>> join(String token, String name) async {
    joins++;
    final pending = joining;
    if (pending != null) return pending.future;
    return const Right(HomeGroup(id: 9, name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['Alex']));
  }

  @override
  Future<Either<GroupSharingFailure, GroupInvitation>> createInvitation(HomeGroup group, int? targetKey) =>
      throw UnimplementedError();

  @override
  Future<Either<GroupSharingFailure, Unit>> revokeInvitations(HomeGroup group) => throw UnimplementedError();
}

void main() {
  final link = 'sharedexpenses-dev://join#${'a' * 64}';
  late _Sharing repository;
  late JoinGroupCubit cubit;
  setUp(() {
    repository = _Sharing();
    const links = GroupInviteLink(AuthConfiguration(url: '', publishableKey: '', environment: EnvironmentType.dev));
    cubit = JoinGroupCubit(
      sharing: GroupSharingInteractor(repository: repository, links: links),
    );
    addTearDown(cubit.close);
  });

  test('joining requires a valid link, authorization and explicit confirmation', () async {
    cubit.updateInviteLink('invalid link');
    await cubit.submit();
    expect(cubit.state.failure, GroupSharingFailure.invalidLink);
    expect(repository.previews, 0);

    repository.isSignedIn = false;
    cubit.updateInviteLink(link);
    await cubit.submit();
    expect(cubit.state.status, JoinGroupStatus.signInRequired);
    expect(cubit.state.link, link);
    expect(repository.previews, 0);

    repository.isSignedIn = true;
    await cubit.submit();
    expect(cubit.state.status, JoinGroupStatus.previewed);
    expect(repository.joins, 0);
    expect(cubit.state.canConfirm, isTrue);
    await cubit.confirm();
    expect(cubit.state.groupId, 9);
    expect(repository.joins, 1);
  });

  test('generic invitations require a name and repeated confirmation is blocked', () async {
    repository.previewValue = const GroupInvitationPreview(name: 'Trip', emoji: 'T', alreadyMember: false);
    cubit.updateInviteLink(link);
    await cubit.submit();
    expect(cubit.state.canConfirm, isFalse);
    await cubit.confirm();
    expect(repository.joins, 0);

    cubit.updateName(' Alex ');
    final gate = Completer<Either<GroupSharingFailure, HomeGroup>>();
    repository.joining = gate;
    final joining = cubit.confirm();
    await cubit.confirm();
    expect(repository.joins, 1);
    gate.complete(const Left(GroupSharingFailure.connection));
    await joining;
    expect(cubit.state.failure, GroupSharingFailure.connection);
    expect(cubit.state.canConfirm, isTrue);
  });
}
