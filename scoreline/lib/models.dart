/// Match, table, team, player and news data from the football API (main source) and
/// the live-scores feed (backup).
library;

import 'remote_settings.dart';

export 'remote_settings.dart' show LeagueRef;

enum GameState { pre, live, post }

/// primary: main API (live), backup: backup feed, fixture: the schedule from our worker.
enum Source { primary, backup, fixture }

String _s(Object? v) => v == null ? '' : '$v'.trim();
int _n(Object? v) => v is num ? v.toInt() : int.tryParse(_s(v)) ?? 0;
List<Map<String, dynamic>> _maps(Object? v) {
  final list = v is List ? v : (v is Map ? v.values.toList() : const []);
  return [for (final e in list) if (e is Map) e.map((k, val) => MapEntry('$k', val))];
}

Map<String, dynamic> _map(Object? v) => v is Map ? v.map((k, val) => MapEntry('$k', val)) : <String, dynamic>{};

/// "dd/MM/yyyy" + "HH:mm" in UTC, as the main API sends them, to local time.
DateTime? parseKickoff(String date, String time) {
  final d = RegExp(r'^(\d{1,2})[./](\d{1,2})[./](\d{4})$').firstMatch(date.trim());
  final t = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time.trim());
  if (d == null) return null;
  return DateTime.utc(int.parse(d[3]!), int.parse(d[2]!), int.parse(d[1]!), t == null ? 0 : int.parse(t[1]!),
          t == null ? 0 : int.parse(t[2]!))
      .toLocal();
}

const _finished = {'FT', 'AET', 'PEN.', 'PEN', 'AFTER PEN.', 'FT_PEN', 'AP', 'AWARDED', 'AWD'};
const _stopped = {'POSTP.', 'POSTP', 'CANC.', 'CANC', 'ABAN.', 'ABAN', 'SUSP.', 'SUSP', 'INT.', 'DELAYED', 'TBA', 'WO'};
const _livePhases = {'HT', 'ET', 'BT', 'P', 'PEN LIVE', 'BREAK', 'LIVE'};

class Game {
  final String id;
  final Source source;
  final String league; // display label, e.g. "England · Premier League"
  final String leagueKey; // main API table key, empty for backup games
  final String country;
  final String home;
  final String away;
  final String homeId;
  final String awayId;
  final int homeScore;
  final int awayScore;
  final GameState state;
  final String clock; // e.g. 67'
  final String status; // raw status text
  final DateTime? kickoff;
  final int homeRed;
  final int awayRed;

  const Game({
    required this.id,
    this.source = Source.backup,
    required this.league,
    this.leagueKey = '',
    this.country = '',
    required this.home,
    required this.away,
    this.homeId = '',
    this.awayId = '',
    this.homeScore = 0,
    this.awayScore = 0,
    required this.state,
    this.clock = '',
    this.status = '',
    this.kickoff,
    this.homeRed = 0,
    this.awayRed = 0,
  });

