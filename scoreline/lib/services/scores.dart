import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import '../remote_settings.dart';

/// Polls GET {base}/live?league=... and keeps the games keyed by id, so rows update
/// in place. Rules from the endpoint's spec:
///  - fetch on start, then every [interval] (default 20 s), never two requests < 15 s apart
///  - skip a tick while a request is still in flight
///  - a failed fetch (503, 429, network) never clears the scores; it marks them delayed
///  - `stale: true` means delayed, not live
///  - stop when the app is in the background, refetch and restart when it returns
class ScoresController extends ChangeNotifier {
  ScoresController({http.Client? client, String base = defaultScoresUrl, int pollSeconds = 20, String league = 'all'})
      : _client = client ?? http.Client(),
        _base = base,
        _league = league,
        _interval = Duration(seconds: pollSeconds < minGapSeconds ? minGapSeconds : pollSeconds);

  static const minGapSeconds = 15;
  static const minGap = Duration(seconds: minGapSeconds);

  final http.Client _client;
  String _base;
  String _league;
  Duration _interval;

  final List<String> _order = [];
  final Map<String, Game> _games = {};
  bool _hasData = false;
  bool stale = false;
  bool lastFailed = false;
  DateTime? fetchedAt;
  DateTime? lastRequestAt;
  int requestCount = 0;

  bool _inFlight = false;
  bool _running = false;
  Timer? _timer;
  Timer? _pending;

  String get league => _league;
  Duration get interval => _interval;
  bool get running => _running;
  bool get inFlight => _inFlight;

  /// True until the first successful fetch for the current league.
  bool get loading => !_hasData;

  /// Delayed: the server sent a cached copy, or our last request failed.
  bool get delayed => _hasData && (stale || lastFailed);

  /// Failed before anything was ever shown.
  bool get failedEmpty => !_hasData && lastFailed;

  List<Game> get games => [for (final id in _order) _games[id]!];
  Game? byId(String id) => _games[id];

  void configure({String? base, int? pollSeconds}) {
    var restart = false;
    if (base != null && base != _base) {
      _base = base;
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

  /// Switch league. The list is cleared because it is different data, then refetched
  /// as soon as the 15 s gap allows.
  void setLeague(String slug) {
    if (slug == _league) return;
    _league = slug;
    _order.clear();
    _games.clear();
    _hasData = false;
    stale = false;
    lastFailed = false;
    notifyListeners();
    if (_running) start();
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
    final league = _league;
    try {
      final uri = Uri.parse('$_base/live').replace(queryParameters: {'league': league});
      final r = await _client.get(uri).timeout(const Duration(seconds: 12));
      if (league != _league) return; // league changed while this was in flight
      if (r.statusCode != 200) {
        lastFailed = true;
        return;
      }
      final body = jsonDecode(r.body);
      final list = body is Map ? body['games'] : null;
      if (list is! List) {
        lastFailed = true;
        return;
      }
      _apply(list);
      stale = body['stale'] == true;
      lastFailed = false;
      fetchedAt = DateTime.tryParse('${body['fetched_at']}')?.toLocal() ?? clock.now();
    } catch (_) {
      if (league == _league) lastFailed = true;
    } finally {
      _inFlight = false;
      notifyListeners();
    }
  }

  void _apply(List list) {
    final seen = <String>{};
    final order = <String>[];
    for (final raw in list) {
      final g = Game.fromJson(raw);
      if (g == null || !seen.add(g.id)) continue;
      final old = _games[g.id];
      // A finished game stays frozen at its final score.
      _games[g.id] = (old != null && old.state == GameState.post && g.state != GameState.post) ? old : g;
      order.add(g.id);
    }
    _games.removeWhere((id, _) => !seen.contains(id));
    _order
      ..clear()
      ..addAll(order);
    _hasData = true;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
