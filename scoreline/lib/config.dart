/// App-wide settings. Change the name and the AdMob ids here.
class AppConfig {
  static const appName = 'ScoreLine';
  static const version = '2.0.0';

  /// Server routes in this repo (src/routes/api/public/football/*). The API key stays there.
  static const apiBase = 'https://genai-creative-suite.lovable.app/api/public/football';

  static const supportEmail = 'Gevintechsolutions@gmail.com';
  static const playStoreUrl = 'https://play.google.com/store/apps/details?id=com.creatorai.pro';

  // AdMob: Google's test ids until the real ones are set. The app id is also set in
  // tool/patch_android.py (ADMOB_APP_ID) because Android reads it from the manifest.
  static const bannerAdUnit = 'ca-app-pub-3940256099942544/6300978111';
  static const interstitialAdUnit = 'ca-app-pub-3940256099942544/1033173712';

  /// A full-screen ad at most every Nth match opened, and never twice within [interstitialGap].
  static const interstitialEvery = 4;
  static const interstitialGap = Duration(minutes: 3);

  /// How often open screens refresh while a match is live.
  static const liveRefresh = Duration(seconds: 30);
}
