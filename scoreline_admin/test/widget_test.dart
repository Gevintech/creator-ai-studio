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

  testWidgets('admin turns on maintenance and saves', (t) async {
    final b = await signIn(t);
    expect(find.text('Healthy'), findsOneWidget);
    await t.tap(find.text('App').last);
    await settle(t);
    await t.tap(find.text('Maintenance mode'));
    await settle(t);
    expect(find.text('Unsaved changes'), findsOneWidget);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.saves, 1);
    expect(b.stored!['maintenance'], isTrue);
    expect(find.text('Unsaved changes'), findsNothing);
  });

  testWidgets('admin features a live game and changes ads', (t) async {
    final b = await signIn(t);
    await t.tap(find.text('Matches').last);
    await settle(t);
    expect(find.text('Northbridge v Kingsport'), findsOneWidget);
    await t.tap(find.byTooltip('Feature'));
    await settle(t);
    await t.tap(find.text('Ads').last);
    await settle(t);
    await t.tap(find.text('All ads'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.stored!['featured'], ['77']);
    expect(b.stored!['adsEnabled'], isFalse);
  });

  testWidgets('poll interval cannot go below 15 s; discard restores', (t) async {
    await signIn(t);
    await t.tap(find.text('Feed').last);
    await settle(t);
    for (var i = 0; i < 10; i++) {
      await t.tap(find.byTooltip('Less').first, warnIfMissed: false);
      await t.pump();
    }
    expect(find.text('15 s'), findsOneWidget);
    await t.tap(find.text('Discard'));
    await settle(t);
    expect(find.text('20 s'), findsOneWidget);
  });

  testWidgets('admin adds another admin and signs out', (t) async {
    final b = await signIn(t);
    await t.tap(find.text('App').last);
    await settle(t);
    await t.dragUntilVisible(find.text('User id to add'), find.byType(ListView), const Offset(0, -300));
    await t.enterText(find.widgetWithText(TextField, 'User id to add'), 'SECONDADMIN0003');
    await t.tap(find.byTooltip('Add admin'));
    await settle(t);
    expect(b.adminIds, contains('SECONDADMIN0003'));
    await b.signOut();
    await settle(t);
    expect(find.text('ScoreLine Admin'), findsOneWidget);
  });
}
