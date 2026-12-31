import 'package:scoreline/models.dart';
import 'package:scoreline/services/api.dart';

Map<String, dynamic> matchJson(int id, String state, String short,
        {int? elapsed, int? gh, int? ga, String home = 'Northbridge', String away = 'Kingsport', int league = 39, DateTime? kickoff}) =>
    {
      'id': id,
      'kickoff': (kickoff ?? DateTime.now().toUtc()).toIso8601String(),
      'status': {'short': short, 'long': short, 'elapsed': elapsed, 'extra': null},
      'state': state,
      'venue': 'North Park',
      'league': {'id': league, 'name': 'Premier Division', 'country': 'England', 'logo': '', 'flag': null, 'round': 'Regular Season - 18', 'season': 2025},
      'home': {'id': id * 10, 'name': home, 'logo': ''},
      'away': {'id': id * 10 + 1, 'name': away, 'logo': ''},
      'goals': {'home': gh, 'away': ga},
      'penalties': {'home': null, 'away': null},
    };

final liveMatch = Match.fromJson(matchJson(1, 'live', '2H', elapsed: 67, gh: 2, ga: 1));
final upcomingMatch = Match.fromJson(matchJson(2, 'upcoming', 'NS',
    home: 'Lagos Falcons', away: 'Accra Royals', kickoff: DateTime.now().toUtc().add(const Duration(hours: 3))));
final finishedMatch = Match.fromJson(matchJson(3, 'finished', 'FT', gh: 2, ga: 2, home: 'Porto Azul', away: 'Lisboa Verde', league: 94));

MatchDetail detailFor(Match m) => MatchDetail.fromJson({
      'match': matchJson(m.id, m.state.name, m.short,
          elapsed: m.elapsed, gh: m.homeGoals, ga: m.awayGoals, home: m.home.name, away: m.away.name, kickoff: m.kickoff?.toUtc()),
      'events': [
        {'minute': 12, 'teamId': m.home.id, 'player': 'Chidi Okafor', 'assist': null, 'type': 'goal', 'detail': 'Normal Goal'},
        {'minute': 29, 'teamId': m.away.id, 'player': 'Lindqvist', 'type': 'card', 'detail': 'Yellow Card'},
        {'minute': 44, 'teamId': m.away.id, 'player': 'Haddad', 'assist': 'Moreau', 'type': 'goal', 'detail': 'Normal Goal'},
        {'minute': 58, 'teamId': m.home.id, 'player': 'Mensah', 'assist': 'Okafor', 'type': 'goal', 'detail': 'Penalty'},
        {'minute': 63, 'extra': null, 'teamId': m.away.id, 'player': 'Becker', 'assist': 'Silva', 'type': 'subst', 'detail': 'Substitution 1'},
        {'minute': 66, 'teamId': m.away.id, 'player': 'Novak', 'type': 'var', 'detail': 'Goal cancelled'},
      ],
      'stats': [
        {'name': 'Possession', 'home': 58, 'away': 42, 'percent': true},
        {'name': 'Shots', 'home': 14, 'away': 9, 'percent': false},
        {'name': 'xG', 'home': 1.8, 'away': 0.9, 'percent': false},
      ],
      'lineups': [
        {
          'teamId': m.home.id,
          'formation': '4-2-3-1',
          'coach': 'A. Coach',
          'color': 'd7263d',
          'startXI': [
            for (final (i, g) in ['1:1', '2:1', '2:2', '2:3', '2:4', '3:1', '3:2', '4:1', '4:2', '4:3', '5:1'].indexed)
              {'name': 'Home Player${i + 1}', 'number': i + 1, 'pos': 'M', 'grid': g},
          ],
          'substitutes': [
            {'name': 'Sub One', 'number': 12},
          ],
        },
        {
          'teamId': m.away.id,
          'formation': '4-3-3',
          'color': 'ffffff',
          'startXI': [
            for (final (i, g) in ['1:1', '2:1', '2:2', '2:3', '2:4', '3:1', '3:2', '3:3', '4:1', '4:2', '4:3'].indexed)
              {'name': 'Away Player${i + 1}', 'number': i + 1, 'grid': g},
          ],
          'substitutes': [],
        },
      ],
      'h2h': [matchJson(9, 'finished', 'FT', gh: 0, ga: 1, home: m.away.name, away: m.home.name)],
    });

class FakeApi extends FootballApi {
  FakeApi({this.fail}) : super(base: 'http://test');
  final ApiException? fail;
  int matchCalls = 0;

  @override
  Future<List<LeagueGroup>> matches(DateTime day) async {
    matchCalls++;
    if (fail != null) throw fail!;
    return [
      LeagueGroup(liveMatch.league, [liveMatch]),
      LeagueGroup(upcomingMatch.league, [upcomingMatch]),
      LeagueGroup(finishedMatch.league, [finishedMatch]),
    ];
  }

  @override
  Future<MatchDetail> match(int id) async {
    if (fail != null) throw fail!;
    return detailFor([liveMatch, upcomingMatch, finishedMatch].firstWhere((m) => m.id == id, orElse: () => liveMatch));
  }

  @override
  Future<Standings> standings(int league, int season) async => Standings.fromJson({
        'groups': [
          {
            'name': 'Premier Division',
            'rows': [
              {'rank': 1, 'team': {'id': 11, 'name': 'Kingsport'}, 'played': 18, 'goalsDiff': 21, 'points': 41},
              {'rank': 2, 'team': {'id': 10, 'name': 'Northbridge'}, 'played': 18, 'goalsDiff': 17, 'points': 39},
            ],
          },
        ],
      });

  @override
  Future<LeagueOverview> league(int id) async => LeagueOverview(
        season: 2025,
        standings: await standings(id, 2025),
        upcoming: [upcomingMatch],
        results: [finishedMatch],
      );
}
