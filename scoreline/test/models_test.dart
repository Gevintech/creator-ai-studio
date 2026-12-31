import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/models.dart';

import 'fake_data.dart';

void main() {
  test('clock labels', () {
    expect(liveMatch.clock, "67'");
    expect(finishedMatch.clock, 'FT');
    expect(Match.fromJson(matchJson(5, 'live', 'HT', elapsed: 45)).clock, 'HT');
    expect(Match.fromJson(matchJson(6, 'other', 'PST')).clock, 'Postp.');
    final extra = Match.fromJson({...matchJson(7, 'live', '2H', elapsed: 90), 'status': {'short': '2H', 'elapsed': 90, 'extra': 3}});
    expect(extra.clock, "90+3'");
    expect(upcomingMatch.clock, matches(RegExp(r'^\d\d:\d\d$')));
  });

  test('kickoff is converted to local time', () {
    final m = Match.fromJson(matchJson(8, 'upcoming', 'NS', kickoff: DateTime.utc(2026, 12, 31, 18)));
    expect(m.kickoff!.isUtc, isFalse);
    expect(m.kickoff!.toUtc(), DateTime.utc(2026, 12, 31, 18));
  });

  test('scorers count own goals for the other team', () {
    final d = MatchDetail.fromJson({
      'match': matchJson(1, 'live', '2H', gh: 1, ga: 1),
      'events': [
        {'minute': 5, 'teamId': 10, 'player': 'A', 'type': 'goal', 'detail': 'Own Goal'},
        {'minute': 9, 'teamId': 10, 'player': 'B', 'type': 'goal', 'detail': 'Normal Goal'},
        {'minute': 20, 'teamId': 10, 'player': 'C', 'type': 'goal', 'detail': 'Missed Penalty'},
      ],
    });
    expect(d.goalsFor(10).map((e) => e.player), ['B']);
    expect(d.goalsFor(11).map((e) => e.player), ['A']);
  });

  test('bad or missing fields do not crash parsing', () {
    final m = Match.fromJson({'id': '12', 'status': null, 'league': null, 'home': null});
    expect(m.id, 12);
    expect(m.state, MatchState.other);
    expect(Stat.fromJson({'name': 'Possession', 'home': '58', 'away': 42, 'percent': true}).fmt(58), '58%');
    expect(Player.fromJson({'name': 'Kevin De Bruyne'}).shortName, 'Bruyne');
  });
}
