import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:scoreline_admin/backend.dart';
import 'package:scoreline_admin/main.dart';
import 'package:scoreline_admin/remote_settings.dart';

class FakeBackend extends AdminBackend {
  FakeBackend({this.admin = true});
  bool admin;
  String? _uid;
  final _users = StreamController<String?>.broadcast();
  Map<String, dynamic>? stored;
  final Set<String> adminIds = {'ADMINUID000001'};
  int saves = 0;

  @override
  String? get email => _uid == null ? null : 'boss@example.com';
  @override
  String? get uid => _uid;
  @override
  Stream<String?> get userChanges => _users.stream;
  @override
  Future<void> signIn(String email, String password) async {
    if (password != 'right') throw const AdminError('Wrong email or password.');
    _uid = admin ? 'ADMINUID000001' : 'NEWUSER0000002';
    _users.add(_uid);
  }

  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Future<void> signOut() async {
    _uid = null;
    _users.add(null);
  }

  @override
  Future<bool> isAdmin() async => adminIds.contains(_uid);
  @override
  Future<SavedConfig> load() async =>
      stored == null ? const SavedConfig(RemoteSettings.defaults, exists: false) : SavedConfig(RemoteSettings.fromJson(stored));
  @override
  Future<void> save(RemoteSettings settings) async {
    saves++;
    stored = settings.toJson();
  }

  @override
  Future<List<String>> admins() async => adminIds.toList();
  @override
  Future<void> setAdmin(String uid, bool a) async => a ? adminIds.add(uid) : adminIds.remove(uid);

  final List<Map<String, dynamic>> outbox = [];
  @override
  Future<void> queuePush(Map<String, dynamic> push) async => outbox.add(push);
  @override
  Future<List<PushItem>> pushHistory() async => [
        for (var i = 0; i < outbox.length; i++) PushItem.fromJson('p$i', {...outbox[i], 'status': 'pending', 'createdAt': 0}),
      ];
  @override
  Future<void> cancelPush(String id) async => outbox.removeAt(int.parse(id.substring(1)));
  @override
  Future<NotifierStatus?> notifierStatus() async =>
      NotifierStatus(lastRun: DateTime.now(), ok: true, liveMatches: 1);
  @override
  Future<List<LogEntry>> alertLog(DateTime day) async => [
        LogEntry(at: DateTime.now(), kind: 'goal', title: 'GOAL! Northbridge 1-0 Kingsport', body: "12' Smith"),
      ];
  @override
  Future<PrimaryCheck> checkPrimary(String apiUrl, {http.Client? client}) async => const PrimaryCheck(
        status: 200,
        millis: 90,
        matches: [LiveMatch(id: '5001', home: 'Riverton', away: 'Eastport', homeId: '11', awayId: '12', league: 'England · Premier League', status: '34', h: 2, a: 1)],
      );
  @override
  Future<int> checkTable(String apiUrl, String key, {http.Client? client}) async => key == 'ScotlandPremiership' ? 12 : 0;

  @override
  Future<FeedCheck> checkFeed(String baseUrl, String league, {http.Client? client}) async => const FeedCheck(
        status: 200,
        millis: 120,
        games: [
          {'id': '77', 'league': 'Premier League', 'home': 'Northbridge', 'away': 'Kingsport', 'home_score': 1, 'away_score': 0, 'state': 'in', 'clock': "12'"},
        ],
      );
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<FakeBackend> signIn(WidgetTester t, {bool admin = true}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final b = FakeBackend(admin: admin);
  await t.pumpWidget(AdminApp(backend: b));
  await t.enterText(find.byType(TextField).at(0), 'boss@example.com');
  await t.enterText(find.byType(TextField).at(1), 'right');
  await t.tap(find.text('Sign in'));
  await settle(t);
  return b;
}

Future<void> go(WidgetTester t, String section) async {
  await t.tap(find.byTooltip('Open navigation menu'));
  await settle(t);
  await t.ensureVisible(find.text(section).last);
  await settle(t);
  await t.tap(find.text(section).last);
  await settle(t);
}

void main() {
  testWidgets('wrong password shows an error', (t) async {
    await t.pumpWidget(AdminApp(backend: FakeBackend()));
    await t.enterText(find.byType(TextField).at(0), 'boss@example.com');
    await t.enterText(find.byType(TextField).at(1), 'nope');
    await t.tap(find.text('Sign in'));
    await settle(t);
    expect(find.text('Wrong email or password.'), findsOneWidget);
  });

  testWidgets('non-admin sees their user id and setup steps', (t) async {
    await signIn(t, admin: false);
    expect(find.text('Not an admin yet'), findsOneWidget);
    expect(find.text('NEWUSER0000002'), findsOneWidget);
  });

  testWidgets('dashboard shows both feeds and the notifier', (t) async {
    await signIn(t);
    expect(find.text('Main API healthy'), findsOneWidget);
    expect(find.text('Backup healthy'), findsOneWidget);
    expect(find.text('Notifier running'), findsOneWidget);
  });

  testWidgets('admin turns on maintenance and saves', (t) async {
    final b = await signIn(t);
    await go(t, 'App status');
    await t.tap(find.text('Maintenance mode'));
    await settle(t);
    expect(find.text('Unsaved changes'), findsOneWidget);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.saves, 1);
    expect(b.stored!['maintenance'], isTrue);
    expect(find.text('Unsaved changes'), findsNothing);
  });

