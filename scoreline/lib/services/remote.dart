import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../remote_settings.dart';

/// Reads the admin's settings from Firebase Realtime Database (/config, public read).
/// The last copy is kept on the phone so the app works offline and starts instantly.
class Remote extends ChangeNotifier {
  Remote({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  RemoteSettings settings = RemoteSettings.defaults;
  DateTime? _lastFetch;
  static const _key = 'remote_settings';

  Future<void> loadCached() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      if (s != null) settings = RemoteSettings.fromJson(jsonDecode(s));
    } catch (_) {}
  }

  /// Fetches fresh settings; at most once every 5 minutes unless [force].
  Future<void> refresh({bool force = false}) async {
    final last = _lastFetch;
    if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 5)) return;
    _lastFetch = DateTime.now();
    try {
      final r = await _client.get(Uri.parse('${AppConfig.firebaseDatabaseUrl}/config.json')).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final body = jsonDecode(r.body);
      if (body is! Map) return; // null until the admin saves settings for the first time
      settings = RemoteSettings.fromJson(body);
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(settings.toJson()));
      notifyListeners();
    } catch (_) {}
  }
}
