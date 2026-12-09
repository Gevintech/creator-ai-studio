import 'package:creator_ai/data/models.dart';
import 'package:creator_ai/data/sample_data.dart';
import 'package:creator_ai/screens/detail_screen.dart';
import 'package:creator_ai/screens/music_screen.dart';
import 'package:creator_ai/screens/notifications_screen.dart';
import 'package:creator_ai/screens/onboarding_screen.dart';
import 'package:creator_ai/screens/paywall_screen.dart';
import 'package:creator_ai/screens/profile_screen.dart';
import 'package:creator_ai/screens/search_screen.dart';
import 'package:creator_ai/screens/shell_screen.dart';
import 'package:creator_ai/screens/templates_screen.dart';
import 'package:creator_ai/screens/voice_screen.dart';
import 'package:creator_ai/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> pump(WidgetTester t, Widget home, {bool small = false}) async {
  t.view.physicalSize = const Size(1080, 2340);
  // small: a 360 dp wide phone, to catch overflowing rows.
  t.view.devicePixelRatio = small ? 3 : 2.75;
  SharedPreferences.setMockInitialValues({});
  final s = AppState();
  await t.runAsync(() => s.load());
  await t.pumpWidget(AppScope(notifier: s, child: MaterialApp(theme: ThemeData.dark(), home: home)));
  await t.pump(const Duration(milliseconds: 300));
  return s;
}

void main() {
  testWidgets('onboarding', (t) async { await pump(t, const OnboardingScreen()); expect(find.text('Next'), findsOneWidget); });
  testWidgets('shell tabs + generate', (t) async {
    final s = await pump(t, const ShellScreen());
    for (var i = 0; i < 5; i++) { s.setTab(i); await t.pump(const Duration(milliseconds: 400)); }
    // Real generation needs the server; just open both studios here.
    s.setTab(1); await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Create image'), findsWidgets);
    s.setTab(4); await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(seconds: 3));
  });
  testWidgets('profile', (t) async { await pump(t, const ProfileScreen()); });
  testWidgets('detail', (t) async { await pump(t, DetailScreen(media: feedItems.first.toRef())); });
  testWidgets('search', (t) async { await pump(t, const SearchScreen()); });
  testWidgets('notifications', (t) async { await pump(t, const NotificationsScreen()); });
  testWidgets('music studio', (t) async {
    await pump(t, const MusicScreen(), small: true);
    expect(find.textContaining('Create song'), findsOneWidget);
    await t.tap(find.text('🎹 Instrumental'));
    await t.pump();
    expect(find.textContaining('Create track'), findsOneWidget);
  });
  testWidgets('voice studio', (t) async {
    await pump(t, const VoiceScreen(), small: true);
    expect(find.textContaining('Create voice-over'), findsOneWidget);
  });
  testWidgets('templates', (t) async { await pump(t, const TemplatesScreen(), small: true); expect(find.text('Social posts'), findsOneWidget); });
  testWidgets('paywall', (t) async {
    await pump(t, const PaywallScreen(), small: true);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Creator Pro'), findsOneWidget);
  });
  testWidgets('home and studios on a small phone', (t) async {
    final s = await pump(t, const ShellScreen(), small: true);
    for (final i in [0, 1, 2]) { s.setTab(i); await t.pump(const Duration(milliseconds: 400)); }
    await t.pump(const Duration(seconds: 3));
  });
  testWidgets('audio detail', (t) async {
    final c = Creation(id: 'a', type: MediaType.audio, prompt: 'Pop song', style: 'Song · Pop', asset: Assets.fireFlower, aspect: 'Happy', createdAt: DateTime(2026));
    await pump(t, DetailScreen(media: c.toRef()), small: true);
    expect(find.text('Audio'), findsOneWidget);
  });
}
