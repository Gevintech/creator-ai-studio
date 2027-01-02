import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../firebase_options.dart';
import 'push.dart';

/// Notification channel used by every match alert (the notifier worker sends
/// `channel_id: live_scores`).
const _channel = AndroidNotificationChannel(
  'live_scores',
  'Live match alerts',
  description: 'Goals, red cards, kick-off, half-time and full-time for teams and matches you follow',
  importance: Importance.high,
);

/// Firebase Cloud Messaging. Alerts are "notification" messages sent to topics, so
/// Android shows them even when the app is closed; while the app is open they are
/// shown with a local notification.
class FirebasePush implements PushService {
  final _taps = StreamController<PushTap>.broadcast();
  final _local = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;

  PushTap _tapFrom(Map<String, dynamic> data) =>
      PushTap(matchId: '${data['matchId'] ?? ''}', link: '${data['link'] ?? ''}');

  @override
  Future<bool> init() async {
    if (_ready) return true;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
      await _local.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_scoremate')),
        onDidReceiveNotificationResponse: (r) {
          try {
            final data = jsonDecode(r.payload ?? '{}');
            if (data is Map) _taps.add(_tapFrom(data.cast<String, dynamic>()));
          } catch (_) {}
        },
      );
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);
      FirebaseMessaging.onMessage.listen(_showForeground);
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _taps.add(_tapFrom(m.data)));
      final first = await _fcm.getInitialMessage();
      if (first != null) {
        // Deliver after listeners attach.
        Future<void>.delayed(const Duration(milliseconds: 600), () => _taps.add(_tapFrom(first.data)));
      }
      final launch = await _local.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) {
        final data = jsonDecode(payload);
        if (data is Map) Future<void>.delayed(const Duration(milliseconds: 600), () => _taps.add(_tapFrom(data.cast<String, dynamic>())));
      }
      _ready = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _showForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    final body = n.body ?? '';
    // The scoreboard picture (crests and score) the notifier attaches, as Android shows it when the app is closed.
    StyleInformation style = BigTextStyleInformation(body);
    final image = n.android?.imageUrl ?? '';
    if (image.startsWith('https://')) {
      try {
        final r = await http.get(Uri.parse(image)).timeout(const Duration(seconds: 6));
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          final pic = ByteArrayAndroidBitmap(r.bodyBytes);
          style = BigPictureStyleInformation(pic, largeIcon: pic, contentTitle: n.title, summaryText: body, hideExpandedLargeIcon: true);
        }
      } catch (_) {}
    }
    await _local.show(
      m.messageId.hashCode,
      n.title,
      n.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          icon: '@drawable/ic_stat_scoremate',
          importance: Importance.high,
          priority: Priority.high,
          color: const Color(0xFFC6FF3D),
          styleInformation: style,
        ),
      ),
      payload: jsonEncode(m.data),
    );
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final s = await _fcm.requestPermission();
      return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> get permitted async {
    try {
      final s = await _fcm.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> subscribe(String topic) => _fcm.subscribeToTopic(topic);

  @override
  Future<void> unsubscribe(String topic) => _fcm.unsubscribeFromTopic(topic);

  @override
  Stream<PushTap> get taps => _taps.stream;
}
