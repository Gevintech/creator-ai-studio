import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scoreline/main.dart';
import 'package:scoreline/screens/more_screen.dart';
import 'package:scoreline/screens/shell.dart';
import 'package:scoreline/services/ads.dart';
import 'package:scoreline/services/remote.dart';
import 'package:scoreline/services/scores.dart';
import 'package:scoreline/state.dart';
import 'package:scoreline/theme.dart';
import 'package:scoreline/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

/// Firebase settings stub: [config] is what the admin saved (null = nothing yet).
http.Client remoteClient(Map<String, dynamic>? config) =>
    MockClient((_) async => http.Response(jsonEncode(config), 200));

Future<AppState> pump(WidgetTester t, FakeFeed feed, {Map<String, dynamic>? config, Widget home = const Shell()}) async {
  Ads.enabled = false;
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3; // a 360 dp wide phone, to catch overflow
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final s = AppState(scores: ScoresController(client: feed.client), remote: Remote(client: remoteClient(config)));
  await t.runAsync(() => s.load());
  if (config != null) await t.runAsync(() => s.remote.refresh(force: true));
  await t.pumpWidget(AppScope(notifier: s, child: MaterialApp(theme: buildTheme(), home: home)));
  await settle(t);
  addTearDown(s.pause);
  return s;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
}

void chip(WidgetTester t, String label) => t.widget<PillButton>(find.widgetWithText(PillButton, label)).onTap();

final sample = [
  game('1', 'in', h: 2, a: 1, clock: "67'", league: 'English Premier League'),
  game('2', 'pre', status: 'Sat, January 3rd at 3:00 PM', home: 'Lagos Falcons', away: 'Accra Royals', league: 'Friendly'),
  game('3', 'post', h: 2, a: 2, status: 'FT', home: 'Porto Azul', away: 'Lisboa Verde', league: 'Taca de Portugal'),
];

