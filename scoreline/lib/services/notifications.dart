import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';

/// Kick-off reminders for followed matches. Safe to call when the plugin is missing (tests).
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const lead = Duration(minutes: 10);

  static const _channel = AndroidNotificationDetails(
    'scoreline_kickoff',
    'Kick-off reminders',
    channelDescription: 'A reminder shortly before matches you follow start',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFFC6FF3D),
  );

  static Future<void> init() async {
    try {
      await _plugin.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  static Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  static int idFor(int matchId) => matchId & 0x7fffffff;

  /// Schedules "kick-off soon" [lead] before the match. Returns false if it already started.
  static Future<bool> schedule({
    required int matchId,
    required DateTime kickoff,
    required String home,
    required String away,
  }) async {
    final at = kickoff.subtract(lead);
    if (!at.isAfter(DateTime.now())) return false;
    if (!_ready) return true;
    try {
      await _plugin.zonedSchedule(
        idFor(matchId),
        'Kick-off in ${lead.inMinutes} minutes',
        '$home vs $away starts at ${hhmm(kickoff)}',
        tz.TZDateTime.from(at.toUtc(), tz.UTC),
        const NotificationDetails(android: _channel),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {}
    return true;
  }

  static Future<void> cancel(int matchId) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(idFor(matchId));
    } catch (_) {}
  }
}
