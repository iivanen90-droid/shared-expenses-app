import 'package:core/core.dart';
import 'package:main_shell_feature/src/data/source/profile_source.dart';
import 'package:main_shell_feature/src/domain/repository/profile_repository.dart';

final class ProfileRepositoryImpl implements ProfileRepository {
  const ProfileRepositoryImpl({required this._source, required this._preferences});
  final ProfileSource _source;
  final PreferencesStorage _preferences;
  @override
  ProfileSnapshot get current => _source.current;
  @override
  Stream<ProfileSnapshot> watch() => _source.watch();

  @override
  Future<Either<AuthenticationFailure, Unit>> signOut() async {
    try {
      return await _source.signOut();
    } on Object {
      return const Left(AuthenticationFailure(AuthenticationFailureKind.connection));
    }
  }

  @override
  Future<Either<ProfilePreferencesFailure, Unit>> saveLanguage(AppLanguage language) async {
    try {
      await _preferences.writeString(key: appLanguageKey, value: language.name);
      return const Right(unit);
    } on Object {
      return const Left(ProfilePreferencesFailure());
    }
  }
}
