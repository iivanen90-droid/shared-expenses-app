import 'package:core/core.dart';
import 'package:main_shell_feature/src/domain/repository/profile_repository.dart';

abstract interface class ProfileSource {
  ProfileSnapshot get current;
  Stream<ProfileSnapshot> watch();
  Future<Either<AuthenticationFailure, Unit>> signOut();
}

final class ProfileSourceImpl implements ProfileSource {
  const ProfileSourceImpl({required this._auth, required this._sessions});
  final AuthService _auth;
  final AuthSessionSource _sessions;
  @override
  ProfileSnapshot get current {
    final account = _sessions.current;
    return (
      session: account.session,
      profile: account.session == AuthenticationStatus.signedIn ? _sessions.currentProfile : null,
      failure: account.failure,
    );
  }

  @override
  Stream<ProfileSnapshot> watch() => _sessions.watchChanges().map((_) => current);
  @override
  Future<Either<AuthenticationFailure, Unit>> signOut() => _auth.signOut();
}
