import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show ImageProvider;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Club crests from TheSportsDB, looked up by team name (the scores feeds have no logos).
///
/// Lookups happen lazily when a badge is drawn, newest request first, a few at a time
/// and under the free API's limit. Answers (including "no crest") are kept on the phone,
/// so each team is looked up once; misses are retried after a week.
class Logos {
  /// Off in widget tests (no network) and when the admin turns team logos off.
  static bool enabled = !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  /// The admin switch (RemoteSettings.teamLogos).
  static bool on = true;

  /// TheSportsDB API key: "123" is the free key; a paid key can be set in the admin app.
  static String apiKey = '123';

  /// Bumps whenever a crest arrives, so badges redraw.
  static final changes = ValueNotifier<int>(0);

  static final Map<String, _Entry> _cache = {};
  static final List<String> _queue = [];
  static final Set<String> _pending = {};
  static final List<DateTime> _recent = [];
  static int _running = 0;
  static SharedPreferences? _prefs;
  static Timer? _saveTimer;
  static Timer? _wakeTimer;
  static http.Client _client = http.Client();

  static const _maxPerMinute = 20;
  static DateTime _pausedUntil = DateTime.fromMillisecondsSinceEpoch(0);
  static const _parallel = 4;
  static const _retryMisses = Duration(days: 7);

