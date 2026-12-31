import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_feature/src/domain/entity/group_invitation.dart';
import 'package:home_feature/src/domain/entity/home_group.dart';
import 'package:home_feature/src/domain/interactor/group_sharing_interactor.dart';
import 'package:home_feature/src/domain/repository/group_sharing_repository.dart';
import 'package:home_feature/src/ui/join_group/join_group_cubit.dart';
import 'package:home_feature/src/ui/join_group/join_group_state.dart';
import 'package:home_feature/src/domain/interactor/home_groups_interactor.dart';
import 'package:home_feature/src/ui/group_share/group_share_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _Groups extends Mock implements HomeGroupsInteractor {}

class _Sharing implements GroupSharingRepository {
  @override
  bool isSignedIn = true;
  String account = 'owner';
  @override
  String? get currentUserId => isSignedIn ? account : null;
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

  final creating = Completer<Either<GroupSharingFailure, CreatedGroupInvitation>>();

  @override
  SharingResult<CreatedGroupInvitation> createInvitation(HomeGroup group, int? targetKey) => creating.future;

  @override
  Future<Either<GroupSharingFailure, Unit>> revokeInvitations(HomeGroup group) => throw UnimplementedError();
}

void main() {
  final link = 'sharedexpenses-dev://join#${'a' * 64}';
  late _Sharing repository;
  late JoinGroupCubit cubit;
  late GroupSharingInteractor sharing;
  setUp(() {
    repository = _Sharing();
    const links = GroupInviteLink(AuthConfiguration(url: '', publishableKey: '', environment: EnvironmentType.dev));
    sharing = GroupSharingInteractor(repository: repository, links: links);
    cubit = JoinGroupCubit(sharing: sharing);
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

  test('an invitation created for the previous account is discarded', () async {
    const group = HomeGroup(id: 1, name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['Alex']);
    final groups = _Groups();
    when(() => groups.getGroupById(1)).thenAnswer((_) async => const Right(group));
    final share = GroupShareCubit(groups: groups, sharing: sharing);
    addTearDown(share.close);
    await share.initialize(1);
    final creating = share.createInvitation(null);
    repository.account = 'other';
    final invitation = GroupInvitation(link: Uri.parse(link), expiresAt: DateTime(2027));
    final created = CreatedGroupInvitation(group: group, invitation: invitation);
    repository.creating.complete(Right(created));
    await creating;

    expect(share.state.invitation, isNull);
    expect(share.state.group, isNull);
    expect(share.state.failure, GroupSharingFailure.signedOut);
  });

  test('a different account cannot confirm an existing preview', () async {
    cubit.updateInviteLink(link);
    await cubit.submit();
    repository.account = 'other';
    await cubit.confirm();

    expect(repository.joins, 0);
    expect(cubit.state.preview, isNull);
    expect(cubit.state.link, link);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('a late join cannot open the previous account group', () async {
    cubit.updateInviteLink(link);
    await cubit.submit();
    final pending = Completer<Either<GroupSharingFailure, HomeGroup>>();
    repository.joining = pending;
    final joining = cubit.confirm();
    repository.account = 'other';
    const group = HomeGroup(id: 9, name: 'Trip', emoji: 'T', currencyCode: 'UAH', participants: ['Alex']);
    pending.complete(const Right(group));
    await joining;

    expect(cubit.state.groupId, isNull);
    expect(cubit.state.preview, isNull);
    expect(cubit.state.canSubmit, isTrue);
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
