import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scoreline/main.dart';
import 'package:scoreline/screens/more_screen.dart';
import 'package:scoreline/screens/shell.dart';
import 'package:scoreline/services/ads.dart';
import 'package:scoreline/services/billing.dart';
import 'package:scoreline/screens/premium_screen.dart';
import 'package:scoreline/services/football_api.dart';
import 'package:scoreline/services/push.dart';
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

AppState makeState(FakeFeed feed, {Map<String, dynamic>? config, NoPush? push, Billing? billing}) => AppState(
      scores: ScoresController(client: feed.client),
      remote: Remote(client: remoteClient(config)),
      push: push ?? NoPush(),
      api: FootballApi(client: feed.client),
      billing: billing,
    );

Future<AppState> pump(WidgetTester t, FakeFeed feed,
    {Map<String, dynamic>? config, Widget home = const Shell(), Map<String, Object> prefs = const {}, NoPush? push, Billing? billing}) async {
  Ads.enabled = false;
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3; // a 360 dp wide phone, to catch overflow
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final s = makeState(feed, config: config, push: push, billing: billing);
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

FakeFeed sampleFeed() => FakeFeed()
  ..primary = [
    pm('3962241', '67', h: 2, a: 1, home: 'Felgueiras', away: 'Estrela', homeId: '22382', awayId: '9922',
        leagueKey: 'PortugalTacadePortugal', league: 'Taca de Portugal', country: 'Portugal'),
  ]
  ..games = [
    game('2', 'pre', status: 'Sat, January 3rd at 3:00 PM', home: 'Lagos Falcons', away: 'Accra Royals', league: 'Friendly'),
    game('3', 'post', h: 2, a: 2, status: 'FT', home: 'Porto Azul', away: 'Lisboa Verde', league: 'Taca da Liga'),
  ]
  ..pages = {
    '/match/3962241': fixture('match.json'),
    '/commentary/3962241': fixture('commentary.json'),
    '/table/PortugalTacadePortugal': fixture('table.json'),
    '/table/EnglandPremierLeague': fixture('table.json'),
    '/team/22382': fixture('team.json'),
    '/players': fixture('players.json'),
    // No images: the image cache needs plugins tests don't have.
    '/news': jsonEncode({
      'source': 'BBC Sport',
      'items': [
        for (var i = 0; i < 6; i++)
          {'title': 'Headline number $i', 'description': 'Story $i', 'link': 'https://example.com/$i', 'ts': 1798700000 + i},
      ],
    }),
  };

Future<void> openTab(WidgetTester t, String name) async {
  await t.tap(find.text(name).last);
  await settle(t);
}

void main() {
  testWidgets('list shows live, kick-off and full-time states from both sources', (t) async {
    await pump(t, sampleFeed());
    expect(find.byType(AppTitle), findsOneWidget);
    expect(find.text('Felgueiras'), findsOneWidget);
    expect(find.text("67'"), findsOneWidget);
    expect(find.text('Portugal · Taca de Portugal'), findsOneWidget);
    expect(find.text('Sat, January 3rd at 3:00 PM'), findsOneWidget);
    expect(find.text('FT'), findsOneWidget);
    expect(find.textContaining('delayed'), findsNothing);

    chip(t, 'Live 1');
    await settle(t);
    expect(find.text('Lagos Falcons'), findsNothing);
    chip(t, 'Finished');
    await settle(t);
    expect(find.text('Porto Azul'), findsOneWidget);
    expect(find.text('Felgueiras'), findsNothing);
  });

  testWidgets('main API down: the backup feed takes over; stale copy is marked delayed', (t) async {
    final feed = sampleFeed()
      ..primaryDown = true
      ..stale = true
      ..games = [...sampleFeed().games, game('9', 'in', h: 1, clock: "12'")];
    await pump(t, feed);
    expect(find.text('Northbridge'), findsOneWidget);
    expect(find.textContaining('Scores may be delayed'), findsOneWidget);
    expect(find.text('DELAYED'), findsOneWidget);
  });

  testWidgets('a failed fetch keeps scores on screen', (t) async {
    final feed = sampleFeed();
    final s = await pump(t, feed);
    feed.down = true;
    await t.pump(const Duration(seconds: 21));
    await settle(t);
    expect(s.scores.requestCount, 2);
    expect(find.text('Felgueiras'), findsOneWidget);
    expect(find.textContaining('Connection lost'), findsOneWidget);
  });

  testWidgets('first load failing shows a retry message', (t) async {
    await pump(t, FakeFeed()..down = true);
    expect(find.text("Couldn't load scores"), findsOneWidget);
  });

  testWidgets('no games is shown as no matches, not an error', (t) async {
    await pump(t, FakeFeed());
    expect(find.text('No matches right now'), findsOneWidget);
  });

  testWidgets('match page: events, line-ups, head-to-head and table', (t) async {
    await pump(t, sampleFeed());
    await t.tap(find.text('Felgueiras'));
    await settle(t);
    expect(find.text('2 - 1'), findsOneWidget); // live score from the poller
    for (final tab in ['Summary', 'Line-ups', 'H2H', 'Table']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
    }
    expect(find.text('MATCH EVENTS'), findsOneWidget);
    expect(find.textContaining('Goal Disallowed'), findsOneWidget);
    for (final tab in ['Line-ups', 'H2H', 'Table']) {
      await t.tap(find.text(tab));
      await settle(t);
    }
    expect(find.text('Pts'), findsOneWidget);
    await t.tap(find.text('Line-ups'));
    await settle(t);
    expect(find.text('4-4-2'), findsOneWidget);
    expect(find.text('Scheibig'), findsOneWidget);
  });

  testWidgets('rewarded video unlocks a match\'s line-ups; score and table stay free', (t) async {
    await pump(t, sampleFeed());
    Ads.enabled = true; // ads can't load in tests, so the reward is granted straight away
    addTearDown(() => Ads.enabled = false);
    await t.tap(find.text('Felgueiras'));
    await settle(t);
    expect(find.text('2 - 1'), findsOneWidget);
    await t.tap(find.text('Line-ups'));
    await settle(t);
    expect(find.text('Unlock Line-ups'), findsOneWidget);
    expect(find.text('4-4-2'), findsNothing);
    await t.tap(find.text('Watch video to unlock'));
    await settle(t);
    expect(find.text('4-4-2'), findsOneWidget);
    for (final tab in ['H2H', 'Table']) {
      await t.tap(find.text(tab));
      await settle(t);
    }
    expect(find.text('Pts'), findsOneWidget);
  });

  testWidgets('following a team subscribes to its alert topics and survives restarts', (t) async {
    final push = NoPush();
    final s = await pump(t, sampleFeed(), push: push);
    await t.tap(find.text('Felgueiras'));
    await settle(t);
    await t.tap(find.text('Follow').first);
    await settle(t);
    expect(s.followsTeam('22382', 'Felgueiras'), isTrue);
    await t.runAsync(() => s.syncTopics());
    expect(push.subscribed, containsAll(['all', 'news', 'team_22382', 'team_22382_goal', 'team_22382_ft', 'featured_goal']));
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('teams_v2')!), [
      {'id': '22382', 'name': 'Felgueiras'},
    ]);

    // Turning off goal alerts drops just those topics.
    s.setAlertKind(AlertKind.goal, false);
    await t.runAsync(() => s.syncTopics());
    expect(push.subscribed, isNot(contains('team_22382_goal')));
    expect(push.subscribed, contains('team_22382_ft'));

    // Unfollow removes the team's topics.
    await t.tap(find.text('Following').first);
    await settle(t);
    await t.runAsync(() => s.syncTopics());
    expect(push.subscribed.where((x) => x.startsWith('team_')), isEmpty);
  });

  testWidgets('match bell turns alerts on for one match', (t) async {
    final push = NoPush();
    final s = await pump(t, sampleFeed(), push: push);
    await t.tap(find.text('Felgueiras'));
    await settle(t);
    await t.tap(find.byTooltip('Get alerts for this match'));
    await settle(t);
    expect(s.hasMatchAlert('3962241'), isTrue);
    await t.runAsync(() => s.syncTopics());
    expect(push.subscribed, containsAll(['match_3962241', 'match_3962241_goal']));
    expect(find.byTooltip('Alerts on'), findsOneWidget);
  });

  testWidgets('admin can switch alerts off: no topics at all', (t) async {
    final push = NoPush();
    final s = await pump(t, sampleFeed(), push: push, config: {'alertsEnabled': false});
    s.toggleTeam('22382', 'Felgueiras');
    await t.runAsync(() => s.syncTopics());
    expect(push.subscribed, isEmpty);
  });

  testWidgets('a tapped notification opens its match', (t) async {
    final push = NoPush();
    final s = await pump(t, sampleFeed(), push: push);
    await t.runAsync(() => s.startPush());
    push.tap(const PushTap(matchId: '3962241'));
    await settle(t);
    expect(find.text('Summary'), findsOneWidget);
  });

  testWidgets('version 2 followed teams are kept', (t) async {
    final s = await pump(t, sampleFeed(), prefs: {
      'teams': ['Porto Azul'],
    });
    expect(s.followsTeam('', 'Porto Azul'), isTrue);
    await openTab(t, 'Following');
    expect(find.text('Porto Azul'), findsWidgets);
  });

  testWidgets('leagues: standings, team page and top players', (t) async {
    await pump(t, sampleFeed());
    await openTab(t, 'Leagues');
    await t.tap(find.text('Premier League'));
    await settle(t);
    expect(find.text('TOP OF THE TABLE'), findsOneWidget); // Overview first
    await t.dragUntilVisible(find.text('SEASON STATS'), find.byType(ListView).last, const Offset(0, -300));
    expect(find.text('Best attack'), findsOneWidget);
    await t.tap(find.text('Table'));
    await settle(t);
    expect(find.text('Pts'), findsOneWidget);
    for (final tab in ['Fixtures', 'Results', 'Players']) {
      await t.tap(find.text(tab));
      await settle(t);
    }
    await t.pageBack();
    await settle(t);
    chip(t, 'Top players');
    await settle(t);
    expect(find.text('1'), findsWidgets);
    expect(find.textContaining('€'), findsWidgets);
  });

  testWidgets('team page: overview, fixtures and squad', (t) async {
    await pump(t, sampleFeed());
    await t.tap(find.text('Felgueiras'));
    await settle(t);
    await t.tap(find.text('Felgueiras').first, warnIfMissed: false); // name under badge
    await t.tap(find.byType(TeamBadge).first);
    await settle(t);
    expect(find.text('Overview'), findsOneWidget);
    for (final tab in ['Fixtures', 'Squad', 'Overview']) {
      await t.tap(find.text(tab));
      await settle(t);
    }
    expect(find.text('CLUB'), findsOneWidget);
  });

  testWidgets('news tab, and the admin can hide it', (t) async {
    await pump(t, sampleFeed());
    await openTab(t, 'News');
    expect(find.text('Headline number 5'), findsOneWidget);
    expect(find.textContaining('BBC Sport'), findsWidgets);
  });

  testWidgets('news hidden by the admin', (t) async {
    await pump(t, sampleFeed(), config: {'newsEnabled': false});
    expect(find.text('News'), findsNothing);
    await openTab(t, 'More');
    expect(find.text('Appearance'), findsOneWidget);
  });

  testWidgets('admin settings: maintenance screen', (t) async {
    await pump(t, sampleFeed(), config: {'maintenance': true, 'maintenanceMessage': 'Upgrading servers'});
    expect(find.text('Back soon'), findsOneWidget);
    expect(find.text('Upgrading servers'), findsOneWidget);
  });

  testWidgets('admin settings: announcement, featured and hidden games', (t) async {
    await pump(t, sampleFeed(), config: {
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

  testWidgets('every tab, notification settings and the privacy policy open', (t) async {
    await pump(t, sampleFeed());
    for (final name in ['Leagues', 'News', 'Following', 'More', 'Matches']) {
      await openTab(t, name);
    }
    await openTab(t, 'More');
    await t.tap(find.text('Notifications'));
    await settle(t);
    expect(find.text('Goals'), findsOneWidget);
    expect(find.text('Big matches'), findsOneWidget);
  });

  testWidgets('privacy policy', (t) async {
    await pump(t, FakeFeed(), home: const MoreScreen());
    await t.ensureVisible(find.text('Privacy policy'));
    await settle(t);
    await t.tap(find.text('Privacy policy'));
    await settle(t);
    expect(find.text('Notifications'), findsOneWidget);
    await t.dragUntilVisible(find.text('Ads'), find.byType(ListView), const Offset(0, -200));
    expect(find.text('Ads'), findsOneWidget);
  });

  testWidgets('white theme: chosen in More, saved, and every tab renders', (t) async {
    addTearDown(() => C.light = false);
    final feed = sampleFeed();
    Ads.enabled = false;
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'theme': 'dark'});
    final s = makeState(feed);
    await t.runAsync(() => s.load());
    addTearDown(s.pause);
    await t.pumpWidget(ScoreMateApp(state: s));
    await settle(t);
    expect(C.light, isFalse);
    await openTab(t, 'More');
    await t.tap(find.text('White'));
    await settle(t);
    expect(s.isLight, isTrue);
    expect(C.light, isTrue);
    expect(Theme.of(t.element(find.text('Appearance'))).brightness, Brightness.light);
    expect((await SharedPreferences.getInstance()).getString('theme'), 'light');
    for (final name in ['Matches', 'Leagues', 'News', 'Following']) {
      await openTab(t, name);
    }
    await openTab(t, 'Matches');
    await t.tap(find.text('Felgueiras'));
    await settle(t);
    expect(find.text('2 - 1'), findsOneWidget);
  });

  testWidgets('Auto follows the phone setting', (t) async {
    addTearDown(() => C.light = false);
    SharedPreferences.setMockInitialValues({});
    final s = makeState(FakeFeed());
    await t.runAsync(() => s.load());
    expect(s.themeChoice, ThemeChoice.system);
    s.setPlatformBrightness(Brightness.light);
    expect(C.light, isTrue);
    s.setPlatformBrightness(Brightness.dark);
    expect(C.light, isFalse);
  });

  group('Premium', () {
    final plans = [
      const PremiumPlan(basePlan: Premium.yearly, price: r'$9.99', perMonth: r'USD 0.83', trialDays: 7, priceMicros: 9990000, currency: 'USD'),
      const PremiumPlan(basePlan: Premium.monthly, price: r'$1.99', priceMicros: 1990000, currency: 'USD'),
    ];

    testWidgets('paywall offers the yearly trial and buying removes ads', (t) async {
      Ads.premium = false;
      final billing = NoBilling(available: true, plans: plans);
      final s = await pump(t, sampleFeed(), billing: billing, home: const PremiumScreen());
      await t.runAsync(() => s.startBilling());
      await settle(t);
      await t.dragUntilVisible(find.text('Restore purchase'), find.byType(ListView), const Offset(0, -300));
      await settle(t);
      expect(find.text('Start 7-day free trial'), findsOneWidget);
      expect(find.text('Save 58%'), findsOneWidget);
      expect(find.textContaining(r'then $9.99 per year'), findsOneWidget);
      await t.tap(find.text('Monthly'));
      await settle(t);
      expect(find.text('Subscribe'), findsOneWidget);
      await t.tap(find.text('Subscribe'));
      await settle(t);
      expect(billing.bought, ['monthly']);
      expect(s.premium, isTrue);
      expect(Ads.premium, isTrue);
      expect(find.text("You're Premium. Thanks for supporting ScoreMate!"), findsOneWidget);
      await t.pump(const Duration(seconds: 9));
    });

    testWidgets('an ended subscription brings ads back', (t) async {
      final s = await pump(t, sampleFeed(), billing: NoBilling(available: true, active: false), prefs: {'premium': true});
      // The shell re-checks Google Play on launch: the cached Premium flag is cleared.
      await t.runAsync(() => s.refreshPremium());
      expect(s.premium, isFalse);
      expect(Ads.premium, isFalse);
    });

    testWidgets('More shows Remove ads unless the admin turned Premium off', (t) async {
      await pump(t, sampleFeed(), home: const Shell());
      await t.tap(find.text('More'));
      await settle(t);
      expect(find.text('Remove ads'), findsOneWidget);
    });

    testWidgets('premium switch off hides the offer', (t) async {
      await pump(t, sampleFeed(), config: {'premiumEnabled': false});
      await t.tap(find.text('More'));
      await settle(t);
      expect(find.text('Remove ads'), findsNothing);
    });
  });
}