  /// A game from the backup live-scores feed.
  static Game? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['id']);
    if (id.isEmpty) return null;
    return Game(
      id: id,
      league: _s(raw['league']),
      home: _s(raw['home']),
      away: _s(raw['away']),
      homeScore: _n(raw['home_score']),
      awayScore: _n(raw['away_score']),
      state: switch (raw['state']) {
        'in' => GameState.live,
        'post' => GameState.post,
        _ => GameState.pre,
      },
      clock: _s(raw['clock']),
      status: _s(raw['status']),
    );
  }

  /// A game from the main API (live list, team fixtures, recent form).
  static Game? fromPrimary(Object? raw, {String country = '', String leagueName = ''}) {
    if (raw is! Map) return null;
    final m = _map(raw);
    final id = _s(m['id']);
    final home = _s(m['localteam']);
    final away = _s(m['visitorteam']);
    if (id.isEmpty || home.isEmpty || away.isEmpty) return null;
    final status = _s(m['status']);
    final up = status.toUpperCase();
    final score = RegExp(r'(\d+)\s*-\s*(\d+)').firstMatch(_s(m['scoretime']));
    final minute = RegExp(r'^(\d{1,3})(\+\d+)?$').firstMatch(status);
    GameState state;
    var clock = '';
    if (minute != null) {
      state = GameState.live;
      clock = "${minute[1]}${minute[2] ?? ''}'";
    } else if (_livePhases.contains(up)) {
      state = GameState.live;
      clock = up == 'HT' ? 'HT' : status;
    } else if (_finished.contains(up) || _stopped.contains(up)) {
      state = GameState.post;
    } else {
      state = GameState.pre;
    }
    final c = country.isNotEmpty ? country : _s(m['filegroup']);
    final l = leagueName.isNotEmpty ? leagueName : _s(m['leaguename']);
    return Game(
      id: id,
      source: Source.primary,
      league: c.isEmpty ? l : (l.isEmpty ? c : '$c · $l'),
      leagueKey: _s(m['leagueKey']),
      country: c,
      home: home,
      away: away,
      homeId: _s(m['gs_localteamid']),
      awayId: _s(m['gs_visitorteamid']),
      homeScore: score == null ? 0 : int.parse(score[1]!),
      awayScore: score == null ? 0 : int.parse(score[2]!),
      state: state,
      clock: clock,
      status: status,
      kickoff: parseKickoff(_s(m['date']), _s(m['time'])),
      homeRed: _n(m['localteamrc']),
      awayRed: _n(m['visitorteamrc']),
    );
  }

  bool get isLive => state == GameState.live;
  bool get isPrimary => source == Source.primary;
  bool get isFixture => source == Source.fixture;

  /// Postponed, cancelled, abandoned...: no score to show.
  bool get isStopped => _stopped.contains(status.toUpperCase());
  bool get hasScore => state != GameState.pre && !isStopped;
  bool involves(String team) => home == team || away == team;

  bool get _halfTime {
    final st = status.toLowerCase();
    return st == 'ht' || st.contains('half');
  }

  /// Short label for the left column: 67', HT, FT, or the kick-off time.
  String get label {
    switch (state) {
      case GameState.live:
        if (_halfTime) return 'HT';
        return clock.isNotEmpty ? clock : 'Live';
      case GameState.post:
        final st = status.trim();
        if (isStopped) return st.replaceAll('.', '');
        // Keep short finals like "AET" or "Pen."; anything longer becomes FT.
        return st.isNotEmpty && st.length <= 7 ? st : 'FT';
      case GameState.pre:
        final k = kickoff;
        if (k != null && (isPrimary || isFixture)) return hhmm(k);
        return status;
    }
  }

  Game copyWith({GameState? state, int? homeScore, int? awayScore, String? clock, String? status}) => Game(
        id: id,
        source: source,
        league: league,
        leagueKey: leagueKey,
        country: country,
        home: home,
        away: away,
        homeId: homeId,
        awayId: awayId,
        homeScore: homeScore ?? this.homeScore,
        awayScore: awayScore ?? this.awayScore,
        state: state ?? this.state,
        clock: clock ?? this.clock,
        status: status ?? this.status,
        kickoff: kickoff,
        homeRed: homeRed,
        awayRed: awayRed,
      );
}

/// Parses the main API's /live: countries -> leagues -> matches.
List<Game> parsePrimaryLive(Object? body) {
  final out = <Game>[];
  final countries = body is List ? body : (body is Map ? (body['data'] ?? body['countries'] ?? const []) : const []);
  if (countries is! List) return out;
  for (final c in _maps(countries)) {
    final country = _s(c['country']);
    for (final l in _maps(c['leagues'])) {
      for (final m in _maps(l['matches'])) {
        final g = Game.fromPrimary(m, country: country, leagueName: _s(l['league']));
        if (g != null) out.add(g);
      }
    }
  }
  return out;
}

// ---------- match details ----------

enum Side { home, away }

class MatchEvent {
  final String type; // goal, yellowcard, redcard, yellowred, var, subst, penalty...
  final Side side;
  final String minute;
  final String player;
  final String playerId;
  final String assist;
  final String result; // e.g. "[1 - 0]"
  const MatchEvent({required this.type, required this.side, required this.minute, this.player = '', this.playerId = '', this.assist = '', this.result = ''});

