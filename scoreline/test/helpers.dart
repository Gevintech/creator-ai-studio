import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

/// A scripted scores endpoint. Every request time is recorded.
class FakeFeed {
  List<Map<String, dynamic>> games = [];
  bool stale = false;
  int status = 200;
  bool throwError = false;
  Completer<void>? hold; // while set, responses wait (request "in flight")
  final List<DateTime> times = [];
  final List<Uri> uris = [];

  late final http.Client client = MockClient((req) async {
    times.add(clock.now());
    uris.add(req.url);
    if (hold != null) await hold!.future;
    if (throwError) throw http.ClientException('network down');
    if (status != 200) return http.Response(jsonEncode({'error': 'busy'}), status);
    return http.Response(
      jsonEncode({'games': games, 'stale': stale, 'fetched_at': '2026-12-31T11:03:25.777Z'}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
}