void main() {
  testWidgets('list shows live, kick-off and full-time states', (t) async {
    final feed = FakeFeed()..games = sample;
    await pump(t, feed);
    expect(find.text('Northbridge'), findsOneWidget);
    expect(find.text("67'"), findsOneWidget);
    expect(find.text('Sat, January 3rd at 3:00 PM'), findsOneWidget);
    expect(find.text('FT'), findsOneWidget);
    expect(find.text('English Premier League'), findsOneWidget);
    expect(find.textContaining('delayed'), findsNothing);

    chip(t, 'Live 1');
    await settle(t);
    expect(find.text('Lagos Falcons'), findsNothing);
    chip(t, 'Finished');
    await settle(t);
    expect(find.text('Porto Azul'), findsOneWidget);
    expect(find.text('Northbridge'), findsNothing);
  });

  testWidgets('stale feed shows delayed marker but keeps scores', (t) async {
    final feed = FakeFeed()
      ..games = sample
      ..stale = true;
    await pump(t, feed);
    expect(find.textContaining('Scores may be delayed'), findsOneWidget);
    expect(find.text('DELAYED'), findsOneWidget);
    expect(find.text('Northbridge'), findsOneWidget);
  });

  testWidgets('a failed fetch keeps scores on screen', (t) async {
    final feed = FakeFeed()..games = sample;
    final s = await pump(t, feed);
    feed.status = 503;
    await t.pump(const Duration(seconds: 21));
    await settle(t);
    expect(s.scores.requestCount, 2);
    expect(find.text('Northbridge'), findsOneWidget);
    expect(find.textContaining('Connection lost'), findsOneWidget);
  });

  testWidgets('first load failing shows a retry message', (t) async {
    final feed = FakeFeed()..throwError = true;
    await pump(t, feed);
    expect(find.text("Couldn't load scores"), findsOneWidget);
  });

  testWidgets('empty feed is shown as no matches, not an error', (t) async {
    await pump(t, FakeFeed());
    expect(find.text('No matches right now'), findsOneWidget);
  });

  testWidgets('match page and following a team', (t) async {
    final feed = FakeFeed()..games = sample;
    final s = await pump(t, feed);
    await t.tap(find.text('Northbridge'));
    await settle(t);
    expect(find.text('2 – 1'), findsOneWidget);
    expect(find.text("LIVE 67'"), findsOneWidget);
    await t.tap(find.text('Follow').first);
    await settle(t);
    expect(s.follows('Northbridge'), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('teams'), ['Northbridge']);
  });

  testWidgets('leagues tab switches the feed league', (t) async {
    final feed = FakeFeed()..games = sample;
    final s = await pump(t, feed);
    await t.tap(find.text('Leagues').last);
    await settle(t);
    await t.tap(find.text('La Liga'));
    await settle(t);
    expect(s.tab, 0);
    expect(s.scores.league, 'esp.1');
    await t.pump(const Duration(seconds: 16));
    await settle(t);
    expect(feed.uris.last.queryParameters['league'], 'esp.1');
  });

  testWidgets('admin settings: maintenance screen', (t) async {
    final feed = FakeFeed()..games = sample;
    await pump(t, feed, config: {'maintenance': true, 'maintenanceMessage': 'Upgrading servers'});
    expect(find.text('Back soon'), findsOneWidget);
    expect(find.text('Upgrading servers'), findsOneWidget);
  });

  testWidgets('admin settings: announcement, featured and hidden games', (t) async {
    final feed = FakeFeed()..games = sample;
    await pump(t, feed, config: {
      'announcement': {'active': true, 'id': 'n1', 'title': 'Derby day', 'body': 'Big games tonight'},
      'featured': ['3'],
      'hidden': ['2'],
    });
    expect(find.text('Derby day'), findsOneWidget);
    expect(find.text('Featured'), findsOneWidget);
    expect(find.text('Lagos Falcons'), findsNothing);
    await t.tap(find.byTooltip('Dismiss'));
    await settle(t);
    expect(find.text('Derby day'), findsNothing);
  });

  testWidgets('every tab and the privacy policy open', (t) async {
    final feed = FakeFeed()..games = sample;
    await pump(t, feed);
    for (final name in ['Leagues', 'Following', 'More', 'Matches']) {
      await t.tap(find.text(name).last);
      await settle(t);
    }
  });

  testWidgets('privacy policy', (t) async {
    await pump(t, FakeFeed(), home: const MoreScreen());
    await t.tap(find.text('Privacy policy'));
    await settle(t);
    expect(find.text('Ads'), findsOneWidget);
  });

  testWidgets('white theme: chosen in More, saved, and every tab renders', (t) async {
    addTearDown(() => C.light = false);
    final feed = FakeFeed()..games = sample;
    Ads.enabled = false;
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'theme': 'dark'});
    final s = AppState(scores: ScoresController(client: feed.client), remote: Remote(client: remoteClient(null)));
    await t.runAsync(() => s.load());
    addTearDown(s.pause);
    await t.pumpWidget(ScoreLineApp(state: s));
    await settle(t);
    expect(C.light, isFalse);
    await t.tap(find.text('More').last);
    await settle(t);
    await t.tap(find.text('White'));
    await settle(t);
    expect(s.isLight, isTrue);
    expect(C.light, isTrue);
    expect(Theme.of(t.element(find.text('Appearance'))).brightness, Brightness.light);
    expect((await SharedPreferences.getInstance()).getString('theme'), 'light');
    for (final name in ['Matches', 'Leagues', 'Following']) {
      await t.tap(find.text(name).last);
      await settle(t);
    }
    await t.tap(find.text('Matches').last);
    await settle(t);
    await t.tap(find.text('Northbridge'));
    await settle(t);
    expect(find.text('2 – 1'), findsOneWidget);
  });

  testWidgets('Auto follows the phone setting', (t) async {
    addTearDown(() => C.light = false);
    SharedPreferences.setMockInitialValues({});
    final s = AppState(scores: ScoresController(client: FakeFeed().client), remote: Remote(client: remoteClient(null)));
    await t.runAsync(() => s.load());
    expect(s.themeChoice, ThemeChoice.system);
    s.setPlatformBrightness(Brightness.light);
    expect(C.light, isTrue);
    s.setPlatformBrightness(Brightness.dark);
    expect(C.light, isFalse);
  });
}
