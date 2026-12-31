import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import '../remote_settings.dart';

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}

/// Read-only client for the main football API. Every response is cached in memory
/// for a short time, so tabs and back-navigation open instantly and phones don't
/// hammer the API.
class FootballApi {
  FootballApi({http.Client? client, this.base = defaultApiUrl}) : _client = client ?? http.Client();

  static FootballApi instance = FootballApi();

  final http.Client _client;
  String base;
  final Map<String, (DateTime, Object?)> _cache = {};
  final Map<String, Future<Object?>> _inFlight = {};

  Future<Object?> _get(String path, Duration ttl, {bool force = false}) {
    final key = '$base$path';
    final hit = _cache[key];
    if (!force && hit != null && clock.now().difference(hit.$1) < ttl) return Future.value(hit.$2);
    // (whenComplete must not return the removed future: it would wait on itself.)
    return _inFlight[key] ??= _fetch(key).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<Object?> _fetch(String url) async {
    http.Response r;
    try {
      r = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
    } catch (_) {
      final old = _cache[url];
      if (old != null) return old.$2; // offline: show the last copy
      throw const ApiException("Couldn't connect. Check your internet and try again.");
    }
    if (r.statusCode == 404) throw const ApiException('Not available for this match yet.');
    if (r.statusCode != 200) {
      final old = _cache[url];
      if (old != null) return old.$2;
      throw ApiException('The server is busy (${r.statusCode}). Try again in a moment.');
    }
    final body = jsonDecode(utf8.decode(r.bodyBytes));
    _cache[url] = (clock.now(), body);
    return body;
  }

  String _id(String v) => Uri.encodeComponent(v.trim());

  Future<MatchDetail> match(String id, {bool force = false}) async {
    final d = MatchDetail.fromJson(await _get('/match/${_id(id)}', const Duration(seconds: 15), force: force));
    if (d == null) throw const ApiException('Match details are not available.');
    return d;
  }

  Future<Commentary> commentary(String id, {bool force = false}) async =>
      Commentary.fromJson(await _get('/commentary/${_id(id)}', const Duration(seconds: 15), force: force));

  Future<LeagueTable> table(String key) async => LeagueTable.fromJson(await _get('/table/${_id(key)}', const Duration(minutes: 5)));

  Future<TeamInfo> team(String id) async {
    final t = TeamInfo.fromJson(await _get('/team/${_id(id)}', const Duration(minutes: 30)), id);
    if (t == null) throw const ApiException('Team details are not available.');
    return t;
  }

  Future<List<TopPlayer>> players() async => TopPlayer.listFromJson(await _get('/players', const Duration(hours: 6)));

  Future<List<NewsItem>> news({bool force = false}) async =>
      NewsItem.listFromJson(await _get('/news', const Duration(minutes: 10), force: force));
}
