import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models.dart';

class ApiException implements Exception {
  final String code;
  final String message;
  const ApiException(this.code, this.message);
  @override
  String toString() => message;

  /// Shown on screen.
  String get friendly => switch (code) {
        'not_configured' => 'Live scores are being set up. Please check back soon.',
        'limit' => 'Scores are busy right now. Please try again in a few minutes.',
        'offline' => 'No internet connection. Check your connection and try again.',
        _ => message.isEmpty ? 'Something went wrong. Please try again.' : message,
      };
}

/// Talks to this repo's football routes. Replaced by a fake in tests.
class FootballApi {
  FootballApi({http.Client? client, this.base = AppConfig.apiBase}) : _client = client ?? http.Client();
  final http.Client _client;
  final String base;

  static FootballApi instance = FootballApi();

  Future<Map<String, dynamic>> _get(String path, Map<String, String> query) async {
    final uri = Uri.parse('$base/$path').replace(queryParameters: query.isEmpty ? null : query);
    http.Response r;
    try {
      r = await _client.get(uri).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const ApiException('offline', 'No internet connection.');
    }
    Map<String, dynamic> body;
    try {
      body = (jsonDecode(r.body) as Map).cast<String, dynamic>();
    } catch (_) {
      throw ApiException('server', 'Server error ${r.statusCode}.');
    }
    if (r.statusCode >= 400 || body['error'] != null) {
      throw ApiException('${body['error'] ?? 'server'}', '${body['message'] ?? ''}');
    }
    return body;
  }

  /// Matches on the phone's local [day], grouped by league.
  Future<List<LeagueGroup>> matches(DateTime day) async {
    final d = DateTime(day.year, day.month, day.day);
    final date = '${d.year}-${two(d.month)}-${two(d.day)}';
    // Offset at midday of that day, so daylight-saving changes pick the right one.
    final offset = d.add(const Duration(hours: 12)).timeZoneOffset.inMinutes;
    final j = await _get('matches', {'date': date, 'offset': '$offset'});
    return (j['leagues'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => LeagueGroup.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<MatchDetail> match(int id) async => MatchDetail.fromJson(await _get('match', {'id': '$id'}));

  Future<Standings> standings(int league, int season) async =>
      Standings.fromJson(await _get('standings', {'league': '$league', 'season': '$season'}));

  Future<LeagueOverview> league(int id) async => LeagueOverview.fromJson(await _get('league', {'id': '$id'}));
}
