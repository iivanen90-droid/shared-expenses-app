import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:main_shell_feature/src/data/source/profile_source.dart';
import 'package:main_shell_feature/src/data/repository/profile_repository_impl.dart';
import 'package:main_shell_feature/src/domain/interactor/profile_interactor.dart';

void main() {
  test('signed-out snapshots exclude stale profile fields', () {
    final auth = _Auth();
    final interactor = ProfileInteractorImpl(
      repository: ProfileRepositoryImpl(
        source: ProfileSourceImpl(auth: auth, sessions: auth),
        preferences: _Preferences(),
      ),
    );
    final snapshot = interactor.current;
    expect(snapshot.session, AuthenticationStatus.signedOut);
    expect(snapshot.profile, isNull);
  });
  test('storage and unexpected logout exceptions become safe typed failures', () async {
    final auth = _Auth();
    final preferences = _Preferences();
    final interactor = ProfileInteractorImpl(
      repository: ProfileRepositoryImpl(
        source: ProfileSourceImpl(auth: auth, sessions: auth),
        preferences: preferences,
      ),
    );
    expect((await interactor.saveLanguage(AppLanguage.en)).isRight(), isTrue);
    expect(preferences.values, {appLanguageKey: 'en'});
    preferences.fail = true;
    expect((await interactor.saveLanguage(AppLanguage.uk)).isLeft(), isTrue);
    expect(preferences.values, {appLanguageKey: 'en'});
    expect((await interactor.signOut()).isLeft(), isTrue);
  });
}

class _Preferences implements PreferencesStorage {
  final values = <String, String>{};
  bool fail = false;

  @override
  Future<void> writeString({required String key, required String value}) async {
    if (fail) throw StateError('Test write failure');
    values[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth implements AuthService, AuthSessionSource {
  @override
  AuthenticationSnapshot get current => (session: AuthenticationStatus.signedOut, failure: null);
  @override
  AuthenticationProfile? get currentProfile =>
      const AuthenticationProfile(name: 'Old User', email: 'old@example.invalid');
  @override
  Future<void> initialize() async {}
  @override
  Stream<AuthenticationSnapshot> watchChanges() => const Stream.empty();
  @override
  Future<Either<AuthenticationFailure, Unit>> signOut() async => throw StateError('Test logout failure');
  @override
  Future<Either<AuthenticationFailure, Unit>> launchSignIn({required AuthSource source}) async => const Right(unit);
}
