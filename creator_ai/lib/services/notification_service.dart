import 'dart:math';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Phone notifications: "creation ready" alerts and a daily inspiration reminder.
/// Every call is safe to make even when the plugin is unavailable (e.g. tests).
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _nextId = 100;
  static const _dailyId = 1;

  static const _channel = AndroidNotificationDetails(
    'creator_ai_main',
    'Creator Ai',
    channelDescription: 'Creation updates and daily inspiration',
    importance: Importance.high,
    priority: Priority.high,
    color: _amber,
  );
  static const _amber = Color(0xFFE08A2E);

  static const _dailyIdeas = [
    ('Your daily spark', 'Try a golden-hour portrait in the Image studio today.'),
    ('Ready to create?', 'Turn one sentence into a cinematic video in seconds.'),
    ('New idea for you', 'Ask Chat for a moody sci-fi scene and send it to Videos.'),
    ('Keep your streak going', 'Make one creation today. Your studio is waiting.'),
    ('Creator tip', 'Add lighting words like "amber rim light" for richer results.'),
  ];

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

  static Future<void> show(String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(_nextId++, title, body, const NotificationDetails(android: _channel));
    } catch (_) {}
  }

  /// Repeats once a day. Re-scheduled on each launch with a fresh idea.
  static Future<void> scheduleDaily() async {
    if (!_ready) return;
    try {
      final idea = _dailyIdeas[Random().nextInt(_dailyIdeas.length)];
      await _plugin.cancel(_dailyId);
      await _plugin.periodicallyShow(
        _dailyId,
        idea.$1,
        idea.$2,
        RepeatInterval.daily,
        const NotificationDetails(android: _channel),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {}
  }

  static Future<void> cancelDaily() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(_dailyId);
    } catch (_) {}
  }
}
