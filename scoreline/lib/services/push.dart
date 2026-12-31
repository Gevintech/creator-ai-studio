import 'dart:async';

import 'package:flutter/foundation.dart';

/// Kinds of match alerts. Each is its own FCM topic, so a phone only receives the
/// kinds the user switched on, even while the app is closed.
enum AlertKind {
  goal('Goals', 'Goals and disallowed goals'),
  red('Red cards', 'Sending-offs'),
  start('Kick-off', 'When the match starts'),
  ht('Half-time', 'Half-time score'),
  ft('Full-time', 'Final score');

  const AlertKind(this.title, this.subtitle);
  final String title;
  final String subtitle;
}

/// Topic names shared with the notifier worker (workers/scoremate-notifier) and the
/// admin app. Keep them in sync.
class Topics {
  static const all = 'all'; // every install: important announcements
  static const news = 'news'; // news and announcements (optional)
  static String team(String id) => 'team_$id';
  static String teamKind(String id, AlertKind k) => 'team_${id}_${k.name}';
  static String match(String id) => 'match_$id';
  static String matchKind(String id, AlertKind k) => 'match_${id}_${k.name}';
  static String featured(AlertKind k) => 'featured_${k.name}';
  static bool valid(String t) => RegExp(r'^[a-zA-Z0-9\-_.~%]{1,900}$').hasMatch(t);
}

/// A tapped notification: which match or link to open.
class PushTap {
  final String matchId;
  final String link;
  const PushTap({this.matchId = '', this.link = ''});
}

/// What the app needs from a push service. Firebase Cloud Messaging in the app
/// (services/push_firebase.dart), a fake in tests.
abstract class PushService {
  /// Starts the service. Returns false when push is unavailable on this device.
  Future<bool> init();

  /// Asks for permission to show notifications (Android 13+). True if allowed.
  Future<bool> requestPermission();
  Future<bool> get permitted;
  Future<void> subscribe(String topic);
  Future<void> unsubscribe(String topic);

  /// Notification taps (also the one that launched the app).
  Stream<PushTap> get taps;
}

/// Used when Firebase is not available (tests, unsupported devices).
class NoPush implements PushService {
  final subscribed = <String>{};
  bool allowed = true;
  final _taps = StreamController<PushTap>.broadcast();
  @override
  Future<bool> init() async => true;
  @override
  Future<bool> requestPermission() async => allowed;
  @override
  Future<bool> get permitted async => allowed;
  @override
  Future<void> subscribe(String topic) async => subscribed.add(topic);
  @override
  Future<void> unsubscribe(String topic) async => subscribed.remove(topic);
  @override
  Stream<PushTap> get taps => _taps.stream;
  @visibleForTesting
  void tap(PushTap t) => _taps.add(t);
}
