import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../remote_settings.dart';
import '../theme.dart';

/// AdMob: consent first (Google's UMP form where the law needs it), then
///  * banners between list sections,
///  * an occasional full-screen ad when a match is opened,
///  * an app-open ad when someone comes back to the app after a while,
///  * rewarded videos people choose to watch: unlock a match's details, or an ad-free hour.
/// Premium subscribers see none of it. Everything is a no-op when [enabled] is false (tests).
class Ads {
  static bool enabled = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool _started = false;
  static InterstitialAd? _interstitial;
  static RewardedAd? _rewarded;
  static RewardedInterstitialAd? _rewardedInterstitial;
  static AppOpenAd? _appOpen;
  static DateTime _appOpenLoadedAt = DateTime.fromMillisecondsSinceEpoch(0);
  static int _opens = 0;
  static DateTime _lastFullScreen = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime? _leftAt;
  static final DateTime _launchedAt = DateTime.now();
  static bool _fullScreenShowing = false;
  static bool _skipNextAppOpen = false;
  static final privacyOptionsRequired = ValueNotifier<bool>(false);

  /// True while a rewarded video can be shown (the unlock buttons appear only then).
  static final rewardReady = ValueNotifier<bool>(false);

  /// Bumps when unlocks or the ad-free time change, so screens rebuild.
  static final changes = ValueNotifier<int>(0);

  /// ScoreMate Premium subscribers see no ads and no consent form.
  static bool premium = false;
  static bool _initCalled = false;

  /// Admin settings (on/off, frequency, ad unit ids). Updated by the app when they load.
  static RemoteSettings settings = RemoteSettings.defaults;

  static final Map<String, DateTime> _unlocked = {};
  static DateTime _adFreeUntil = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime _unlockAllUntil = DateTime.fromMillisecondsSinceEpoch(0);
  static int _navs = 0;
  static bool _nextNavRewarded = true;
  static final Set<String> _autoAsked = {};
  static SharedPreferences? _prefs;

  /// Ad-free: Premium, or an ad-free hour earned with a rewarded video.
  static bool get adFree => premium || DateTime.now().isBefore(_adFreeUntil);
  static DateTime get adFreeUntil => _adFreeUntil;

