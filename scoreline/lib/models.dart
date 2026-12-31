/// Data shapes returned by the server's /api/public/football routes.
library;

int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
int? _in(Object? v) => v == null ? null : (v is num ? v.toInt() : int.tryParse('$v'));
double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
String _s(Object? v) => v == null ? '' : '$v';
String? _sn(Object? v) => v == null || '$v'.isEmpty ? null : '$v';
List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : const [];
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

class Team {
  final int id;
  final String name;
  final String logo;
  const Team({required this.id, required this.name, this.logo = ''});
  factory Team.fromJson(Map<String, dynamic> j) => Team(id: _i(j['id']), name: _s(j['name']), logo: _s(j['logo']));
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'logo': logo};
}

class League {
  final int id;
  final String name;
  final String country;
  final String logo;
  final String? flag;
  final String round;
  final int? season;
  const League({
    required this.id,
    required this.name,
    this.country = '',
    this.logo = '',
    this.flag,
    this.round = '',
    this.season,
  });
  factory League.fromJson(Map<String, dynamic> j) => League(
        id: _i(j['id']),
        name: _s(j['name']),
        country: _s(j['country']),
        logo: _s(j['logo']),
        flag: _sn(j['flag']),
        round: _s(j['round']),
        season: _in(j['season']),
      );
}

enum MatchState { live, upcoming, finished, other }

class Match {
  final int id;
  final DateTime? kickoff; // local time
  final String short;
  final String long;
  final int? elapsed;
  final int? extra;
  final MatchState state;
  final String? venue;
  final String? referee;
  final League league;
  final Team home;
  final Team away;
  final int? homeGoals;
  final int? awayGoals;
  final int? homePens;
  final int? awayPens;

  const Match({
    required this.id,
    required this.kickoff,
    required this.short,
    this.long = '',
    this.elapsed,
    this.extra,
    required this.state,
    this.venue,
    this.referee,
    required this.league,
    required this.home,
    required this.away,
    this.homeGoals,
    this.awayGoals,
    this.homePens,
    this.awayPens,
  });

  factory Match.fromJson(Map<String, dynamic> j) {
    final st = _map(j['status']);
    final goals = _map(j['goals']);
    final pens = _map(j['penalties']);
    final k = _sn(j['kickoff']);
    return Match(
      id: _i(j['id']),
      kickoff: k == null ? null : DateTime.tryParse(k)?.toLocal(),
      short: _s(st['short']),
      long: _s(st['long']),
      elapsed: _in(st['elapsed']),
      extra: _in(st['extra']),
      state: MatchState.values.firstWhere((s) => s.name == j['state'], orElse: () => MatchState.other),
      venue: _sn(j['venue']),
      referee: _sn(j['referee']),
      league: League.fromJson(_map(j['league'])),
      home: Team.fromJson(_map(j['home'])),
      away: Team.fromJson(_map(j['away'])),
      homeGoals: _in(goals['home']),
      awayGoals: _in(goals['away']),
      homePens: _in(pens['home']),
      awayPens: _in(pens['away']),
    );
  }

  bool get isLive => state == MatchState.live;
  bool get hasScore => homeGoals != null && awayGoals != null && state != MatchState.upcoming;
  bool involves(int teamId) => home.id == teamId || away.id == teamId;

  /// Short label for the minute column: 67', 90+3', HT, FT, 19:00, Postp.
  String get clock {
    switch (state) {
      case MatchState.live:
        if (short == 'HT') return 'HT';
        if (short == 'BT') return 'Break';
        if (short == 'P') return 'Pens';
        if (short == 'SUSP' || short == 'INT') return 'Paused';
        if (elapsed == null) return 'Live';
        return extra != null && extra! > 0 ? "$elapsed+$extra'" : "$elapsed'";
      case MatchState.upcoming:
        return kickoff == null ? 'TBD' : hhmm(kickoff!);
      case MatchState.finished:
        return short == 'FT' ? 'FT' : short; // AET, PEN
      case MatchState.other:
        return const {
              'PST': 'Postp.',
              'CANC': 'Canc.',
              'ABD': 'Aband.',
              'AWD': 'Awarded',
              'WO': 'W/O',
            }[short] ??
            short;
    }
  }
}

String two(int n) => n.toString().padLeft(2, '0');
String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

class LeagueGroup {
  final League league;
  final List<Match> matches;
  const LeagueGroup(this.league, this.matches);
  factory LeagueGroup.fromJson(Map<String, dynamic> j) =>
      LeagueGroup(League.fromJson(_map(j['league'])), _list(j['matches']).map(Match.fromJson).toList());
}

class MatchEvent {
  final int minute;
  final int? extra;
  final int teamId;
  final String player;
  final String? assist;
  final String type; // goal | card | subst | var
  final String detail;
  const MatchEvent({
    required this.minute,
    this.extra,
    required this.teamId,
    required this.player,
    this.assist,
    required this.type,
    this.detail = '',
  });
  factory MatchEvent.fromJson(Map<String, dynamic> j) => MatchEvent(
        minute: _i(j['minute']),
        extra: _in(j['extra']),
        teamId: _i(j['teamId']),
        player: _s(j['player']),
        assist: _sn(j['assist']),
        type: _s(j['type']),
        detail: _s(j['detail']),
      );

  String get clock => extra != null && extra! > 0 ? "$minute+$extra'" : "$minute'";
  bool get isGoal => type == 'goal' && !detail.toLowerCase().contains('missed');
  bool get isOwnGoal => detail.toLowerCase().contains('own goal');
  bool get isRed => type == 'card' && detail.toLowerCase().contains('red');
}

