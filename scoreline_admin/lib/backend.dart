import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'remote_settings.dart';

const databaseUrl = 'https://creator-ai-76991-default-rtdb.firebaseio.com';

class FeedCheck {
  final int status;
  final int millis;
  final List<Map<String, dynamic>> games;
  final bool stale;
  final String fetchedAt;
  final String? error;
  const FeedCheck({this.status = 0, this.millis = 0, this.games = const [], this.stale = false, this.fetchedAt = '', this.error});
  bool get ok => status == 200 && error == null;
  int get live => games.where((g) => g['state'] == 'in').length;
}

class SavedConfig {
  final RemoteSettings settings;
  final DateTime? updatedAt;
  final String updatedBy;
  final bool exists;
  const SavedConfig(this.settings, {this.updatedAt, this.updatedBy = '', this.exists = true});
}

/// Everything the panel needs from outside. Firebase in the app, a fake in tests.
abstract class AdminBackend {
  String? get email;
  String? get uid;
  Stream<String?> get userChanges;
  Future<void> signIn(String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
  Future<bool> isAdmin();
  Future<SavedConfig> load();
  Future<void> save(RemoteSettings settings);
  Future<List<String>> admins();
  Future<void> setAdmin(String uid, bool admin);

  Future<FeedCheck> checkFeed(String baseUrl, String league, {http.Client? client}) async {
    final sw = Stopwatch()..start();
    try {
      final r = await (client ?? http.Client())
          .get(Uri.parse('$baseUrl/live').replace(queryParameters: {'league': league}))
          .timeout(const Duration(seconds: 12));
      sw.stop();
      if (r.statusCode != 200) return FeedCheck(status: r.statusCode, millis: sw.elapsedMilliseconds);
      final j = jsonDecode(r.body) as Map;
      final games = (j['games'] as List? ?? const []).whereType<Map>().map((g) => g.cast<String, dynamic>()).toList();
      return FeedCheck(status: 200, millis: sw.elapsedMilliseconds, games: games, stale: j['stale'] == true, fetchedAt: '${j['fetched_at'] ?? ''}');
    } catch (e) {
      return FeedCheck(millis: sw.elapsedMilliseconds, error: '$e');
    }
  }
}

class AdminError implements Exception {
  final String message;
  const AdminError(this.message);
  @override
  String toString() => message;
}

/// Firebase Auth for sign-in; Realtime Database REST with the user's ID token for data.
/// Database rules (database.rules.json in the repo) only let admins write.
class FirebaseBackend extends AdminBackend {
  FirebaseBackend({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  final _auth = FirebaseAuth.instance;

  @override
  String? get email => _auth.currentUser?.email;
  @override
  String? get uid => _auth.currentUser?.uid;
  @override
  Stream<String?> get userChanges => _auth.authStateChanges().map((u) => u?.uid);

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
    } on FirebaseAuthException catch (e) {
      throw AdminError(switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Wrong email or password.',
        'invalid-email' => 'That email address is not valid.',
        'too-many-requests' => 'Too many attempts. Wait a few minutes and try again.',
        'network-request-failed' => 'No internet connection.',
        'user-disabled' => 'This account is disabled.',
        _ => e.message ?? 'Sign-in failed (${e.code}).',
      });
    }
  }

  @override
  Future<void> sendPasswordReset(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  @override
  Future<void> signOut() => _auth.signOut();

  Future<Uri> _url(String path) async {
    final token = await _auth.currentUser?.getIdToken();
    if (token == null) throw const AdminError('Signed out. Please sign in again.');
    return Uri.parse('$databaseUrl/$path.json').replace(queryParameters: {'auth': token});
  }

  Future<Object?> _send(String method, String path, [Object? body]) async {
    final uri = await _url(path);
    final req = http.Request(method, uri);
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    http.Response r;
    try {
      r = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 15)));
    } catch (_) {
      throw const AdminError('No connection to Firebase. Check your internet and try again.');
    }
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw const AdminError('Permission denied. This account is not an admin, or the database rules are not set.');
    }
    if (r.statusCode == 404) {
      throw const AdminError('Realtime Database not found. Create it in the Firebase console.');
    }
    if (r.statusCode >= 400) throw AdminError('Firebase error ${r.statusCode}.');
    return r.body.isEmpty ? null : jsonDecode(r.body);
  }

  @override
  Future<bool> isAdmin() async {
    final id = uid;
    if (id == null) return false;
    try {
      return await _send('GET', 'admins/$id') == true;
    } on AdminError catch (e) {
      if (e.message.startsWith('Permission denied')) return false;
      rethrow;
    }
  }

  @override
  Future<SavedConfig> load() async {
    final j = await _send('GET', 'config');
    if (j is! Map) return const SavedConfig(RemoteSettings.defaults, exists: false);
    final at = j['updatedAt'];
    return SavedConfig(
      RemoteSettings.fromJson(j),
      updatedAt: at is num ? DateTime.fromMillisecondsSinceEpoch(at.toInt()) : null,
      updatedBy: '${j['updatedBy'] ?? ''}',
    );
  }

  @override
  Future<void> save(RemoteSettings settings) => _send('PUT', 'config', {
        ...settings.toJson(),
        'updatedAt': {'.sv': 'timestamp'},
        'updatedBy': email ?? '',
      });

  @override
  Future<List<String>> admins() async {
    final j = await _send('GET', 'admins');
    if (j is! Map) return [];
    return [for (final e in j.entries) if (e.value == true) '${e.key}'];
  }

  @override
  Future<void> setAdmin(String uid, bool admin) => admin ? _send('PUT', 'admins/$uid', true) : _send('DELETE', 'admins/$uid');
}