  static Future<void> loadSaved() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      _adFreeUntil = DateTime.fromMillisecondsSinceEpoch(p.getInt('ad_free_until') ?? 0);
      _unlockAllUntil = DateTime.fromMillisecondsSinceEpoch(p.getInt('unlock_all_until') ?? 0);
      final raw = jsonDecode(p.getString('unlocked_matches') ?? '{}') as Map;
      final now = DateTime.now();
      raw.forEach((k, v) {
        final until = DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
        if (until.isAfter(now)) _unlocked['$k'] = until;
      });
    } catch (_) {}
  }

  static Future<void> init() async {
    if (!enabled || premium || _initCalled) return;
    _initCalled = true;
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), () async {
        ConsentForm.loadAndShowConsentFormIfRequired((_) async {
          await _refreshPrivacyStatus();
          await _start();
        });
      }, (_) => _start());
      // Consent from an earlier launch: ads can start straight away.
      if (await ConsentInformation.instance.canRequestAds()) await _start();
    } catch (_) {}
  }

  static Future<void> _refreshPrivacyStatus() async {
    try {
      privacyOptionsRequired.value =
          await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;
    } catch (_) {}
  }

  static bool _starting = false;

  static Future<void> _start() async {
    if (_started || _starting) return;
    _starting = true;
    try {
      if (!await ConsentInformation.instance.canRequestAds()) return;
      await MobileAds.instance.initialize();
      _started = true;
      await _refreshPrivacyStatus();
      _loadInterstitial();
      _loadRewarded();
      _loadRewardedInterstitial();
      _loadAppOpen();
    } catch (_) {
    } finally {
      _starting = false;
    }
  }

  /// "Privacy choices" in More, for people who want to change their ad consent.
  static void showPrivacyOptions() {
    if (!enabled) return;
    try {
      ConsentForm.showPrivacyOptionsForm((_) => _refreshPrivacyStatus());
    } catch (_) {}
  }

  // ---------- loading ----------

  static void _loadInterstitial() {
    if (!_started) return;
    try {
      if (!settings.interstitialEnabled) return;
      InterstitialAd.load(
        adUnitId: settings.interstitialUnit,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) => _interstitial = ad,
          onAdFailedToLoad: (_) {
            _interstitial = null;
            Future.delayed(const Duration(minutes: 1), _loadInterstitial);
          },
        ),
      );
    } catch (_) {}
  }

  static void _updateRewardReady() =>
      rewardReady.value = settings.rewardedEnabled && !premium && (_rewarded != null || _rewardedInterstitial != null);

  static void _loadRewarded() {
    if (!_started) return;
    try {
      if (!settings.rewardedEnabled) return;
      RewardedAd.load(
        adUnitId: settings.rewardedUnit,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _rewarded = ad;
            _updateRewardReady();
          },
          onAdFailedToLoad: (_) {
            _rewarded = null;
            _updateRewardReady();
            Future.delayed(const Duration(minutes: 1), _loadRewarded);
          },
        ),
      );
    } catch (_) {}
  }

  static void _loadRewardedInterstitial() {
    if (!_started) return;
    try {
      if (!settings.rewardedEnabled) return;
      RewardedInterstitialAd.load(
        adUnitId: settings.rewardedInterstitialUnit,
        request: const AdRequest(),
        rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _rewardedInterstitial = ad;
            _updateRewardReady();
          },
          onAdFailedToLoad: (_) {
            _rewardedInterstitial = null;
            _updateRewardReady();
            Future.delayed(const Duration(minutes: 2), _loadRewardedInterstitial);
          },
        ),
      );
    } catch (_) {}
  }

  static void _loadAppOpen() {
    if (!_started) return;
    try {
      if (!settings.appOpenEnabled) return;
      AppOpenAd.load(
        adUnitId: settings.appOpenUnit,
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            _appOpen = ad;
            _appOpenLoadedAt = DateTime.now();
          },
          onAdFailedToLoad: (_) {
            _appOpen = null;
            Future.delayed(const Duration(minutes: 2), _loadAppOpen);
          },
        ),
      );
    } catch (_) {}
  }

  static FullScreenContentCallback<T> _callback<T extends Ad>(void Function() reload) => FullScreenContentCallback<T>(
    onAdShowedFullScreenContent: (_) => _fullScreenShowing = true,
    onAdDismissedFullScreenContent: (a) {
      _fullScreenShowing = false;
      _lastFullScreen = DateTime.now();
      a.dispose();
      reload();
    },
    onAdFailedToShowFullScreenContent: (a, _) {
      _fullScreenShowing = false;
      a.dispose();
      reload();
    },
  );

  static void _safeShow(Future<void> Function() show, {void Function()? onFail}) {
    try {
      show().catchError((Object _) {
        _fullScreenShowing = false;
        onFail?.call();
      });
    } catch (_) {
      _fullScreenShowing = false;
      onFail?.call();
    }
  }

  // ---------- full-screen ad when opening a match ----------

  static bool get _canShowFullScreen => enabled && _started && !adFree && settings.adsEnabled && !_fullScreenShowing;

  /// Called when a match is opened: shows a full-screen ad only occasionally.
  static void onMatchOpened() {
    if (!_canShowFullScreen || !settings.interstitialEnabled) return;
    _opens++;
    final ad = _interstitial;
    if (ad == null) return;
    if (_opens % settings.interstitialEvery != 0) return;
    if (DateTime.now().difference(_lastFullScreen) < Duration(minutes: settings.interstitialGapMinutes)) return;
    _interstitial = null;
    ad.fullScreenContentCallback = _callback<InterstitialAd>(_loadInterstitial);
    _safeShow(ad.show);
  }

  // ---------- app-open ad ----------

  /// The next return to the app is caused by us (link, share sheet, Google Play), not the user.
  static void skipNextAppOpen() => _skipNextAppOpen = true;

  static void onPaused() => _leftAt ??= DateTime.now();

  /// Called when the app comes back to the front.
  static void onResumed() {
    final left = _leftAt;
    _leftAt = null;
    if (_skipNextAppOpen) {
      _skipNextAppOpen = false;
      return;
    }
    if (left == null || !_canShowFullScreen || !settings.appOpenEnabled) return;
    final now = DateTime.now();
    if (now.difference(_launchedAt) < const Duration(minutes: 2)) return;
    if (now.difference(left) < const Duration(seconds: 30)) return; // a quick glance at another app
    if (now.difference(_lastFullScreen) < Duration(minutes: settings.appOpenGapMinutes)) return;
    final ad = _appOpen;
    // App-open ads expire after 4 hours.
    if (ad == null || now.difference(_appOpenLoadedAt) > const Duration(hours: 4)) {
      ad?.dispose();
      _appOpen = null;
      _loadAppOpen();
      return;
    }
    _appOpen = null;
    ad.fullScreenContentCallback = _callback<AppOpenAd>(_loadAppOpen);
    _safeShow(ad.show);
  }

  // ---------- rewarded ----------

  static bool isUnlocked(String matchId) {
    if (!enabled || premium || !settings.adsEnabled || !settings.rewardedEnabled) return true;
    final now = DateTime.now();
    if (now.isBefore(_unlockAllUntil)) return true;
    final until = _unlocked[matchId];
    return until != null && until.isAfter(now);
  }

  static void _save() {
    _prefs?.setInt('ad_free_until', _adFreeUntil.millisecondsSinceEpoch);
    _prefs?.setInt('unlock_all_until', _unlockAllUntil.millisecondsSinceEpoch);
    _prefs?.setString('unlocked_matches', jsonEncode({for (final e in _unlocked.entries) e.key: e.value.millisecondsSinceEpoch}));
    changes.value++;
  }

  static void _unlock(String matchId) {
    _unlocked[matchId] = DateTime.now().add(const Duration(hours: 24));
    _save();
  }

  static void _grantAdFree() {
    _adFreeUntil = DateTime.now().add(Duration(minutes: settings.adFreeMinutes));
    _save();
  }

  /// Shows a rewarded video (or a rewarded interstitial as a fallback) and runs [onReward]
  /// once it was earned. With no ad available the reward is given anyway: nobody is stuck.
  static void _showRewarded(void Function() onReward) {
    final rewarded = _rewarded;
    final fallback = _rewardedInterstitial;
    if (!enabled || !_started || (rewarded == null && fallback == null)) {
      onReward();
      return;
    }
    var earned = false;
    void done() {
      if (earned) onReward();
    }

    if (rewarded != null) {
      _rewarded = null;
      rewarded.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
        onAdShowedFullScreenContent: (_) => _fullScreenShowing = true,
        onAdDismissedFullScreenContent: (a) {
          _fullScreenShowing = false;
          _lastFullScreen = DateTime.now();
          a.dispose();
          done();
          _loadRewarded();
        },
        onAdFailedToShowFullScreenContent: (a, _) {
          _fullScreenShowing = false;
          a.dispose();
          onReward();
          _loadRewarded();
        },
      );
      _safeShow(() => rewarded.show(onUserEarnedReward: (_, _) => earned = true), onFail: onReward);
    } else {
      _rewardedInterstitial = null;
      fallback!.fullScreenContentCallback = FullScreenContentCallback<RewardedInterstitialAd>(
        onAdShowedFullScreenContent: (_) => _fullScreenShowing = true,
        onAdDismissedFullScreenContent: (a) {
          _fullScreenShowing = false;
          _lastFullScreen = DateTime.now();
          a.dispose();
          done();
          _loadRewardedInterstitial();
        },
        onAdFailedToShowFullScreenContent: (a, _) {
          _fullScreenShowing = false;
          a.dispose();
          onReward();
          _loadRewardedInterstitial();
        },
      );
      _safeShow(() => fallback.show(onUserEarnedReward: (_, _) => earned = true), onFail: onReward);
    }
    _updateRewardReady();
  }

  static void unlockMatch(String matchId) => _showRewarded(() => _unlock(matchId));

  static void earnAdFreeTime() => _showRewarded(_grantAdFree);

  static void _unlockAll() {
    _unlockAllUntil = DateTime.now().add(Duration(minutes: settings.unlockAllMinutes));
    _save();
  }

  // ---------- rewarded interstitials at natural breaks ----------
  // Google allows a rewarded interstitial without a tap first, but only after an intro
  // screen that says what the reward is and lets people skip. Rewarded videos stay opt-in.

  static bool get _rewardedInterstitialReady => _canShowFullScreen && settings.rewardedEnabled && _rewardedInterstitial != null;

  static void _showRewardedInterstitialAd(void Function() onReward) {
    final ad = _rewardedInterstitial;
    if (ad == null) return;
    _rewardedInterstitial = null;
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedInterstitialAd>(
      onAdShowedFullScreenContent: (_) => _fullScreenShowing = true,
      onAdDismissedFullScreenContent: (a) {
        _fullScreenShowing = false;
        _lastFullScreen = DateTime.now();
        a.dispose();
        if (earned) onReward();
        _loadRewardedInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        _fullScreenShowing = false;
        a.dispose();
        _loadRewardedInterstitial();
      },
    );
    _safeShow(() => ad.show(onUserEarnedReward: (_, _) => earned = true));
    _updateRewardReady();
  }

  /// Footer tab changes: every [RemoteSettings.navAdEvery]th one (and not within
  /// [RemoteSettings.navAdGapMinutes] of another full-screen ad) shows a full-screen ad,
  /// in turn a rewarded interstitial (reward: every match's details) and a plain one.
  static Future<void> onNavigate(BuildContext context) async {
    if (!_canShowFullScreen || !settings.navAdsEnabled) return;
    _navs++;
    if (_navs % settings.navAdEvery != 0) return;
    if (DateTime.now().difference(_lastFullScreen) < Duration(minutes: settings.navAdGapMinutes)) return;
    final rewardedTurn = _nextNavRewarded && _rewardedInterstitialReady && DateTime.now().isAfter(_unlockAllUntil);
    if (rewardedTurn) {
      _nextNavRewarded = false;
      final go = await rewardIntro(context, 'Unlock all match stats', 'Line-ups, stats, commentary and H2H for every match for ${_duration(settings.unlockAllMinutes)}.');
      if (go) _showRewardedInterstitialAd(_unlockAll);
      return;
    }
    final ad = _interstitial;
    if (ad == null || !settings.interstitialEnabled) return;
    _nextNavRewarded = true;
    _interstitial = null;
    ad.fullScreenContentCallback = _callback<InterstitialAd>(_loadInterstitial);
    _safeShow(ad.show);
  }

  /// Opening a locked tab: after a 5 s intro with Skip, the rewarded interstitial starts by
  /// itself. Returns false when nothing was shown (skipped, asked already, or no ad ready),
  /// so the tab keeps its "watch video" button. With no ad loaded at all, it just unlocks.
  static Future<bool> autoUnlock(BuildContext context, String matchId, String what) async {
    if (isUnlocked(matchId) || !settings.autoUnlock || !_autoAsked.add(matchId)) return false;
    if (!_rewardedInterstitialReady) {
      if (enabled && _started && _rewarded == null && _rewardedInterstitial == null) {
        _unlock(matchId); // nothing to show: nobody is stuck
        return true;
      }
      return false;
    }
    final go = await rewardIntro(context, 'Unlock $what', 'Line-ups, stats, commentary and H2H for this match for 24 hours.');
    if (!go) return false;
    _showRewardedInterstitialAd(() => _unlock(matchId));
    return true;
  }

  static String _duration(int minutes) => minutes % 60 == 0 ? '${minutes ~/ 60} hour${minutes == 60 ? '' : 's'}' : '$minutes minutes';

  /// The intro Google requires before a rewarded interstitial: reward, countdown, Skip.
  static Future<bool> rewardIntro(BuildContext context, String title, String reward) async {
    if (!context.mounted) return false;
    final r = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RewardIntro(title: title, reward: reward),
    );
    return r ?? false;
  }

  /// Any other opt-in reward (e.g. double prediction points).
  static void watchForReward(void Function() onReward) => _showRewarded(onReward);

  /// Opening a news story counts like opening a match for the (capped) full-screen ad.
  static void onArticleOpened() => onMatchOpened();

  static bool get bannersOn => enabled && !adFree && _started && settings.adsEnabled && settings.bannersEnabled;

  /// Called when Premium starts or ends.
  static void premiumChanged() {
    _updateRewardReady();
    changes.value++;
  }
}