  bool get isGoal => type == 'goal' || type == 'penalty' || type == 'owngoal';
  bool get isRed => type == 'redcard' || type == 'yellowred';
  int get sortMinute => _n(minute.split('+').first) * 100 + _n(minute.contains('+') ? minute.split('+').last : '0');

  static MatchEvent? fromJson(Map<String, dynamic> m) {
    final type = _s(m['type']).toLowerCase();
    // Substitutions are listed separately (with player in and out).
    if (type.isEmpty || type == 'subst' || type == 'substitution') return null;
    final extra = _s(m['extra_min']);
    final min = _s(m['minute']);
    return MatchEvent(
      type: type,
      side: _s(m['team']) == 'visitorteam' ? Side.away : Side.home,
      minute: extra.isNotEmpty && extra != '0' ? '$min+$extra' : min,
      player: _s(m['player']),
      playerId: _s(m['playerId']),
      assist: _s(m['assist']),
      result: _s(m['result']).replaceAll(RegExp(r'[\[\]]'), ''),
    );
  }
}

class LineupPlayer {
  final String id;
  final String name;
  final String number;
  final String pos;
  final double? x; // 0..1 across the pitch
  final double? y; // 0..1 from own goal
  const LineupPlayer({required this.id, required this.name, this.number = '', this.pos = '', this.x, this.y});

  static LineupPlayer fromJson(Map<String, dynamic> m) => LineupPlayer(
        id: _s(m['id']),
        name: _s(m['name']),
        number: _s(m['number']),
        pos: _s(m['posV3']).isNotEmpty ? _s(m['posV3']) : _s(m['pos']),
        x: m['x'] is num ? (m['x'] as num).toDouble() : null,
        y: m['y'] is num ? (m['y'] as num).toDouble() : null,
      );
}

class Substitution {
  final Side side;
  final String minute;
  final String playerIn;
  final String playerOut;
  final bool injury;
  const Substitution(this.side, this.minute, this.playerIn, this.playerOut, this.injury);
}

class Lineups {
  final List<LineupPlayer> home;
  final List<LineupPlayer> away;
  final List<LineupPlayer> homeBench;
  final List<LineupPlayer> awayBench;
  final String homeFormation;
  final String awayFormation;
  final String homeColor; // hex without '#'
  final String awayColor;
  const Lineups({
    this.home = const [],
    this.away = const [],
    this.homeBench = const [],
    this.awayBench = const [],
    this.homeFormation = '',
    this.awayFormation = '',
    this.homeColor = '',
    this.awayColor = '',
  });
  bool get isEmpty => home.isEmpty && away.isEmpty;
}

class StatLine {
  final String label;
  final String home;
  final String away;
  const StatLine(this.label, this.home, this.away);
  double get homeShare {
    final h = double.tryParse(home.replaceAll('%', '')) ?? 0, a = double.tryParse(away.replaceAll('%', '')) ?? 0;
    return h + a == 0 ? 0.5 : h / (h + a);
  }
}

const _statLabels = <String, String>{
  'possestiontime': 'Possession',
  'shotstotal': 'Total shots',
  'shotsgoal': 'Shots on target',
  'shotsgoalmissed': 'Shots off target',
  'shotsgoalblocked': 'Blocked shots',
  'shotsgoalinsidebox': 'Shots inside box',
  'shotsgoaloutsidebox': 'Shots outside box',
  'corners': 'Corners',
  'fouls': 'Fouls',
  'offsides': 'Offsides',
  'yellowcards': 'Yellow cards',
  'redcards': 'Red cards',
  'saves': 'Saves',
  'passestotal': 'Passes',
  'passesaccurate': 'Accurate passes',
};

List<StatLine> parseStats(Object? raw) {
  final m = _map(raw);
  final h = _map(m['localteam']), a = _map(m['visitorteam']);
  final out = <StatLine>[];
  for (final e in _statLabels.entries) {
    var hv = _s(h[e.key]), av = _s(a[e.key]);
    if ((hv.isEmpty || hv == '%') && (av.isEmpty || av == '%')) continue;
    if (e.key == 'possestiontime') {
      hv = hv.endsWith('%') ? hv : '$hv%';
      av = av.endsWith('%') ? av : '$av%';
    }
    out.add(StatLine(e.value, hv.isEmpty ? '0' : hv, av.isEmpty ? '0' : av));
  }
  return out;
}

