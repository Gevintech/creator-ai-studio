import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../remote_settings.dart';
import '../theme.dart';

/// AdMob: consent first (Google's UMP form where the law needs it), then banners and
/// an occasional full-screen ad. Everything is a no-op when [enabled] is false (tests).
class Ads {
  static bool enabled = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool _started = false;
  static InterstitialAd? _interstitial;
  static int _opens = 0;
  static DateTime _lastShown = DateTime.fromMillisecondsSinceEpoch(0);
  static final privacyOptionsRequired = ValueNotifier<bool>(false);

  /// ScoreMate Premium subscribers see no ads and no consent form.
  static bool premium = false;
  static bool _initCalled = false;

  /// Admin settings (on/off, frequency, ad unit ids). Updated by the app when they load.
  static RemoteSettings settings = RemoteSettings.defaults;

  static Future<void> init() async {
    if (!enabled || premium || _initCalled) return;
    _initCalled = true;
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          ConsentForm.loadAndShowConsentFormIfRequired((_) async {
            await _refreshPrivacyStatus();
            await _start();
          });
        },
        (_) => _start(),
      );
      // Consent from an earlier launch: ads can start straight away.
      if (await ConsentInformation.instance.canRequestAds()) await _start();
    } catch (_) {}
  }

  static Future<void> _refreshPrivacyStatus() async {
    try {
      privacyOptionsRequired.value = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {}
  }

  static Future<void> _start() async {
    if (_started) return;
    try {
      if (!await ConsentInformation.instance.canRequestAds()) return;
      _started = true;
      await MobileAds.instance.initialize();
      await _refreshPrivacyStatus();
      _loadInterstitial();
    } catch (_) {}
  }

  /// "Privacy choices" in More, for people who want to change their ad consent.
  static void showPrivacyOptions() {
    if (!enabled) return;
    try {
      ConsentForm.showPrivacyOptionsForm((_) => _refreshPrivacyStatus());
    } catch (_) {}
  }

  static void _loadInterstitial() {
    InterstitialAd.load(
      adUnitId: settings.interstitialUnit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (_) => _interstitial = null,
      ),
    );
  }

  /// Called when a match is opened: shows a full-screen ad only occasionally.
  static void onMatchOpened() {
    if (!enabled || premium || !_started || !settings.adsEnabled || !settings.interstitialEnabled) return;
    _opens++;
    final ad = _interstitial;
    if (ad == null) return;
    if (_opens % settings.interstitialEvery != 0) return;
    if (DateTime.now().difference(_lastShown) < Duration(minutes: settings.interstitialGapMinutes)) return;
    _lastShown = DateTime.now();
    _interstitial = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        _loadInterstitial();
      },
    );
    ad.show();
  }

  static bool get bannersOn => enabled && !premium && _started && settings.adsEnabled && settings.bannersEnabled;
}

/// A 320x50 banner placed between list sections. Takes no space until an ad loads.
class BannerSlot extends StatefulWidget {
  const BannerSlot({super.key});
  @override
  State<BannerSlot> createState() => _BannerSlotState();
}

class _BannerSlotState extends State<BannerSlot> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    if (!Ads.bannersOn) return;
    _ad = BannerAd(
      adUnitId: Ads.settings.bannerUnit,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) => mounted ? setState(() => _loaded = true) : null,
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    )..load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded || Ads.premium) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: C.adBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
      alignment: Alignment.center,
      child: SizedBox(width: ad.size.width.toDouble(), height: ad.size.height.toDouble(), child: AdWidget(ad: ad)),
    );
  }
}