/// A banner (320x50, or 300x250 when [BannerSlot.large]) placed between list sections. Takes no space until an ad loads.
class BannerSlot extends StatefulWidget {
  const BannerSlot({super.key, this.large = false});

  /// A 300x250 medium rectangle instead of a 320x50 banner (when the admin allows).
  final bool large;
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
      size: widget.large && Ads.settings.bigAdsEnabled ? AdSize.mediumRectangle : AdSize.banner,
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
    if (ad == null || !_loaded || Ads.adFree) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: C.adBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.line),
      ),
      alignment: Alignment.center,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}

class _RewardIntro extends StatefulWidget {
  const _RewardIntro({required this.title, required this.reward});
  final String title;
  final String reward;
  @override
  State<_RewardIntro> createState() => _RewardIntroState();
}

class _RewardIntroState extends State<_RewardIntro> {
  int _left = 5;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_left <= 1) {
        t.cancel();
        Navigator.of(context).pop(true);
      } else {
        setState(() => _left--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: C.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 6),
        SizedBox(
          width: 64,
          height: 64,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(child: CircularProgressIndicator(value: _left / 5, strokeWidth: 5, color: C.lime, backgroundColor: C.bar)),
            Text('$_left', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          ]),
        ),
        const SizedBox(height: 16),
        Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text(widget.reward, textAlign: TextAlign.center, style: TextStyle(color: C.muted2, height: 1.4)),
        const SizedBox(height: 8),
        Text('A short video starts in $_left s.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 12.5)),
      ]),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Skip', style: TextStyle(color: C.muted, fontWeight: FontWeight.w700))),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.onLime, shape: const StadiumBorder()),
          child: const Text('Watch now', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}