class TickerItem {
  final String minute;
  final String text;
  final bool important;
  const TickerItem(this.minute, this.text, {this.important = false});
}

class MatchDetail {
  final Game game;
  final List<MatchEvent> events;
  final Lineups lineups;
  final List<Substitution> substitutions;
  final List<StatLine> stats;
  final String venue;
  final String referee;
  final String homeCoach;
  final String awayCoach;
  final String round;
  final String season;
  final String homeForm; // e.g. WDDDW
  final String awayForm;
  final List<Game> homeRecent;
  final List<Game> awayRecent;
  final int h2hHomeWins;
  final int h2hAwayWins;
  final int h2hDraws;
  final bool hasH2H;
  final List<TickerItem> ticker;

  const MatchDetail({
    required this.game,
    this.events = const [],
    this.lineups = const Lineups(),
    this.substitutions = const [],
    this.stats = const [],
    this.venue = '',
    this.referee = '',
    this.homeCoach = '',
    this.awayCoach = '',
    this.round = '',
    this.season = '',
    this.homeForm = '',
    this.awayForm = '',
    this.homeRecent = const [],
    this.awayRecent = const [],
    this.h2hHomeWins = 0,
    this.h2hAwayWins = 0,
    this.h2hDraws = 0,
    this.hasH2H = false,
    this.ticker = const [],
  });

  MatchDetail withCommentary(Commentary c) => MatchDetail(
        game: game,
        events: c.events.isNotEmpty ? c.events : events,
        lineups: c.lineups.isEmpty ? lineups : c.lineups,
        substitutions: c.substitutions.isNotEmpty ? c.substitutions : substitutions,
        stats: c.stats.isNotEmpty ? c.stats : stats,
        venue: venue,
        referee: referee,
        homeCoach: homeCoach,
        awayCoach: awayCoach,
        round: round,
        season: season,
        homeForm: homeForm,
        awayForm: awayForm,
        homeRecent: homeRecent,
        awayRecent: awayRecent,
        h2hHomeWins: h2hHomeWins,
        h2hAwayWins: h2hAwayWins,
        h2hDraws: h2hDraws,
        hasH2H: hasH2H,
        ticker: c.ticker,
      );

  static MatchDetail? fromJson(Object? raw) {
    final m = _map(raw);
    final game = Game.fromPrimary(m);
    if (game == null) return null;
    final com = _map(m['commentaries']);
    final events = [for (final e in _maps(m['events'])) MatchEvent.fromJson(e)].whereType<MatchEvent>().toList()
      ..sort((a, b) => a.sortMinute.compareTo(b.sortMinute));
    final h2h = _map(m['stats']);
    final round = _s(m['stageRound']).isNotEmpty ? _s(m['stageRound']) : (_s(m['week']).isNotEmpty ? 'Matchday ${_s(m['week'])}' : '');
    return MatchDetail(
      game: game,
      events: events,
      lineups: parseLineups(com),
      substitutions: parseSubstitutions(com['substitutions']),
      stats: parseStats(com['stats']),
      venue: _s(m['venue']),
      referee: _s(m['referee']),
      homeCoach: _s(m['coachLocal']),
      awayCoach: _s(m['coachVisitor']),
      round: round,
      season: _s(m['season']),
      homeForm: _s(m['localteamshape']),
      awayForm: _s(m['visitorteamshape']),
      homeRecent: [for (final f in _maps(m['localteamshapefixtures'])) Game.fromPrimary(f)].whereType<Game>().toList(),
      awayRecent: [for (final f in _maps(m['visitorteamshapefixtures'])) Game.fromPrimary(f)].whereType<Game>().toList(),
      h2hHomeWins: _n(h2h['total_localteam_won']),
      h2hAwayWins: _n(h2h['total_visitorteam_won']),
      h2hDraws: _n(h2h['total_draws']),
      hasH2H: h2h.isNotEmpty,
    );
  }
}

