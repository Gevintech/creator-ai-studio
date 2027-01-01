import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'remote_settings.dart';

const databaseUrl = 'https://creator-ai-76991-default-rtdb.firebaseio.com';

/// The Cloudflare Worker that sends pushes and alerts (workers/scoremate-notifier).
const notifierUrl = 'https://scoremate-notifier.gevintechsolutions.workers.dev';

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

/// A match from the main football API's /live list.
class LiveMatch {
  final String id, home, away, homeId, awayId, league, status;
  final int h, a;
  const LiveMatch({required this.id, required this.home, required this.away, this.homeId = '', this.awayId = '', this.league = '', this.status = '', this.h = 0, this.a = 0});
  String get label => RegExp(r'^\d').hasMatch(status) ? "$status'" : status;
}

List<LiveMatch> parseLive(Object? body) {
  final out = <LiveMatch>[];
  if (body is! List) return out;
  for (final c in body.whereType<Map>()) {
    for (final l in (c['leagues'] as List? ?? const []).whereType<Map>()) {
      for (final m in (l['matches'] as List? ?? const []).whereType<Map>()) {
        final score = RegExp(r'(\d+)\s*-\s*(\d+)').firstMatch('${m['scoretime'] ?? ''}');
        out.add(LiveMatch(
          id: '${m['id'] ?? ''}',
          home: '${m['localteam'] ?? ''}',
          away: '${m['visitorteam'] ?? ''}',
          homeId: '${m['gs_localteamid'] ?? ''}',
          awayId: '${m['gs_visitorteamid'] ?? ''}',
          league: [c['country'] ?? m['filegroup'], l['league'] ?? m['leaguename']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
          status: '${m['status'] ?? ''}',
          h: score == null ? 0 : int.parse(score[1]!),
          a: score == null ? 0 : int.parse(score[2]!),
        ));
      }
    }
  }
  return out.where((m) => m.id.isNotEmpty).toList();
}

class PrimaryCheck {
  final int status;
  final int millis;
  final List<LiveMatch> matches;
  final String? error;
  const PrimaryCheck({this.status = 0, this.millis = 0, this.matches = const [], this.error});
  bool get ok => status == 200 && error == null;
}

/// A push queued from the admin app (/push/outbox).
class PushItem {
  final String id, title, body, target, targetId, link, status, error, createdBy;
  final DateTime? createdAt, sendAt, sentAt;
  const PushItem({required this.id, required this.title, this.body = '', this.target = 'all', this.targetId = '', this.link = '', this.status = 'pending', this.error = '', this.createdBy = '', this.createdAt, this.sendAt, this.sentAt});
  static DateTime? _t(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;
  factory PushItem.fromJson(String id, Map j) => PushItem(
        id: id,
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        target: '${j['target'] ?? 'all'}',
        targetId: '${j['targetId'] ?? ''}',
        link: '${j['link'] ?? ''}',
        status: '${j['status'] ?? ''}',
        error: '${j['error'] ?? ''}',
        createdBy: '${j['createdBy'] ?? ''}',
        createdAt: _t(j['createdAt']),
        sendAt: _t(j['sendAt']),
        sentAt: _t(j['sentAt']),
      );
}

/// Health of the Cloudflare notifier (/notifier/status).
class NotifierStatus {
  final DateTime? lastRun;
  final bool ok;
  final bool? apiOk;
  final int liveMatches, alerts, sent, failed, queued;
  final String error;
  const NotifierStatus({this.lastRun, this.ok = false, this.apiOk, this.liveMatches = 0, this.alerts = 0, this.sent = 0, this.failed = 0, this.queued = 0, this.error = ''});
  /// Runs every minute; older than 5 minutes means it is not running.
  bool get running => lastRun != null && DateTime.now().difference(lastRun!) < const Duration(minutes: 5);
  static int _n(Object? v) => v is num ? v.toInt() : 0;
  factory NotifierStatus.fromJson(Map j) => NotifierStatus(
        lastRun: j['lastRun'] is num ? DateTime.fromMillisecondsSinceEpoch((j['lastRun'] as num).toInt()) : null,
        ok: j['ok'] == true,
        apiOk: j['apiOk'] is bool ? j['apiOk'] as bool : null,
        liveMatches: _n(j['liveMatches']),
        alerts: _n(j['alerts']),
        sent: _n(j['sent']),
        failed: _n(j['failed']),
        queued: _n(j['queued']),
        error: '${j['error'] ?? ''}',
      );
}

class LogEntry {
  final DateTime at;
  final String kind, title, body, matchId, topic, error;
  final bool ok;
  const LogEntry({required this.at, this.kind = '', this.title = '', this.body = '', this.matchId = '', this.topic = '', this.error = '', this.ok = true});
  factory LogEntry.fromJson(Map j) => LogEntry(
        at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
        kind: '${j['kind'] ?? ''}',
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        matchId: '${j['matchId'] ?? ''}',
        topic: '${j['topic'] ?? ''}',
        error: '${j['error'] ?? ''}',
        ok: j['ok'] != false,
      );
}

String dayKey(DateTime t) {
  final u = t.toUtc();
  return '${u.year}${'${u.month}'.padLeft(2, '0')}${'${u.day}'.padLeft(2, '0')}';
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

  // Push notifications (sent by the notifier worker within a minute).
  Future<void> queuePush(Map<String, dynamic> push);
  Future<List<PushItem>> pushHistory();
  Future<void> cancelPush(String id);
  Future<NotifierStatus?> notifierStatus();
  Future<List<LogEntry>> alertLog(DateTime day);

  Future<PrimaryCheck> checkPrimary(String apiUrl, {http.Client? client}) async {
    final sw = Stopwatch()..start();
    try {
      final r = await (client ?? http.Client()).get(Uri.parse('$apiUrl/live')).timeout(const Duration(seconds: 12));
      sw.stop();
      if (r.statusCode != 200) return PrimaryCheck(status: r.statusCode, millis: sw.elapsedMilliseconds);
      return PrimaryCheck(status: 200, millis: sw.elapsedMilliseconds, matches: parseLive(jsonDecode(utf8.decode(r.bodyBytes))));
    } catch (e) {
      return PrimaryCheck(millis: sw.elapsedMilliseconds, error: '$e');
    }
  }

  /// Number of teams in a competition's table (0 = no table for that key).
  Future<int> checkTable(String apiUrl, String key, {http.Client? client}) async {
    try {
      final r = await (client ?? http.Client()).get(Uri.parse('$apiUrl/table/${Uri.encodeComponent(key)}')).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return 0;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      var n = 0;
      for (final g in (j is Map ? j['groups'] as List? ?? const [] : const []).whereType<Map>()) {
        n += (g['teams'] as List? ?? const []).length;
      }
      return n;
    } catch (_) {
      return 0;
    }
  }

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

  Future<Uri> _url(String path, [Map<String, String> query = const {}]) async {
    final token = await _auth.currentUser?.getIdToken();
    if (token == null) throw const AdminError('Signed out. Please sign in again.');
    return Uri.parse('$databaseUrl/$path.json').replace(queryParameters: {...query, 'auth': token});
  }

  Future<Object?> _send(String method, String path, [Object? body, Map<String, String> query = const {}]) async {
    final uri = await _url(path, query);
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

  @override
  Future<void> queuePush(Map<String, dynamic> push) async {
    await _send('POST', 'push/outbox', {
      ...push,
      'status': 'pending',
      'createdAt': {'.sv': 'timestamp'},
      'createdBy': email ?? '',
    });
    // Ask the notifier to send it now instead of at its next once-a-minute run.
    // Best effort: if this fails, the minute run still sends it.
    final sendAt = push['sendAt'];
    if (sendAt is int && sendAt > DateTime.now().millisecondsSinceEpoch) return;
    try {
      final token = await _auth.currentUser?.getIdToken();
      if (token == null) return;
      await _client
          .post(Uri.parse('$notifierUrl/send-now'), headers: {'authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 20));
    } catch (_) {}
  }

  @override
  Future<List<PushItem>> pushHistory() async {
    final j = await _send('GET', 'push/outbox', null, {'orderBy': '"createdAt"', 'limitToLast': '40'});
    if (j is! Map) return [];
    return [for (final e in j.entries) if (e.value is Map) PushItem.fromJson('${e.key}', e.value as Map)]
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  }

  @override
  Future<void> cancelPush(String id) => _send('DELETE', 'push/outbox/$id');

  @override
  Future<NotifierStatus?> notifierStatus() async {
    final j = await _send('GET', 'notifier/status');
    return j is Map ? NotifierStatus.fromJson(j) : null;
  }

  @override
  Future<List<LogEntry>> alertLog(DateTime day) async {
    final j = await _send('GET', 'notifier/log/${dayKey(day)}', null, {'orderBy': r'"$key"', 'limitToLast': '150'});
    if (j is! Map) return [];
    return [for (final v in j.values) if (v is Map) LogEntry.fromJson(v)]..sort((a, b) => b.at.compareTo(a.at));
  }
}
