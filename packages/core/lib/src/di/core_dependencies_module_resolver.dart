import 'package:core/src/api_client/api_client.dart';
import 'package:core/src/api_client/dio_client.dart';
import 'package:core/src/analytics/analytics_tracker.dart';
import 'package:core/src/analytics/crash_reporting_service.dart';
import 'package:core/src/constants/environment_type.dart';
import 'package:core/src/di/dependency_provider.dart';
import 'package:core/src/preferences_storage/preferences_storage.dart';
import 'package:core/src/startup/startup_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:core/src/auth/auth_configuration.dart';
import 'package:core/src/auth/auth_service.dart';
import 'package:core/src/auth/auth_session_source.dart';
import 'package:core/src/secure_storage/secure_storage.dart';
import 'package:core/src/auth/supabase_auth_service.dart';
import 'package:core/src/database/remote_database.dart';
import 'package:core/src/database/supabase_database.dart';
import 'package:core/src/preferences_storage/language_preferences.dart';

abstract interface class CoreDependenciesModuleResolver {
  static void register({required EnvironmentType environment}) {
    DependencyProvider.registerLazySingleton<SecureStorage>(SecureStorageImpl.new);
    DependencyProvider.registerLazySingleton<AuthSessionStore>(AuthSessionStore.new);
    DependencyProvider.registerLazySingleton<AuthSessionSource>(() => DependencyProvider.get<AuthSessionStore>());
    DependencyProvider.registerLazySingleton<AuthService>(
      () => SupabaseAuthService(
        configuration: AuthConfiguration.fromDefines(environment),
        storage: DependencyProvider.get<SecureStorage>(),
        session: DependencyProvider.get<AuthSessionStore>(),
      ),
      dispose: (service) {
        if (service is SupabaseAuthService) return service.dispose();
      },
    );
    DependencyProvider.registerLazySingleton<StartupStatus>(StartupStatusImpl.new);
    DependencyProvider.registerLazySingleton<RemoteDatabase>(
      () => SupabaseDatabase(
        client: () {
          final service = DependencyProvider.get<AuthService>();
          return service is SupabaseAuthService ? service.client : null;
        },
      ),
    );
    DependencyProvider.registerLazySingleton<AnalyticsTrackerFactory>(
      () => AnalyticsTrackerFactoryImpl(enabled: environment.isDebug),
    );
    DependencyProvider.registerFactoryWithParams<AnalyticsTracker, String, void>(
      (screenName, _) => DependencyProvider.get<AnalyticsTrackerFactory>().create(screenName: screenName),
    );
    DependencyProvider.registerFactory<CrashReportingService>(CrashReportingServiceImpl.new);
    DependencyProvider.registerLazySingleton<ApiClient>(
      () => DioClient(crashReporting: DependencyProvider.get<CrashReportingService>()),
      dispose: (client) {
        if (client is DioClient) client.close(force: true);
      },
    );
    DependencyProvider.registerLazySingleton<PreferencesStorage>(
      () => PreferencesStorageImpl(preferences: SharedPreferencesAsync()),
    );
    DependencyProvider.registerLazySingleton<LanguagePreferences>(
      () => LanguagePreferencesImpl(preferences: DependencyProvider.get<PreferencesStorage>()),
    );
  }
}