Lineups parseLineups(Map<String, dynamic> com) {
  final teams = _map(com['teams']);
  final subs = _map(com['substitutes']);
  List<LineupPlayer> players(Object? v) => [for (final p in _maps(v)) LineupPlayer.fromJson(p)];
  return Lineups(
    home: players(teams['localteam']),
    away: players(teams['visitorteam']),
    homeBench: players(subs['localteam']),
    awayBench: players(subs['visitorteam']),
    homeFormation: _s(teams['localFormationTypeV3']).isNotEmpty ? _s(teams['localFormationTypeV3']) : _s(teams['localFormationType']),
    awayFormation:
        _s(teams['visitorFormationTypeV3']).isNotEmpty ? _s(teams['visitorFormationTypeV3']) : _s(teams['visitorFormationType']),
    homeColor: _s(com['localteamcolor']),
    awayColor: _s(com['visitorteamcolor']),
  );
}

List<Substitution> parseSubstitutions(Object? raw) {
  final m = _map(raw);
  final out = <Substitution>[];
  for (final (key, side) in [('localteam', Side.home), ('visitorteam', Side.away)]) {
    for (final s in _maps(m[key])) {
      out.add(Substitution(side, _s(s['minute']), _s(s['on']), _s(s['off']), _s(s['injury']).toLowerCase() == 'true'));
    }
  }
  out.sort((a, b) => _n(a.minute).compareTo(_n(b.minute)));
  return out;
}

class Commentary {
  final List<TickerItem> ticker;
  final List<MatchEvent> events;
  final Lineups lineups;
  final List<Substitution> substitutions;
  final List<StatLine> stats;
  const Commentary({this.ticker = const [], this.events = const [], this.lineups = const Lineups(), this.substitutions = const [], this.stats = const []});

  static Commentary fromJson(Object? raw) {
    final m = _map(raw);
    final ticker = <TickerItem>[];
    for (final t in _maps(m['liveticker'] ?? m['commentaries'])) {
      final text = [t['comment'], t['text'], t['description'], t['title']].map(_s).firstWhere((s) => s.isNotEmpty, orElse: () => '');
      if (text.isEmpty) continue;
      final imp = t['important'] ?? t['isImportant'] ?? t['goal'];
      ticker.add(TickerItem(_s(t['minute'] ?? t['min'] ?? t['time']), text, important: imp == true || imp == 1 || _s(imp) == 'True'));
    }
    final events = [for (final e in _maps(m['events'])) MatchEvent.fromJson(e)].whereType<MatchEvent>().toList()
      ..sort((a, b) => a.sortMinute.compareTo(b.sortMinute));
    return Commentary(
      ticker: ticker,
      events: events,
      lineups: parseLineups(m),
      substitutions: parseSubstitutions(m['substitutions']),
      stats: parseStats(m['stats']),
    );
  }
}

// ---------- tables ----------

class StandingRow {
  final int position;
  final String teamId;
  final String team;
  final int played, won, drawn, lost, goalsFor, goalsAgainst, points;
  final String goalDiff;
  final String form;
  final String zone; // e.g. "Promotion - Champions League"
  final String color; // zone colour, e.g. #57df6a
  const StandingRow({
    required this.position,
    required this.teamId,
    required this.team,
    this.played = 0,
    this.won = 0,
    this.drawn = 0,
    this.lost = 0,
    this.goalsFor = 0,
    this.goalsAgainst = 0,
    this.points = 0,
    this.goalDiff = '0',
    this.form = '',
    this.zone = '',
    this.color = '',
  });
}

class TableGroup {
  final String name;
  final List<StandingRow> rows;
  const TableGroup(this.name, this.rows);
}

class LeagueTable {
  final String name;
  final String country;
  final String season;
  final List<TableGroup> groups;
  const LeagueTable({this.name = '', this.country = '', this.season = '', this.groups = const []});
  bool get isEmpty => groups.every((g) => g.rows.isEmpty);

