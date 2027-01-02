import 'services/fixtures.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'remote_settings.dart';
import 'services/ads.dart';
import 'services/logos.dart';
import 'predictions.dart';
import 'services/billing.dart';
import 'services/football_api.dart';
import 'services/push.dart';
import 'services/remote.dart';
import 'services/scores.dart';
import 'theme.dart';

/// A followed team. [id] is the main API's team id; teams seen only in the backup
/// feed have no id and are matched by name (no alerts for those).
class FollowedTeam {
  final String id;
  final String name;
  const FollowedTeam(this.id, this.name);
  String get key => id.isNotEmpty ? id : 'n:${name.toLowerCase()}';
  Map<String, String> toJson() => {'id': id, 'name': name};
}

/// The app's single state: live scores, admin settings, what the user follows and
/// their alert choices. Nothing leaves the phone except push topic subscriptions;
/// there is no account.
class AppState extends ChangeNotifier {
  AppState({ScoresController? scores, Remote? remote, PushService? push, FootballApi? api, Billing? billing, Fixtures? fixtures})
      : scores = scores ?? ScoresController(),
        fixtures = fixtures ?? Fixtures(),
        billing = billing ?? NoBilling(),
        remote = remote ?? Remote(),
        push = push ?? NoPush(),
        api = api ?? FootballApi.instance {
    this.scores.addListener(notifyListeners);
    this.scores.addListener(_settlePredictions);
    this.remote.addListener(_applySettings);
    this.fixtures.addListener(notifyListeners);
  }

  /// Upcoming fixtures with kick-off times (and crests) from our worker.
  final Fixtures fixtures;

  final ScoresController scores;
  final Remote remote;
  final PushService push;
  final FootballApi api;
  final Billing billing;

  /// ScoreMate Premium (no ads). Cached so ads never flash for subscribers.
  bool premium = false;
  bool billingAvailable = false;
  List<PremiumPlan> plans = const [];
  bool loadingPlans = false;
  StreamSubscription<BillingEvent>? _billingSub;

  /// Purchase results for the paywall to show (purchased, pending, canceled, error).
  final _billingEvents = StreamController<BillingEvent>.broadcast();
  Stream<BillingEvent> get billingEvents => _billingEvents.stream;

  final Map<String, FollowedTeam> _teams = {};
  final Map<String, DateTime> _matchAlerts = {}; // match id -> when the bell was set
  final Set<AlertKind> alertKinds = {...AlertKind.values};
  bool newsAlerts = true;
  bool featuredAlerts = true;
  bool pushAllowed = false;
  bool askedPushPermission = false;

  /// The full-screen "turn on alerts" prompt: how often and when it was last shown.
  int pushPromptCount = 0;
  DateTime? pushPromptAt;

  /// Score predictions, the daily visit streak and the best streak.
  final Map<String, Prediction> _predictions = {};
  int streak = 0;
  int bestStreak = 0;

  String dismissedAnnouncement = '';
  int tab = 0;
  ThemeChoice themeChoice = ThemeChoice.system;
  Brightness platformBrightness = Brightness.dark;
  SharedPreferences? _prefs;
  Set<String> _subscribed = {};
  Future<void>? _syncing;
  bool _syncAgain = false;

  /// Tapped notifications that should open a match.
  final _openMatch = StreamController<String>.broadcast();
  Stream<String> get openMatchRequests => _openMatch.stream;
  final _openLink = StreamController<String>.broadcast();
  Stream<String> get openLinkRequests => _openLink.stream;
  StreamSubscription<PushTap>? _tapSub;

