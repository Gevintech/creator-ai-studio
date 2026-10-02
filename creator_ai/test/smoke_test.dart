import 'package:creator_ai/data/sample_data.dart';
import 'package:creator_ai/screens/detail_screen.dart';
import 'package:creator_ai/screens/notifications_screen.dart';
import 'package:creator_ai/screens/onboarding_screen.dart';
import 'package:creator_ai/screens/profile_screen.dart';
import 'package:creator_ai/screens/search_screen.dart';
import 'package:creator_ai/screens/shell_screen.dart';
import 'package:creator_ai/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.75;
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
    s.setTab(2); await t.pump();
    await t.enterText(find.byType(TextField).last, 'make a video of a fire flower');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Make video'), findsOneWidget);
    await t.tap(find.text('Make video')); await t.pump(const Duration(milliseconds: 400));
    expect(s.tabIndex, 1);
    await t.dragFrom(const Offset(200, 500), const Offset(0, -2000)); await t.pump(const Duration(milliseconds: 500)); await t.tap(find.text('Generate AI Video')); await t.pump(const Duration(seconds: 6)); await t.pump(const Duration(seconds: 1));
    expect(s.creations.length, 1);
    s.setTab(3); await t.pump();
    s.openImageStudio(prompt: 'test'); await t.pump();
    await t.dragFrom(const Offset(200, 500), const Offset(0, -2000)); await t.pump(const Duration(milliseconds: 500)); await t.tap(find.text('Generate AI Image')); await t.pump(const Duration(seconds: 3)); await t.pump(const Duration(seconds: 1));
    expect(s.creations.length, 3);
    s.setTab(4); await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(seconds: 3));
  });
  testWidgets('profile', (t) async { await pump(t, const ProfileScreen()); });
  testWidgets('detail', (t) async { await pump(t, DetailScreen(media: feedItems.first.toRef())); });
  testWidgets('search', (t) async { await pump(t, const SearchScreen()); });
  testWidgets('notifications', (t) async { await pump(t, const NotificationsScreen()); });
}