  static LeagueTable fromJson(Object? raw) {
    final m = _map(raw);
    final groups = <TableGroup>[];
    for (final g in _maps(m['groups'])) {
      final rows = <StandingRow>[];
      for (final t in _maps(g['teams'])) {
        final gd = _s(t['goalDifference']);
        rows.add(StandingRow(
          position: _n(t['position']),
          teamId: _s(t['id_gs']),
          team: _s(t['team']),
          played: _n(t['matchPoints']),
          won: _n(t['totalWon']),
          drawn: _n(t['totalDraw']),
          lost: _n(t['totalLost']),
          goalsFor: _n(t['totalGoalsFor']),
          goalsAgainst: _n(t['totalGoalsAgainst']),
          points: _n(t['points']),
          goalDiff: gd.isEmpty ? '0' : (gd.startsWith('-') || gd == '0' ? gd : '+$gd'),
          form: _s(t['recentForm']),
          zone: _s(t['description_v2']).isNotEmpty ? _s(t['description_v2']) : _s(t['description']),
          color: _s(t['color']),
        ));
      }
      rows.sort((a, b) => a.position.compareTo(b.position));
      if (rows.isNotEmpty) groups.add(TableGroup(_s(g['group']), rows));
    }
    return LeagueTable(name: _s(m['leaguename']), country: _s(m['filegroup']), season: _s(m['season']), groups: groups);
  }
}

// ---------- teams ----------

class SquadPlayer {
  final String id;
  final String name;
  final String number;
  final String age;
  final String position; // G, D, M, A/F
  final String nationality;
  final bool injured;
  final int goals;
  final int appearances;
  const SquadPlayer({required this.id, required this.name, this.number = '', this.age = '', this.position = '', this.nationality = '', this.injured = false, this.goals = 0, this.appearances = 0});

  String get group => switch (position.toUpperCase()) {
        'G' => 'Goalkeepers',
        'D' => 'Defenders',
        'M' => 'Midfielders',
        _ => 'Forwards',
      };
}

class Trophy {
  final String league;
  final String country;
  final String status;
  final int count;
  const Trophy(this.league, this.country, this.status, this.count);
}

class TeamInfo {
  final String id;
  final String name;
  final String country;
  final String venue;
  final String city;
  final String capacity;
  final String surface;
  final String founded;
  final String coach;
  final String website;
  final String about;
  final String form;
  final List<SquadPlayer> squad;
  final List<Game> fixtures;
  final List<(String, String)> sidelined; // name, reason
  final List<Trophy> trophies;
  final List<LeagueRef> leagues;

  const TeamInfo({
    required this.id,
    required this.name,
    this.country = '',
    this.venue = '',
    this.city = '',
    this.capacity = '',
    this.surface = '',
    this.founded = '',
    this.coach = '',
    this.website = '',
    this.about = '',
    this.form = '',
    this.squad = const [],
    this.fixtures = const [],
    this.sidelined = const [],
    this.trophies = const [],
    this.leagues = const [],
  });

  static TeamInfo? fromJson(Object? raw, String id) {
    final m = _map(raw);
    final name = _s(m['teamname']).isNotEmpty ? _s(m['teamname']) : _s(m['fullname']);
    if (name.isEmpty) return null;
    final fixtures = [for (final f in _maps(m['fixtures'])) Game.fromPrimary(f)].whereType<Game>().toList()
      ..sort((a, b) => (a.kickoff ?? DateTime(0)).compareTo(b.kickoff ?? DateTime(0)));
    final links = _map(m['social_links']);
    final site = _s(links['website']).isNotEmpty ? _s(links['website']) : _s(m['url']);
    return TeamInfo(
      id: _s(m['id_gs']).isNotEmpty ? _s(m['id_gs']) : id,
      name: name,
      country: _s(m['country']),
      venue: _s(m['venue']),
      city: _s(m['venuecity']).isNotEmpty ? _s(m['venuecity']) : _s(m['city']),
      capacity: _s(m['venuecapacity']),
      surface: _s(m['venuesurface']),
      founded: _s(m['founded']),
      coach: _s(m['coach']),
      website: site.startsWith('https://') ? site : '',
      about: _s(m['about']),
      form: _s(m['shape']),
      squad: [
        for (final p in _maps(m['squad']))
          SquadPlayer(
            id: _s(p['id']),
            name: _s(p['name']),
            number: _s(p['number']),
            age: _s(p['age']),
            position: _s(p['position']),
            nationality: _s(p['nationality']),
            injured: _s(p['injured']).toLowerCase() == 'true',
            goals: _n(p['goals']),
            appearances: _n(p['appearences']),
          ),
      ],
      fixtures: fixtures,
      sidelined: [for (final p in _maps(m['sidelined'])) (_s(p['name']), _s(p['description']))],
      trophies: [
        for (final t in _maps(m['trophies']))
          if (_s(t['status']).toLowerCase() == 'winner') Trophy(_s(t['league']), _s(t['country']), _s(t['status']), _n(t['count'])),
      ]..sort((a, b) => b.count.compareTo(a.count)),
      leagues: [
        for (final l in _maps(m['leagues']))
          if (_s(l['key']).isNotEmpty) LeagueRef(_s(l['key']), _s(l['league']), _s(l['country'])),
      ],
    );
  }
}

