import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'remote_settings.dart';
import 'services/ads.dart';
import 'services/remote.dart';
import 'services/scores.dart';
import 'theme.dart';

/// The app's single state: live scores, admin settings and what the user follows.
/// Nothing leaves the phone; there is no account.
class AppState extends ChangeNotifier {
  AppState({ScoresController? scores, Remote? remote})
      : scores = scores ?? ScoresController(),
        remote = remote ?? Remote() {
    this.scores.addListener(notifyListeners);
    this.remote.addListener(_applySettings);
  }

  final ScoresController scores;
  final Remote remote;
  final Set<String> followedTeams = {};
  String dismissedAnnouncement = '';
  int tab = 0;
  ThemeChoice themeChoice = ThemeChoice.system;
  Brightness platformBrightness = Brightness.dark;
  SharedPreferences? _prefs;

  RemoteSettings get settings => remote.settings;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    followedTeams.addAll(p.getStringList('teams') ?? const []);
    dismissedAnnouncement = p.getString('dismissed_announcement') ?? '';
    themeChoice = ThemeChoice.values.asNameMap()[p.getString('theme')] ?? ThemeChoice.system;
    platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    _applyTheme();
    await remote.loadCached();
    _applySettings(initial: true);
  }

  void _applySettings({bool initial = false}) {
    final s = remote.settings;
    Ads.settings = s;
    scores.configure(base: s.scoresUrl, pollSeconds: s.safePollSeconds);
    if (initial) {
      scores.setLeague(s.defaultLeague);
    } else if (scores.league != 'all' && !s.leagues.contains(scores.league)) {
      scores.setLeague(s.defaultLeague); // admin removed the league being viewed
    }
    notifyListeners();
  }

  /// Called on launch and whenever the app comes back to the front.
  void resume() {
    scores.start();
    remote.refresh();
  }

  void pause() => scores.stop();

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

  bool follows(String team) => followedTeams.contains(team);

  void toggleTeam(String team) {
    if (!followedTeams.remove(team)) followedTeams.add(team);
    _prefs?.setStringList('teams', followedTeams.toList()..sort());
    notifyListeners();
  }

  void dismissAnnouncement(String id) {
    dismissedAnnouncement = id;
    _prefs?.setString('dismissed_announcement', id);
    notifyListeners();
  }

  @override
  void dispose() {
    scores.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState super.notifier, required super.child});
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
