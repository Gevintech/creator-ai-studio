import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import '../remote_settings.dart';

/// Keeps the match list up to date, with games keyed by id so rows update in place.
///
/// Sources:
///  - main API `{api}/live`: games in play (scores, minute, red cards, team ids).
///  - backup feed `{backup}/live?league=all`: used for everything when the main API
///    fails, and otherwise only for today's upcoming and finished games (fetched at
///    most once a minute and never duplicating a main-API game).
///
/// Rules:
///  - fetch on start, then every [interval] (default 20 s), never two requests < 15 s apart
///  - skip a tick while a request is still in flight
///  - a failed fetch (503, 429, network) never clears the scores; it marks them delayed
///  - backup `stale: true` means delayed, not live
///  - stop when the app is in the background, refetch and restart when it returns
///  - a game that leaves the main live list is kept as finished for a few hours
class ScoresController extends ChangeNotifier {
  ScoresController({
    http.Client? client,
    String api = defaultApiUrl,
    String backup = defaultScoresUrl,
    bool backupEnabled = true,
    int pollSeconds = 20,
  })  : _client = client ?? http.Client(),
        _api = api,
        _backup = backup,
        _backupEnabled = backupEnabled,
        _interval = Duration(seconds: pollSeconds < minGapSeconds ? minGapSeconds : pollSeconds);

  static const minGapSeconds = 15;
  static const minGap = Duration(seconds: minGapSeconds);
  static const backupEvery = Duration(seconds: 60);
  static const keepFinished = Duration(hours: 3);

  final http.Client _client;
  String _api;
  String _backup;
  bool _backupEnabled;
  Duration _interval;

  final List<String> _order = [];
  final Map<String, Game> _games = {};
  // Main-API games that left the live list: id -> when it was last seen live.
  final Map<String, DateTime> _endedAt = {};
  List<Game> _primary = const [];
  List<Game> _backupGames = const [];
  DateTime? _backupAt;
  bool _hasData = false;
  bool stale = false;
  bool lastFailed = false;
  bool usingBackup = false;
  DateTime? fetchedAt;
  DateTime? lastRequestAt;
  int requestCount = 0;

  bool _inFlight = false;
  bool _running = false;
  Timer? _timer;
  Timer? _pending;

  Duration get interval => _interval;
  bool get running => _running;
  bool get inFlight => _inFlight;

  /// True until the first successful fetch.
  bool get loading => !_hasData;

  /// Delayed: the data is a cached copy, or our last request failed.
  bool get delayed => _hasData && (stale || lastFailed);

  /// Failed before anything was ever shown.
  bool get failedEmpty => !_hasData && lastFailed;

  List<Game> get games => [for (final id in _order) _games[id]!];
  Game? byId(String id) => _games[id];

  void configure({String? api, String? backup, bool? backupEnabled, int? pollSeconds}) {
    var restart = false;
    if (api != null && api != _api) {
      _api = api;
      restart = true;
    }
    if (backup != null && backup != _backup) {
      _backup = backup;
      _backupAt = null;
      restart = true;
    }
    if (backupEnabled != null && backupEnabled != _backupEnabled) {
      _backupEnabled = backupEnabled;
      if (!backupEnabled) _backupGames = const [];
      restart = true;
    }
    if (pollSeconds != null) {
      final d = Duration(seconds: pollSeconds < minGapSeconds ? minGapSeconds : pollSeconds);
      if (d != _interval) {
        _interval = d;
        restart = true;
      }
    }
    if (restart && _running) start();
  }

  void start() {
    _running = true;
    _timer?.cancel();
    refresh();
    _timer = Timer.periodic(_interval, (_) => refresh());
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
    _pending?.cancel();
    _pending = null;
  }

  Future<void> refresh() async {
    if (_inFlight) return;
    final now = clock.now();
    final last = lastRequestAt;
    if (last != null && now.difference(last) < minGap) {
      // Too soon: run once the gap has passed instead of firing early.
      _pending ??= Timer(minGap - now.difference(last), () {
        _pending = null;
        if (_running) refresh();
      });
      return;
    }
    _pending?.cancel();
    _pending = null;
    _inFlight = true;
    lastRequestAt = now;
    requestCount++;
    try {
      final primary = await _fetchPrimary();
      final needBackup = _backupEnabled && (primary == null || _backupAt == null || now.difference(_backupAt!) >= backupEvery);
      bool backupOk = false;
      if (needBackup) backupOk = await _fetchBackup(now);

      if (primary != null) {
        _primary = primary;
        usingBackup = false;
        stale = false;
        lastFailed = false;
        _merge(now);
        fetchedAt = clock.now();
      } else if (backupOk) {
        // Main API down: show the backup feed until it recovers.
        usingBackup = true;
        lastFailed = false;
        _merge(now);
      } else {
        lastFailed = true; // keep what is on screen
      }
    } catch (_) {
      lastFailed = true;
    } finally {
      _inFlight = false;
      notifyListeners();
    }
  }

