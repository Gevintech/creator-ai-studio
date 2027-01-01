import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../remote_settings.dart';
import 'logos.dart';
import 'scores.dart' show sameFixture;

/// Upcoming fixtures with exact kick-off times (and club/league crests), gathered by our
/// notifier worker from TheSportsDB and served in one cached request. The last copy is
/// kept on the phone so the schedule and crests show instantly on the next launch.
class Fixtures extends ChangeNotifier {
  Fixtures({http.Client? client, this.url = fixturesUrl}) : _client = client ?? http.Client();

  static const fixturesUrl = 'https://scoremate-notifier.gevintechsolutions.workers.dev/fixtures';
  static const _prefsKey = 'fixtures_v1';
  static const _refreshEvery = Duration(minutes: 30);

  final String url;
  final http.Client _client;
  Timer? _timer;
  bool _busy = false;
  DateTime? fetchedAt;

  /// Competition key -> fixtures, soonest first.
  final Map<String, List<Game>> _byLeague = {};

  /// Competition key -> badge URL.
  final Map<String, String> leagueBadges = {};

  List<Game> get all => [for (final l in _byLeague.values) ...l];
  List<Game> forLeague(String key) => _byLeague[key] ?? const [];
  bool get isEmpty => _byLeague.values.every((l) => l.isEmpty);

  /// Fixtures that kick off on [day] (phone's local date).
  List<Game> on(DateTime day) => [
        for (final g in all)
          if (g.kickoff != null && _sameDay(g.kickoff!, day)) g,
      ]..sort((a, b) => a.kickoff!.compareTo(b.kickoff!));

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Off in widget tests (no network).
  static bool enabled = !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');
  bool _loaded = false;

  /// On launch and when the app comes back: cached copy first, then a fresh one if due.
  Future<void> start(RemoteSettings settings) async {
    if (!enabled) return;
    if (!_loaded) {
      _loaded = true;
      await _loadCached(settings);
    }
    final due = fetchedAt == null || DateTime.now().difference(fetchedAt!) > const Duration(minutes: 10);
    if (due) unawaited(refresh(settings));
    _timer?.cancel();
    _timer = Timer.periodic(_refreshEvery, (_) => refresh(settings));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _loadCached(RemoteSettings settings) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_prefsKey);
      if (raw != null) apply(jsonDecode(raw), settings);
    } catch (_) {}
  }

  Future<void> refresh(RemoteSettings settings) async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final body = jsonDecode(r.body);
        if (body is Map && body['leagues'] is Map) {
          apply(body, settings);
          fetchedAt = DateTime.now();
          try {
            (await SharedPreferences.getInstance()).setString(_prefsKey, r.body);
          } catch (_) {}
        }
      }
    } catch (_) {
      // Keep what we have; try again at the next refresh.
    } finally {
      _busy = false;
    }
  }

  /// Reads the worker's payload: {leagues: {key: {name, badge, events: [...]}}, logos: {...}}.
  @visibleForTesting
  void apply(Object? body, RemoteSettings settings) {
    if (body is! Map) return;
    final names = {for (final l in settings.leagues) l.key: l};
    _byLeague.clear();
    leagueBadges.clear();
    final leagues = body['leagues'];
    if (leagues is Map) {
      leagues.forEach((k, v) {
        final key = '$k';
        if (v is! Map) return;
        final ref = names[key];
        final label = ref == null ? '${v['name'] ?? key}' : [ref.country, ref.name].where((s) => s.isNotEmpty).join(' · ');
        final badge = '${v['badge'] ?? ''}';
        if (badge.startsWith('https://')) leagueBadges[key] = badge;
        final games = <Game>[];
        for (final e in (v['events'] is List ? v['events'] as List : const [])) {
          final g = gameFrom(e, key, label, ref?.country ?? '');
          if (g != null) games.add(g);
        }
        games.sort((a, b) => a.kickoff!.compareTo(b.kickoff!));
        _byLeague[key] = games;
      });
    }
    final logos = body['logos'];
    if (logos is Map) {
      Logos.addKnown({
        for (final e in logos.entries)
          if ('${e.value}'.startsWith('https://')) '${e.key}': '${e.value}',
      });
    }
    notifyListeners();
  }

  static const _finals = {'FT', 'AET', 'AP', 'PEN', 'FT_PEN', 'MATCH FINISHED'};
  static const _stoppedStates = {'PST', 'POSTP', 'CANC', 'ABD', 'SUSP', 'AWD', 'WO', 'POSTPONED', 'CANCELLED'};

  @visibleForTesting
  static Game? gameFrom(Object? e, String key, String label, String country) {
    if (e is! Map) return null;
    final t = e['t'];
    final home = '${e['home'] ?? ''}'.trim(), away = '${e['away'] ?? ''}'.trim();
    if (t is! num || home.isEmpty || away.isEmpty) return null;
    final status = '${e['status'] ?? ''}'.trim().toUpperCase();
    final hs = e['hs'], as = e['as'];
    final done = _finals.contains(status) && hs is num && as is num;
    final stopped = _stoppedStates.contains(status);
    return Game(
      id: 'fx_${e['id']}',
      source: Source.fixture,
      league: label,
      leagueKey: key,
      country: country,
      home: home,
      away: away,
      homeScore: done ? hs.toInt() : 0,
      awayScore: done ? as.toInt() : 0,
      state: done || stopped ? GameState.post : GameState.pre,
      status: stopped ? (status == 'PST' ? 'Postp.' : status) : (done ? 'FT' : ''),
      kickoff: DateTime.fromMillisecondsSinceEpoch(t.toInt(), isUtc: true).toLocal(),
    );
  }

  /// [live] plus the fixtures of [day] that the live feeds don't already list.
  static List<Game> mergeDay(List<Game> live, List<Game> fixtures) => [
        ...live,
        for (final f in fixtures)
          if (!live.any((g) => sameFixture(g, f))) f,
      ];

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