  testWidgets('admin features a live match and changes ads', (t) async {
    final b = await signIn(t);
    await go(t, 'Live matches');
    expect(find.text('Riverton 2-1 Eastport'), findsOneWidget);
    await t.tap(find.byTooltip('Feature').first);
    await settle(t);
    await go(t, 'Ads');
    await t.tap(find.text('All ads'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.stored!['featured'], ['5001']);
    expect(b.stored!['adsEnabled'], isFalse);
  });

  testWidgets('poll interval cannot go below 15 s; discard restores', (t) async {
    await signIn(t);
    await go(t, 'Data sources');
    await t.dragUntilVisible(find.text('Phones refresh every'), find.byType(ListView), const Offset(0, -300));
    for (var i = 0; i < 10; i++) {
      await t.tap(find.byTooltip('Less').first, warnIfMissed: false);
      await t.pump();
    }
    expect(find.text('15 s'), findsOneWidget);
    await t.tap(find.text('Discard'));
    await settle(t);
    expect(find.text('20 s'), findsOneWidget);
  });

  testWidgets('send alert from a live match fills the composer and queues it', (t) async {
    final b = await signIn(t);
    await go(t, 'Live matches');
    await t.tap(find.byTooltip('Send alert'));
    await settle(t);
    expect(find.text('NEW NOTIFICATION'), findsOneWidget);
    expect(find.widgetWithText(TextField, '5001'), findsOneWidget);
    await t.ensureVisible(find.text('Send').last);
    await settle(t);
    await t.tap(find.text('Send').last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Send').last);
    await settle(t);
    expect(b.outbox.single['target'], 'match');
    expect(b.outbox.single['targetId'], '5001');
    expect(b.outbox.single['title'], 'Riverton v Eastport');
    expect(find.text('Waiting'), findsOneWidget);
  });

  testWidgets('composer needs a title and a team id', (t) async {
    final b = await signIn(t);
    await go(t, 'Push notifications');
    expect(find.text('Add a title'), findsOneWidget);
    await t.tap(find.text('Team'));
    await settle(t);
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Big news');
    await settle(t);
    expect(find.text('Enter the team id (numbers)'), findsOneWidget);
    await t.tap(find.text('Riverton'));
    await settle(t);
    expect(find.text('Enter the team id (numbers)'), findsNothing);
    expect(b.outbox, isEmpty);
  });

  testWidgets('alerts log and competitions editor', (t) async {
    final b = await signIn(t);
    await go(t, 'Match alerts');
    // Big leagues: switch off Serie A and save.
    expect(find.text('Big-league alerts to everyone'), findsOneWidget);
    await t.dragUntilVisible(find.widgetWithText(FilterChip, 'Serie A'), find.byType(ListView).last, const Offset(0, -200));
    await settle(t);
    await t.tap(find.widgetWithText(FilterChip, 'Serie A'));
    await settle(t);
    await t.dragUntilVisible(find.text('GOAL! Northbridge 1-0 Kingsport'), find.byType(ListView).last, const Offset(0, -300));
    expect(find.text('GOAL! Northbridge 1-0 Kingsport'), findsOneWidget);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.stored!['bigLeagues'], isNot(contains('ItalySerieA')));
    expect(b.stored!['bigLeagues'], contains('EnglandPremierLeague'));
    await go(t, 'Competitions');
    await t.dragUntilVisible(find.text('ADD A COMPETITION'), find.byType(ListView).last, const Offset(0, -500));
    await t.enterText(find.widgetWithText(TextField, 'Table key'), 'ScotlandPremiership');
    await t.enterText(find.widgetWithText(TextField, 'Name shown in the app'), 'Premiership');
    await settle(t);
    await t.tap(find.text('Test'));
    await settle(t);
    expect(find.text('✓ 12 teams'), findsOneWidget);
    await t.tap(find.text('Add'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
    final keys = [for (final l in b.stored!['leagues'] as List) (l as Map)['key']];
    expect(keys.last, 'ScotlandPremiership');
    expect(keys.length, defaultLeagues.length + 1);
  });

  testWidgets('admin adds another admin and signs out', (t) async {
    final b = await signIn(t);
    await go(t, 'Admins');
    await t.enterText(find.widgetWithText(TextField, 'User id to add'), 'SECONDADMIN0003');
    await t.tap(find.byTooltip('Add admin'));
    await settle(t);
    expect(b.adminIds, contains('SECONDADMIN0003'));
    await b.signOut();
    await settle(t);
    expect(find.text('ScoreMate Admin'), findsOneWidget);
  });
}
