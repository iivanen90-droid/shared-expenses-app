import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage { en, uk }

const appLanguageKey = 'app.language';

Future<void> clearLegacyLocale() async {
  // easy_localization 3.0.8 ignores startLocale when its old key is cached.
  final legacy = await SharedPreferences.getInstance();
  if (legacy.containsKey('locale') && !await legacy.remove('locale')) {
    throw StateError('Unable to clear the legacy locale');
  }
}
