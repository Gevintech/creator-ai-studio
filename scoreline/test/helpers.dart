import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A game in the backup feed's shape.
Map<String, dynamic> game(String id, String state,
        {int h = 0, int a = 0, String clock = '', String status = '', String league = 'Premier League', String home = 'Northbridge', String away = 'Kingsport'}) =>
    {
      'id': id,
      'league': league,
      'home': home,
      'away': away,
      'home_score': h,
      'away_score': a,
      'state': state,
      'clock': clock,
      'status': status.isEmpty ? clock : status,
      'source': 'internal',
    };

/// A match in the main API's shape. [status] is the minute ("67"), "HT", "FT" or a
/// kick-off time for games not started.
Map<String, dynamic> pm(String id, String status,
        {int h = 0,
        int a = 0,
        String home = 'Northbridge',
        String away = 'Kingsport',
        String homeId = '100',
        String awayId = '200',
        String leagueKey = 'EnglandPremierLeague',
        String league = 'Premier League',
        String country = 'England',
        String date = '31/12/2026',
        String time = '12:30',
        int homeRed = 0}) =>
    {
      'id': id,
      'time': time,
      'status': status,
      'scoretime': RegExp(r'^\d{1,2}:\d{2}$').hasMatch(status) ? '[ - ]' : '$h - $a',
      'date': date,
      'localteam': home,
      'visitorteam': away,
      'gs_localteamid': homeId,
      'gs_visitorteamid': awayId,
      'leagueKey': leagueKey,
      'leaguename': league,
      'filegroup': country,
      'localteamrc': '$homeRed',
      'visitorteamrc': '0',
    };

/// The main API's /live grouping.
List<Map<String, dynamic>> liveBody(List<Map<String, dynamic>> matches) {
  final byLeague = <String, List<Map<String, dynamic>>>{};
  for (final m in matches) {
    byLeague.putIfAbsent('${m['filegroup']}|${m['leaguename']}|${m['leagueKey']}', () => []).add(m);
  }
  final countries = <String, List<Map<String, dynamic>>>{};
  for (final e in byLeague.entries) {
    final p = e.key.split('|');
    countries.putIfAbsent(p[0], () => []).add({'league': p[1], 'key': p[2], 'matches': e.value});
  }
  return [for (final c in countries.entries) {'country': c.key, 'leagues': c.value}];
}

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// Scripted servers: the main football API and the backup live-scores feed.
class FakeFeed {
  // main API
  List<Map<String, dynamic>> primary = [];
  int primaryStatus = 200;
  bool primaryDown = false; // network error
  Map<String, String> pages = {}; // path -> JSON body, e.g. '/match/1'
  // backup feed
  List<Map<String, dynamic>> games = [];
  bool stale = false;
  int status = 200;
  bool throwError = false;

  Completer<void>? hold; // while set, responses wait (request "in flight")
  final List<DateTime> times = []; // main /live request times
  final List<Uri> uris = [];
  final List<DateTime> backupTimes = [];
  final List<String> pageHits = [];

  /// Both sources fail.
  set down(bool v) {
    primaryDown = v;
    throwError = v;
  }

  static const json = {'content-type': 'application/json; charset=utf-8'};

  late final http.Client client = MockClient((req) async {
    uris.add(req.url);
    final backup = req.url.host.startsWith('live-scores');
    if (req.url.path == '/live') {
      (backup ? backupTimes : times).add(clock.now());
    } else {
      pageHits.add(req.url.path);
    }
    if (hold != null) await hold!.future;
    if (backup) {
      if (throwError) throw http.ClientException('network down');
      if (status != 200) return http.Response(jsonEncode({'error': 'busy'}), status);
      return http.Response(
        jsonEncode({'games': games, 'stale': stale, 'fetched_at': '2026-12-31T11:03:25.777Z'}),
        200,
        headers: json,
      );
    }
    if (primaryDown) throw http.ClientException('network down');
    if (req.url.path == '/live') {
      if (primaryStatus != 200) return http.Response(jsonEncode({'error': 'busy'}), primaryStatus);
      return http.Response(jsonEncode(liveBody(primary)), 200, headers: json);
    }
    final page = pages[req.url.path];
    if (page == null) return http.Response('{"error":"Endpoint not found"}', 404);
    return http.Response.bytes(utf8.encode(page), 200, headers: json);
  });
}
