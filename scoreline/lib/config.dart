/// Fixed app settings. Everything an admin may change at run time is in
/// remote_settings.dart and edited from the ScoreMate Admin app.
class AppConfig {
  static const appName = 'ScoreMate';
  static const version = '3.3.8';

  /// Set by CI (--dart-define=BUILD_NUMBER=...). 0 in local runs and tests.
  static const buildNumber = int.fromEnvironment('BUILD_NUMBER');

  /// Firebase project creator-ai-76991, Realtime Database. Settings live at /config.
  static const firebaseDatabaseUrl = 'https://creator-ai-76991-default-rtdb.firebaseio.com';

  static const playStoreUrl = 'https://play.google.com/store/apps/details?id=com.creatorai.pro';
}