// ---------- players and news ----------

class TopPlayer {
  final int rank;
  final String id;
  final String name;
  final String position;
  final String team;
  final String teamId;
  final int marketValue; // euros
  final String nationality;
  final String age;
  const TopPlayer({required this.rank, required this.id, required this.name, this.position = '', this.team = '', this.teamId = '', this.marketValue = 0, this.nationality = '', this.age = ''});

  String get value {
    final v = marketValue;
    if (v >= 1000000) return '€${(v / 1000000).toStringAsFixed(v % 1000000 == 0 ? 0 : 1)}m';
    if (v >= 1000) return '€${(v / 1000).round()}k';
    return v == 0 ? '' : '€$v';
  }

  static List<TopPlayer> listFromJson(Object? raw) {
    final list = raw is List ? raw : (raw is Map ? (raw['players'] ?? raw['items'] ?? const []) : const []);
    final out = <TopPlayer>[];
    for (final p in _maps(list)) {
      final name = _s(p['name']);
      if (name.isEmpty) continue;
      out.add(TopPlayer(
        rank: _n(p['rank']),
        id: _s(p['id']),
        name: name,
        position: _s(p['position']),
        team: _s(p['team']),
        teamId: _s(p['teamid']),
        marketValue: _n(p['marketvalue']),
        nationality: _s(p['nationality']),
        age: _s(p['age']),
      ));
    }
    out.sort((a, b) => a.rank.compareTo(b.rank));
    return out;
  }
}

class NewsItem {
  final String title;
  final String description;
  final String image;
  final String link;
  final DateTime? time;
  final String source;
  const NewsItem({required this.title, this.description = '', this.image = '', required this.link, this.time, this.source = ''});

  static List<NewsItem> listFromJson(Object? raw) {
    final m = _map(raw);
    final source = _s(m['source']).isNotEmpty ? _s(m['source']) : _s(m['title']);
    final list = raw is List ? raw : m['items'];
    final out = <NewsItem>[];
    for (final n in _maps(list)) {
      final link = _s(n['link']).isNotEmpty ? _s(n['link']) : _s(n['url']);
      final title = _s(n['title']);
      if (title.isEmpty || !link.startsWith('http')) continue;
      final ts = _n(n['ts']);
      final img = _s(n['image']);
      out.add(NewsItem(
        title: title,
        description: _s(n['description']),
        image: img.startsWith('https://') ? img : '',
        link: link,
        time: ts > 0 ? DateTime.fromMillisecondsSinceEpoch(ts * 1000) : null,
        source: _s(n['source']).isNotEmpty ? _s(n['source']) : source,
      ));
    }
    out.sort((a, b) => (b.time ?? DateTime(0)).compareTo(a.time ?? DateTime(0)));
    return out;
  }
}

String two(int n) => n.toString().padLeft(2, '0');
String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

/// "Today", "Tomorrow", "Yesterday" or "Sat 3 Jan".
String dayLabel(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final a = DateTime(d.year, d.month, d.day), b = DateTime(n.year, n.month, n.day);
  final diff = a.difference(b).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}

/// "5 min ago", "3 h ago", "2 d ago".
String ago(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}