  RemoteSettings get settings => remote.settings;
  List<FollowedTeam> get followedTeams => _teams.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  Set<String> get alertMatches => _matchAlerts.keys.toSet();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    try {
      final raw = jsonDecode(p.getString('teams_v2') ?? '[]');
      for (final t in raw as List) {
        final f = FollowedTeam('${t['id'] ?? ''}', '${t['name'] ?? ''}');
        if (f.name.isNotEmpty) _teams[f.key] = f;
      }
    } catch (_) {}
    // Teams followed in version 2 (names only).
    for (final name in p.getStringList('teams') ?? const <String>[]) {
      final f = FollowedTeam('', name);
      _teams.putIfAbsent(f.key, () => f);
    }
    try {
      final raw = jsonDecode(p.getString('match_alerts') ?? '{}') as Map;
      final now = DateTime.now();
      raw.forEach((k, v) {
        final at = DateTime.tryParse('$v');
        // Bells expire after two days: the match is long over.
        if (at != null && now.difference(at) < const Duration(days: 2)) _matchAlerts['$k'] = at;
      });
    } catch (_) {}
    final kinds = p.getStringList('alert_kinds');
    if (kinds != null) {
      alertKinds
        ..clear()
        ..addAll(AlertKind.values.where((k) => kinds.contains(k.name)));
    }
    newsAlerts = p.getBool('news_alerts') ?? true;
    featuredAlerts = p.getBool('featured_alerts') ?? true;
    askedPushPermission = p.getBool('asked_push') ?? false;
    pushPromptCount = p.getInt('push_prompts') ?? 0;
    final promptAt = p.getInt('push_prompt_at');
    pushPromptAt = promptAt == null ? null : DateTime.fromMillisecondsSinceEpoch(promptAt);
    try {
      for (final raw in jsonDecode(p.getString('predictions') ?? '[]') as List) {
        final pr = Prediction.fromJson(raw);
        if (pr != null) _predictions[pr.id] = pr;
      }
    } catch (_) {}
    _countVisit(p);
    _subscribed = (p.getStringList('push_topics') ?? const []).toSet();
    dismissedAnnouncement = p.getString('dismissed_announcement') ?? '';
    themeChoice = ThemeChoice.values.asNameMap()[p.getString('theme')] ?? ThemeChoice.system;
    premium = p.getBool('premium') ?? false;
    Ads.premium = premium;
    await Ads.loadSaved();
    await Logos.load();
    platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    _applyTheme();
    await remote.loadCached();
    _applySettings(initial: true);
  }

  /// Starts push: listens for taps and brings topic subscriptions up to date.
  Future<void> startPush() async {
    final ok = await push.init();
    if (!ok) return;
    _tapSub ??= push.taps.listen((t) {
      if (t.matchId.isNotEmpty) {
        _openMatch.add(t.matchId);
      } else if (t.link.startsWith('https://')) {
        _openLink.add(t.link); // news and admin pushes with a link open it inside the app
      }
    });
    pushAllowed = await push.permitted;
    notifyListeners();
    syncTopics();
  }

  // ---------- premium ----------

  /// Connects to Google Play and re-checks the subscription (it may have ended or been
  /// bought on another phone with the same Google account).
  Future<void> startBilling() async {
    billingAvailable = await billing.init();
    _billingSub ??= billing.events.listen((e) {
      if (e == BillingEvent.purchased) _setPremium(true);
      _billingEvents.add(e);
    });
    await refreshPremium();
  }

  /// Returns the new state, or null when Google Play couldn't be reached.
  Future<bool?> refreshPremium() async {
    final active = await billing.hasActive();
    if (active != null) _setPremium(active);
    return active;
  }

  Future<void> loadPlans() async {
    if (loadingPlans) return;
    loadingPlans = true;
    notifyListeners();
    if (!billingAvailable) billingAvailable = await billing.init();
    plans = await billing.plans();
    loadingPlans = false;
    notifyListeners();
  }

  Future<void> buyPremium(PremiumPlan plan) {
    Ads.skipNextAppOpen();
    return billing.buy(plan);
  }

  void _setPremium(bool v) {
    if (v == premium) return;
    premium = v;
    Ads.premium = v;
    Ads.premiumChanged();
    _prefs?.setBool('premium', v);
    // Subscription ended: ads (and the consent form) start again.
    if (!v) Ads.init();
    notifyListeners();
  }

  void _applySettings({bool initial = false}) {
    final s = remote.settings;
    Ads.settings = s;
    if (Logos.on != s.teamLogos) {
      Logos.on = s.teamLogos;
      Logos.changes.value++;
    }
    Logos.apiKey = s.logoApiKey;
    api.base = s.apiUrl;
    scores.configure(api: s.apiUrl, backup: s.scoresUrl, backupEnabled: s.backupEnabled, pollSeconds: s.safePollSeconds);
    if (!initial) syncTopics();
    notifyListeners();
  }

  /// Called on launch and whenever the app comes back to the front.
  void resume() {
    scores.start();
    remote.refresh();
    fixtures.start(remote.settings);
  }

  void pause() {
    scores.stop();
    fixtures.stop();
  }

  // ---------- theme ----------

  /// True when the white theme is showing.
  bool get isLight => switch (themeChoice) {
        ThemeChoice.light => true,
        ThemeChoice.dark => false,
        ThemeChoice.system => platformBrightness == Brightness.light,
      };

  void _applyTheme() => C.light = isLight;

  void setTheme(ThemeChoice choice) {
    themeChoice = choice;
    _prefs?.setString('theme', choice.name);
    _applyTheme();
    notifyListeners();
  }

  /// The phone switched between light and dark mode.
  void setPlatformBrightness(Brightness b) {
    if (b == platformBrightness) return;
    platformBrightness = b;
    _applyTheme();
    notifyListeners();
  }

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  // ---------- following ----------

  bool followsTeam(String id, String name) =>
      (id.isNotEmpty && _teams.containsKey(id)) || _teams.containsKey('n:${name.toLowerCase()}') ||
      (id.isEmpty && _teams.values.any((t) => t.name.toLowerCase() == name.toLowerCase()));

  bool followsGame(Game g) => followsTeam(g.homeId, g.home) || followsTeam(g.awayId, g.away);

  /// Follows or unfollows. Returns true when now following.
  bool toggleTeam(String id, String name) {
    final f = FollowedTeam(id, name);
    bool now;
    if (followsTeam(id, name)) {
      _teams.remove(f.key);
      _teams.remove('n:${name.toLowerCase()}');
      now = false;
    } else {
      _teams[f.key] = f;
      now = true;
    }
    _prefs?.setString('teams_v2', jsonEncode([for (final t in _teams.values) t.toJson()]));
    _prefs?.remove('teams');
    notifyListeners();
    syncTopics();
    return now;
  }

  bool hasMatchAlert(String id) => _matchAlerts.containsKey(id);

  bool toggleMatchAlert(String id) {
    final on = !_matchAlerts.containsKey(id);
    on ? _matchAlerts[id] = DateTime.now() : _matchAlerts.remove(id);
    _prefs?.setString('match_alerts', jsonEncode(_matchAlerts.map((k, v) => MapEntry(k, v.toIso8601String()))));
    notifyListeners();
    syncTopics();
    return on;
  }

  // ---------- alerts ----------

  void setAlertKind(AlertKind k, bool on) {
    on ? alertKinds.add(k) : alertKinds.remove(k);
    _prefs?.setStringList('alert_kinds', [for (final k in alertKinds) k.name]);
    notifyListeners();
    syncTopics();
  }

  void setNewsAlerts(bool on) {
    newsAlerts = on;
    _prefs?.setBool('news_alerts', on);
    notifyListeners();
    syncTopics();
  }

  void setFeaturedAlerts(bool on) {
    featuredAlerts = on;
    _prefs?.setBool('featured_alerts', on);
    notifyListeners();
    syncTopics();
  }

  /// Asks for notification permission once, the first time the user turns on an
  /// alert. Returns whether alerts can be shown.
  // ---------- alerts prompt ----------

  /// The full-screen prompt shows on first launch, then (while alerts stay off)
  /// at most once a day, up to 6 times in all.
  bool get shouldPromptPush {
    if (!settings.alertsEnabled || pushAllowed || pushPromptCount >= 6) return false;
    final at = pushPromptAt;
    return at == null || DateTime.now().difference(at) > const Duration(hours: 20);
  }

  void markPushPrompted() {
    pushPromptCount++;
    pushPromptAt = DateTime.now();
    _prefs?.setInt('push_prompts', pushPromptCount);
    _prefs?.setInt('push_prompt_at', pushPromptAt!.millisecondsSinceEpoch);
  }

  // ---------- predictions and streak ----------

  static String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';

  void _countVisit(SharedPreferences p) {
    final today = DateTime.now();
    final last = p.getString('streak_day');
    streak = p.getInt('streak') ?? 0;
    bestStreak = p.getInt('best_streak') ?? 0;
    if (last == _day(today)) return;
    streak = last == _day(today.subtract(const Duration(days: 1))) ? streak + 1 : 1;
    if (streak > bestStreak) bestStreak = streak;
    p.setString('streak_day', _day(today));
    p.setInt('streak', streak);
    p.setInt('best_streak', bestStreak);
  }

  List<Prediction> get predictions => _predictions.values.toList()
    ..sort((a, b) => (b.kickoff ?? DateTime(0)).compareTo(a.kickoff ?? DateTime(0)));

  Prediction? predictionFor(String id) => _predictions[id];

  int get predictionPoints => _predictions.values.fold(0, (t, p) => t + p.points);

  int get exactHits => _predictions.values.where((p) => p.exact).length;

  /// Picks can be made or changed until kick-off.
  // Fixtures from the schedule can't be settled (their ids differ from the live feed's).
  bool canPredict(Game g) => !g.isFixture && g.state == GameState.pre && (g.kickoff == null || g.kickoff!.isAfter(DateTime.now()));

  void predict(Game g, int h, int a) {
    if (!canPredict(g)) return;
    final old = _predictions[g.id];
    _predictions[g.id] = Prediction(
        id: g.id, home: g.home, away: g.away, league: g.league, kickoff: g.kickoff, h: h, a: a, doubled: old?.doubled ?? false);
    _savePredictions();
  }

  void doublePrediction(String id) {
    final p = _predictions[id];
    if (p == null || p.settled || p.doubled) return;
    _predictions[id] = p.copyWith(doubled: true);
    _savePredictions();
  }

  /// Scores finished matches (from the live feed or an opened match page).
  void settleFrom(Game g) {
    final p = _predictions[g.id];
    if (p == null || p.settled || g.state != GameState.post || !g.hasScore) return;
    _predictions[g.id] = p.copyWith(finalH: g.homeScore, finalA: g.awayScore);
    _savePredictions();
  }

  void _settlePredictions() {
    if (_predictions.values.every((p) => p.settled)) return;
    for (final g in scores.games) {
      settleFrom(g);
    }
  }

  void _savePredictions() {
    // Keep the newest 200.
    final keep = predictions.take(200).toList();
    _predictions
      ..clear()
      ..addEntries(keep.map((p) => MapEntry(p.id, p)));
    _prefs?.setString('predictions', jsonEncode([for (final p in keep) p.toJson()]));
    notifyListeners();
  }

  Future<bool> ensurePushPermission({bool force = false}) async {
    if (pushAllowed) return true;
    if (askedPushPermission && !force) return false;
    askedPushPermission = true;
    _prefs?.setBool('asked_push', true);
    pushAllowed = await push.requestPermission();
    notifyListeners();
    if (pushAllowed) syncTopics();
    return pushAllowed;
  }

  /// The FCM topics this phone should be subscribed to right now.
  Set<String> desiredTopics() {
    if (!settings.alertsEnabled) return {};
    final out = <String>{Topics.all};
    if (newsAlerts) out.add(Topics.news);
    for (final t in _teams.values) {
      if (t.id.isEmpty) continue;
      out.add(Topics.team(t.id));
      for (final k in alertKinds) {
        out.add(Topics.teamKind(t.id, k));
      }
    }
    for (final id in _matchAlerts.keys) {
      out.add(Topics.match(id));
      for (final k in alertKinds) {
        out.add(Topics.matchKind(id, k));
      }
    }
    if (featuredAlerts) {
      for (final k in alertKinds) {
        out.add(Topics.featured(k));
      }
    }
    return out.where(Topics.valid).toSet();
  }

  /// Subscribes/unsubscribes topics so they match [desiredTopics]. Calls made while
  /// a sync is running are merged into one more pass.
  Future<void> syncTopics() {
    if (_syncing != null) {
      _syncAgain = true;
      return _syncing!;
    }
    return _syncing = _sync().whenComplete(() {
      _syncing = null;
      if (_syncAgain) {
        _syncAgain = false;
        syncTopics();
      }
    });
  }

  Future<void> _sync() async {
    final want = desiredTopics();
    final add = want.difference(_subscribed), drop = _subscribed.difference(want);
    for (final t in drop) {
      try {
        await push.unsubscribe(t);
        _subscribed.remove(t);
      } catch (_) {}
    }
    for (final t in add) {
      try {
        await push.subscribe(t);
        _subscribed.add(t);
      } catch (_) {}
    }
    await _prefs?.setStringList('push_topics', _subscribed.toList()..sort());
  }

  @visibleForTesting
  Set<String> get subscribedTopics => {..._subscribed};

  void dismissAnnouncement(String id) {
    dismissedAnnouncement = id;
    _prefs?.setString('dismissed_announcement', id);
    notifyListeners();
  }

  @override
  void dispose() {
    _tapSub?.cancel();
    _billingSub?.cancel();
    _billingEvents.close();
    _openMatch.close();
    _openLink.close();
    scores.dispose();
    fixtures.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState super.notifier, required super.child});
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