class Stat {
  final String name;
  final double home;
  final double away;
  final bool percent;
  const Stat(this.name, this.home, this.away, {this.percent = false});
  factory Stat.fromJson(Map<String, dynamic> j) =>
      Stat(_s(j['name']), _d(j['home']), _d(j['away']), percent: j['percent'] == true);
  String fmt(double v) {
    final s = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
    return percent ? '$s%' : s;
  }
}

class Player {
  final String name;
  final int? number;
  final String? pos;
  final String? grid;
  const Player({required this.name, this.number, this.pos, this.grid});
  factory Player.fromJson(Map<String, dynamic> j) =>
      Player(name: _s(j['name']), number: _in(j['number']), pos: _sn(j['pos']), grid: _sn(j['grid']));

  /// Surname for small labels on the pitch.
  String get shortName {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? name : parts.last;
  }
}

class Lineup {
  final int teamId;
  final String formation;
  final String? coach;
  final String? color;
  final String? numberColor;
  final List<Player> startXI;
  final List<Player> substitutes;
  const Lineup({
    required this.teamId,
    this.formation = '',
    this.coach,
    this.color,
    this.numberColor,
    this.startXI = const [],
    this.substitutes = const [],
  });
  factory Lineup.fromJson(Map<String, dynamic> j) => Lineup(
        teamId: _i(j['teamId']),
        formation: _s(j['formation']),
        coach: _sn(j['coach']),
        color: _sn(j['color']),
        numberColor: _sn(j['numberColor']),
        startXI: _list(j['startXI']).map(Player.fromJson).toList(),
        substitutes: _list(j['substitutes']).map(Player.fromJson).toList(),
      );
}

class MatchDetail {
  final Match match;
  final List<MatchEvent> events;
  final List<Stat> stats;
  final List<Lineup> lineups;
  final List<Match> h2h;
  const MatchDetail({
    required this.match,
    this.events = const [],
    this.stats = const [],
    this.lineups = const [],
    this.h2h = const [],
  });
  factory MatchDetail.fromJson(Map<String, dynamic> j) => MatchDetail(
        match: Match.fromJson(_map(j['match'])),
        events: _list(j['events']).map(MatchEvent.fromJson).toList(),
        stats: _list(j['stats']).map(Stat.fromJson).toList(),
        lineups: _list(j['lineups']).map(Lineup.fromJson).toList(),
        h2h: _list(j['h2h']).map(Match.fromJson).toList(),
      );

  List<MatchEvent> goalsFor(int teamId) => events
      .where((e) => e.isGoal && ((e.teamId == teamId) != e.isOwnGoal))
      .toList();
}

class StandingRow {
  final int rank;
  final Team team;
  final int played, win, draw, lose, goalsDiff, points;
  final String form;
  final String? description;
  const StandingRow({
    required this.rank,
    required this.team,
    this.played = 0,
    this.win = 0,
    this.draw = 0,
    this.lose = 0,
    this.goalsDiff = 0,
    this.points = 0,
    this.form = '',
    this.description,
  });
  factory StandingRow.fromJson(Map<String, dynamic> j) => StandingRow(
        rank: _i(j['rank']),
        team: Team.fromJson(_map(j['team'])),
        played: _i(j['played']),
        win: _i(j['win']),
        draw: _i(j['draw']),
        lose: _i(j['lose']),
        goalsDiff: _i(j['goalsDiff']),
        points: _i(j['points']),
        form: _s(j['form']),
        description: _sn(j['description']),
      );
}

class StandingGroup {
  final String name;
  final List<StandingRow> rows;
  const StandingGroup(this.name, this.rows);
  factory StandingGroup.fromJson(Map<String, dynamic> j) =>
      StandingGroup(_s(j['name']), _list(j['rows']).map(StandingRow.fromJson).toList());
}

class Standings {
  final List<StandingGroup> groups;
  const Standings(this.groups);
  factory Standings.fromJson(Map<String, dynamic> j) =>
      Standings(_list(j['groups']).map(StandingGroup.fromJson).toList());
}

class LeagueOverview {
  final int season;
  final Standings standings;
  final List<Match> upcoming;
  final List<Match> results;
  const LeagueOverview({required this.season, required this.standings, this.upcoming = const [], this.results = const []});
  factory LeagueOverview.fromJson(Map<String, dynamic> j) => LeagueOverview(
        season: _i(j['season']),
        standings: Standings.fromJson(_map(j['standings'])),
        upcoming: _list(j['upcoming']).map(Match.fromJson).toList(),
        results: _list(j['results']).map(Match.fromJson).toList(),
      );
}

/// Leagues on the Leagues tab (same ids as POPULAR_LEAGUES on the server).
const popularLeagues = <League>[
  League(id: 39, name: 'Premier League', country: 'England'),
  League(id: 140, name: 'La Liga', country: 'Spain'),
  League(id: 135, name: 'Serie A', country: 'Italy'),
  League(id: 78, name: 'Bundesliga', country: 'Germany'),
  League(id: 61, name: 'Ligue 1', country: 'France'),
  League(id: 2, name: 'UEFA Champions League', country: 'Europe'),
  League(id: 3, name: 'UEFA Europa League', country: 'Europe'),
  League(id: 848, name: 'UEFA Conference League', country: 'Europe'),
  League(id: 12, name: 'CAF Champions League', country: 'Africa'),
  League(id: 6, name: 'Africa Cup of Nations', country: 'Africa'),
  League(id: 1, name: 'World Cup', country: 'World'),
  League(id: 94, name: 'Primeira Liga', country: 'Portugal'),
  League(id: 88, name: 'Eredivisie', country: 'Netherlands'),
  League(id: 307, name: 'Saudi Pro League', country: 'Saudi Arabia'),
  League(id: 253, name: 'Major League Soccer', country: 'USA'),
];

String leagueLogo(int id) => 'https://media.api-sports.io/football/leagues/$id.png';