  Future<List<Game>?> _fetchPrimary() async {
    try {
      final r = await _client.get(Uri.parse('$_api/live')).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(r.bodyBytes));
      if (body is! List && body is! Map) return null;
      return parsePrimaryLive(body);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _fetchBackup(DateTime now) async {
    try {
      final uri = Uri.parse('$_backup/live').replace(queryParameters: {'league': 'all'});
      final r = await _client.get(uri).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return false;
      final body = jsonDecode(utf8.decode(r.bodyBytes));
      final list = body is Map ? body['games'] : null;
      if (list is! List) return false;
      _backupGames = [for (final raw in list) Game.fromJson(raw)].whereType<Game>().toList();
      _backupAt = now;
      if (usingBackup || _primary.isEmpty) {
        stale = body['stale'] == true;
        fetchedAt = DateTime.tryParse('${body['fetched_at']}')?.toLocal() ?? clock.now();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  void _merge(DateTime now) {
    final next = <Game>[];
    final seen = <String>{};
    void add(Game g) {
      if (!seen.add(g.id)) return;
      final old = _games[g.id];
      // A finished game stays frozen at its final score.
      next.add((old != null && old.state == GameState.post && g.state != GameState.post) ? old : g);
    }

    if (!usingBackup) {
      for (final g in _primary) {
        _endedAt.remove(g.id);
        add(g);
      }
      // Live main-API games that just disappeared: keep them as finished for a while.
      for (final id in _order) {
        final old = _games[id];
        if (old == null || !old.isPrimary || seen.contains(id)) continue;
        final ended = _endedAt[id] ??= now;
        if (now.difference(ended) > keepFinished) continue;
        add(old.state == GameState.post ? old : old.copyWith(state: GameState.post, status: 'FT', clock: ''));
      }
      _endedAt.removeWhere((id, at) => now.difference(at) > keepFinished);
      // Today's other games from the backup feed, skipping ones the main API covers.
      final primaryGames = List.of(next);
      for (final g in _backupGames) {
        if (g.state == GameState.live) continue; // live games come from the main API
        if (primaryGames.any((p) => sameFixture(p, g))) continue;
        add(g);
      }
    } else {
      for (final g in _backupGames) {
        add(g);
      }
    }
    _games
      ..clear()
      ..addEntries(next.map((g) => MapEntry(g.id, g)));
    _order
      ..clear()
      ..addAll(next.map((g) => g.id));
    _hasData = true;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

const _generic = {'fc', 'cf', 'sc', 'afc', 'ac', 'club', 'de', 'the', 'cd', 'ud', 'sd', 'fk', 'sk', 'if', 'bk', 'calcio', 'football', 'cp', 'sv', 'vfb', 'vfl'};
const _accents = {'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'ã': 'a', 'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e', 'í': 'i', 'ï': 'i', 'ó': 'o', 'ö': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n', 'ç': 'c'};

List<String> _tokens(String name) {
  final lower = name.toLowerCase().split('').map((c) => _accents[c] ?? c).join();
  final all = lower.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
  final words = all.where((w) => !_generic.contains(w)).toList();
  return words.isEmpty ? all : words;
}

bool _wordMatch(String a, String b) => a == b || (a.length >= 3 && b.length >= 3 && (a.startsWith(b) || b.startsWith(a)));

/// Same team under two spellings: every word of the shorter name matches a word of
/// the longer one ("Man United" = "Manchester United", "Betis" = "Real Betis", but
/// "Manchester City" is not "Manchester United").
bool sameTeam(String x, String y) {
  var a = _tokens(x), b = _tokens(y);
  if (a.isEmpty || b.isEmpty) return false;
  if (a.length > b.length) (a, b) = (b, a);
  return a.every((w) => b.any((v) => _wordMatch(w, v)));
}

/// Whether two games from different sources are the same fixture.
bool sameFixture(Game a, Game b) => sameTeam(a.home, b.home) && sameTeam(a.away, b.away);
