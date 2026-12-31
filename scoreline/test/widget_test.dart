import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/screens/league_screen.dart';
import 'package:scoreline/screens/match_screen.dart';
import 'package:scoreline/screens/more_screen.dart';
import 'package:scoreline/screens/shell.dart';
import 'package:scoreline/services/ads.dart';
import 'package:scoreline/services/api.dart';
import 'package:scoreline/state.dart';
import 'package:scoreline/theme.dart';
import 'package:scoreline/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_data.dart';

Future<AppState> pump(WidgetTester t, Widget home, {bool small = true, FakeApi? api}) async {
  Ads.enabled = false;
  FootballApi.instance = api ?? FakeApi();
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = small ? 3 : 2.6; // small: 360 dp wide, to catch overflow
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final s = AppState();
  await t.runAsync(() => s.load());
  await t.pumpWidget(AppScope(notifier: s, child: MaterialApp(theme: buildTheme(), home: home)));
  await t.pump(const Duration(milliseconds: 300));
  return s;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
}

// Filter chips scroll sideways; call them directly instead of scrolling in the test.
void chip(WidgetTester t, String label) => t.widget<PillButton>(find.widgetWithText(PillButton, label)).onTap();

void main() {
  testWidgets('matches list, filters and search', (t) async {
    await pump(t, const Shell());
    await settle(t);
    expect(find.text('Northbridge'), findsOneWidget);
    expect(find.text('Lagos Falcons'), findsOneWidget);
    expect(find.text("67'"), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    await t.tap(find.text('Live 1'));
    await settle(t);
    expect(find.text('Lagos Falcons'), findsNothing);
    expect(find.text('Northbridge'), findsOneWidget);

    chip(t, 'Finished');
    await settle(t);
    expect(find.text('Porto Azul'), findsOneWidget);
    expect(find.text('Northbridge'), findsNothing);

    chip(t, 'All');
    await t.tap(find.byTooltip('Search'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'accra');
    await settle(t);
    expect(find.text('Lagos Falcons'), findsOneWidget);
    expect(find.text('Northbridge'), findsNothing);
  });

  testWidgets('every tab opens', (t) async {
    final s = await pump(t, const Shell());
    for (final name in ['Leagues', 'Following', 'More', 'Matches']) {
      await t.tap(find.text(name).last);
      await settle(t);
    }
    expect(s.tab, 0);
    s.setTab(1);
    await settle(t);
    expect(find.text('Premier League'), findsOneWidget);
    s.setTab(2);
    await settle(t);
    expect(find.text('Follow your teams'), findsOneWidget);
  });

  testWidgets('server not set up shows a friendly message', (t) async {
    await pump(t, const Shell(), api: FakeApi(fail: const ApiException('not_configured', '')));
    await settle(t);
    expect(find.textContaining('being set up'), findsOneWidget);
  });

  testWidgets('match screen: every tab renders', (t) async {
    await pump(t, MatchScreen(match: liveMatch));
    await settle(t);
    expect(find.text('2 – 1'), findsOneWidget);
    expect(find.text("LIVE 67'"), findsOneWidget);
    expect(find.text('Chidi Okafor'), findsOneWidget); // timeline
    expect(find.textContaining('Okafor 12'), findsOneWidget); // scorers line
    for (final tab in ['Stats', 'Lineups', 'Table', 'H2H', 'Timeline']) {
      await t.tap(find.text(tab));
      await settle(t);
    }
    await t.tap(find.text('Stats'));
    await settle(t);
    expect(find.text('58%'), findsOneWidget);
    await t.tap(find.text('Lineups'));
    await settle(t);
    expect(find.text('4-2-3-1'), findsOneWidget);
    expect(find.text('Player11'), findsNWidgets(2));
    await t.tap(find.text('Table'));
    await settle(t);
    expect(find.text('41'), findsOneWidget);
  });

  testWidgets('follow a team and set a kick-off reminder', (t) async {
    final s = await pump(t, MatchScreen(match: upcomingMatch));
    await settle(t);
    await t.tap(find.byTooltip('Follow'));
    await settle(t);
    await t.tap(find.text('Kick-off reminder'));
    await settle(t);
    expect(s.hasReminder(upcomingMatch.id), isTrue);
    await t.tap(find.text('Lagos Falcons').last);
    await settle(t);
    expect(s.follows(upcomingMatch.home.id), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('teams'), contains('Lagos Falcons'));
  });

  testWidgets('following tab shows followed team games', (t) async {
    final s = await pump(t, const Shell());
    s.toggleTeam(liveMatch.home);
    s.setTab(2);
    await settle(t);
    expect(find.text('Teams'), findsOneWidget);
    expect(find.text('Kingsport'), findsOneWidget);
  });

  testWidgets('league screen tabs', (t) async {
    await pump(t, LeagueScreen(league: liveMatch.league));
    await settle(t);
    expect(find.text('Kingsport'), findsOneWidget);
    await t.tap(find.text('Fixtures'));
    await settle(t);
    expect(find.text('Lagos Falcons'), findsOneWidget);
    await t.tap(find.text('Results'));
    await settle(t);
    expect(find.text('Porto Azul'), findsOneWidget);
  });

  testWidgets('more and privacy policy', (t) async {
    await pump(t, const MoreScreen());
    expect(find.text('Kick-off reminders'), findsOneWidget);
    await t.tap(find.text('Privacy policy'));
    await settle(t);
    expect(find.text('Ads'), findsOneWidget);
  });
}
