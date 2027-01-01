import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/models.dart';
import 'package:scoreline/remote_settings.dart';
import 'package:scoreline/services/fixtures.dart';
import 'package:scoreline/services/logos.dart';

import 'widget_test.dart' show pump, settle, sampleFeed;

Map<String, Object?> payload(DateTime kickoff) => {
      'leagues': {
        'EnglandPremierLeague': {
          'name': 'English Premier League',
          'badge': 'https://r2.thesportsdb.com/images/media/league/badge/epl.png',
          'events': [
            {'id': '11', 't': kickoff.toUtc().millisecondsSinceEpoch, 'home': 'Chelsea', 'away': 'Newcastle United', 'status': 'NS'},
            {'id': '12', 't': kickoff.toUtc().add(const Duration(hours: 2)).millisecondsSinceEpoch, 'home': 'Leeds United', 'away': 'Everton', 'status': 'PST'},
            {'id': '13', 't': kickoff.toUtc().subtract(const Duration(days: 2)).millisecondsSinceEpoch, 'home': 'Arsenal', 'away': 'Brentford', 'status': 'FT', 'hs': 2, 'as': 1},
          ],
        },
      },
      'logos': {'chelsea': 'https://r2.thesportsdb.com/images/media/team/badge/chelsea.png'},
    };

void main() {
  test('schedule: exact local kick-off, final scores, postponed, merge with live feed', () {
    final f = Fixtures();
    final ko = DateTime.now().add(const Duration(days: 1));
    f.apply(payload(DateTime(ko.year, ko.month, ko.day, 15, 30)), RemoteSettings.defaults);
    final day = f.on(ko);
    expect(day.map((g) => g.home), ['Chelsea', 'Leeds United']);
    expect(day.first.label, '15:30');
    expect(day.first.isFixture, isTrue);
    expect(day.first.league, 'England · Premier League');
    expect(day[1].state, GameState.post);
    final done = f.forLeague('EnglandPremierLeague').firstWhere((g) => g.home == 'Arsenal');
    expect((done.homeScore, done.awayScore, done.label), (2, 1, 'FT'));
    expect(f.leagueBadges['EnglandPremierLeague'], contains('epl.png'));

    final live = [
      const Game(id: '9', source: Source.primary, league: 'x', home: 'Chelsea FC', away: 'Newcastle', state: GameState.live),
    ];
    final merged = Fixtures.mergeDay(live, day);
    expect(merged.length, 2, reason: 'Chelsea v Newcastle is already live; Leeds v Everton is added');
  });

  test('crests from the worker show without a lookup', () {
    Logos.reset();
    Logos.enabled = true;
    addTearDown(() {
      Logos.enabled = false;
      Logos.reset();
    });
    Logos.addKnown({'chelsea': 'https://x/chelsea.png', 'bodoglimt': 'https://x/bodo.png'});
    expect(Logos.urlFor('Chelsea FC'), 'https://x/chelsea.png');
    expect(Logos.urlFor('Bodø/Glimt'), 'https://x/bodo.png');
    expect(Logos.teamKey('Bodø/Glimt'), 'bodoglimt');
  });

  testWidgets("day strip: tomorrow's fixtures with kick-off times", (t) async {
    final s = await pump(t, sampleFeed());
    final ko = DateTime.now().add(const Duration(days: 1));
    s.fixtures.apply(payload(DateTime(ko.year, ko.month, ko.day, 15, 30)), s.settings);
    await settle(t);
    await t.tap(find.byKey(const ValueKey('day1')));
    await settle(t);
    expect(find.text('Chelsea'), findsOneWidget);
    expect(find.text('15:30'), findsOneWidget);
    expect(find.textContaining('kick-off times in your time zone'), findsOneWidget);
    await t.dragUntilVisible(find.byKey(const ValueKey('day2')), find.byKey(const ValueKey('days')), const Offset(-120, 0));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('day2')));
    await settle(t);
    expect(find.text('No big matches this day'), findsOneWidget);
    await t.dragUntilVisible(find.byKey(const ValueKey('day0')), find.byKey(const ValueKey('days')), const Offset(120, 0));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('day0')));
    await settle(t);
    expect(find.text('Chelsea'), findsNothing);
  });
}