  static Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(p.getString('logos_v1') ?? '{}') as Map;
      raw.forEach((k, v) {
        if (v is Map) _cache['$k'] = _Entry('${v['u'] ?? ''}', DateTime.fromMillisecondsSinceEpoch((v['t'] as num?)?.toInt() ?? 0));
      });
    } catch (_) {}
  }

  /// Screenshots and tests: known crests, drawn from local images instead of the network.
  static ImageProvider Function(String url)? testImage;

  @visibleForTesting
  static void seed(Map<String, String> crests) {
    crests.forEach((name, url) => _cache[_key(name)] = _Entry(url, DateTime.now()));
    changes.value++;
  }

  @visibleForTesting
  static void reset({http.Client? client}) {
    _cache.clear();
    _known.clear();
    _queue.clear();
    _pending.clear();
    _recent.clear();
    _running = 0;
    if (client != null) _client = client;
  }

  static String _key(String name) => name.trim().toLowerCase();

  /// Crests our worker already knows (from fixtures), keyed like the worker's teamKey.
  static final Map<String, String> _known = {};

  /// Same normalisation as the worker's teamKey(): lower case, accents off, letters and digits.
  @visibleForTesting
  static String teamKey(String name) {
    const map = {
      'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a', 'ã': 'a', 'å': 'a', 'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e', //
      'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i', 'ı': 'i', 'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o', //
      'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u', 'ñ': 'n', 'ç': 'c', 'ş': 's', 'ğ': 'g', 'ł': 'l', 'đ': 'd', 'ž': 'z', //
      'š': 's', 'č': 'c', 'ć': 'c', 'ß': 'ss', 'æ': 'ae',
    };
    final b = StringBuffer();
    for (final c in name.toLowerCase().split('')) {
      final m = map[c] ?? c;
      if (RegExp(r'^[a-z0-9]+$').hasMatch(m)) b.write(m);
    }
    return b.toString();
  }

  /// Adds crests from the fixtures payload: those teams then show at once, no lookup.
  static void addKnown(Map<String, String> byTeamKey) {
    if (byTeamKey.isEmpty) return;
    _known.addAll(byTeamKey);
    changes.value++;
  }

  static String? _fromKnown(String name) {
    if (_known.isEmpty) return null;
    for (final v in variants(name)) {
      final u = _known[teamKey(v)];
      if (u != null) return u;
    }
    return null;
  }

  /// The crest for [name], or null while unknown (a lookup is started) or when there is none.
  static String? urlFor(String name) {
    if (!enabled || !on || name.trim().isEmpty) return null;
    final k = _key(name);
    final e = _cache[k];
    if (e != null && e.url.isNotEmpty) return e.url;
    final known = _fromKnown(name);
    if (known != null) return known;
    if (e != null) {
      if (DateTime.now().difference(e.at) < _retryMisses) return null;
    }
    if (_pending.add(k)) {
      _queue.add(name.trim());
      _pump();
    }
    return null;
  }

  static void _pump() {
    while (_running < _parallel && _queue.isNotEmpty) {
      final now = DateTime.now();
      _recent.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
      if (_recent.length >= _maxPerMinute || now.isBefore(_pausedUntil)) {
        _wakeTimer ??= Timer(const Duration(seconds: 5), () {
          _wakeTimer = null;
          _pump();
        });
        return;
      }
      // Newest first: the badges on screen now.
      final name = _queue.removeLast();
      _recent.add(now);
      _running++;
      _lookup(name).whenComplete(() {
        _running--;
        _pump();
      });
    }
  }

  /// Names to try: as given, then without club-type words ("FC", "AFC", "CF", "SC").
  @visibleForTesting
  static List<String> variants(String name) {
    final out = <String>[name];
    final clean = name
        .replaceAll(RegExp(r'\b(FC|AFC|CF|SC|FK|SK|AC|CD|SD|CA)\b\.?', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isNotEmpty && clean.toLowerCase() != name.toLowerCase()) out.add(clean);
    return out;
  }

  /// Picks a football club from a TheSportsDB search answer, preferring an exact name.
  @visibleForTesting
  static String pick(Object? json, String name) {
    if (json is! Map || json['teams'] is! List) return '';
    final teams = (json['teams'] as List).whereType<Map>().where((t) => '${t['strSport'] ?? 'Soccer'}' == 'Soccer').toList();
    if (teams.isEmpty) return '';
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final want = norm(name);
    final exact = teams.where((t) => norm('${t['strTeam'] ?? ''}') == want || norm('${t['strTeamShort'] ?? ''}') == want);
    final t = exact.isNotEmpty ? exact.first : teams.first;
    final url = '${t['strBadge'] ?? t['strTeamBadge'] ?? ''}'.trim();
    return url.startsWith('https://') ? url : '';
  }

  static Future<void> _lookup(String name) async {
    final k = _key(name);
    var url = '';
    var answered = false;
    try {
      for (final v in variants(name)) {
        final uri = Uri.https('www.thesportsdb.com', '/api/v1/json/$apiKey/searchteams.php', {'t': v});
        final r = await _client.get(uri).timeout(const Duration(seconds: 10));
        if (r.statusCode == 429) {
          // Over the limit: pause all look-ups for a minute, then ask again.
          _pausedUntil = DateTime.now().add(const Duration(minutes: 1));
          break;
        }
        if (r.statusCode != 200) continue;
        answered = true;
        url = pick(jsonDecode(r.body), v);
        if (url.isNotEmpty) break;
      }
    } catch (_) {}
    _pending.remove(k);
    if (!answered) {
      // Limited: queue it again (after the others). Offline: the next draw asks again.
      if (DateTime.now().isBefore(_pausedUntil) && _pending.add(k)) _queue.insert(0, name);
      return;
    }
    _cache[k] = _Entry(url, DateTime.now());
    if (url.isNotEmpty) changes.value++;
    _saveSoon();
  }

  static void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), () {
      final data = {for (final e in _cache.entries) e.key: {'u': e.value.url, 't': e.value.at.millisecondsSinceEpoch}};
      _prefs?.setString('logos_v1', jsonEncode(data));
    });
  }

  /// A smaller copy of the crest for lists (TheSportsDB serves /tiny, /small and /medium).
  static String sized(String url, double size) {
    if (!url.contains('thesportsdb.com')) return url;
    // Sizes are 100, 200 and 350 px; phones draw 2-3 px per dp.
    if (size <= 34) return '$url/tiny';
    if (size <= 70) return '$url/small';
    return '$url/medium';
  }
}

class _Entry {
  const _Entry(this.url, this.at);
  final String url;
  final DateTime at;
}
