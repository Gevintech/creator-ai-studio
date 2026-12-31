/// One match from the live-scores endpoint.
library;

enum GameState { pre, live, post }

class Game {
  final String id;
  final String league;
  final String home;
  final String away;
  final int homeScore;
  final int awayScore;
  final GameState state;
  final String clock;
  final String status;

  const Game({
    required this.id,
    required this.league,
    required this.home,
    required this.away,
    this.homeScore = 0,
    this.awayScore = 0,
    required this.state,
    this.clock = '',
    this.status = '',
  });

  static Game? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id == null || '$id'.isEmpty) return null;
    int n(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    String s(Object? v) => v == null ? '' : '$v';
    return Game(
      id: '$id',
      league: s(raw['league']),
      home: s(raw['home']),
      away: s(raw['away']),
      homeScore: n(raw['home_score']),
      awayScore: n(raw['away_score']),
      state: switch (raw['state']) {
        'in' => GameState.live,
        'post' => GameState.post,
        _ => GameState.pre,
      },
      clock: s(raw['clock']),
      status: s(raw['status']),
    );
  }

  bool get isLive => state == GameState.live;
  bool get hasScore => state != GameState.pre;
  bool involves(String team) => home == team || away == team;

  bool get _halfTime {
    final st = status.toLowerCase();
    return st == 'ht' || st.contains('half');
  }

  /// Short label for the left column: 67', HT, FT, or the kick-off text.
  String get label {
    switch (state) {
      case GameState.live:
        if (_halfTime) return 'HT';
        return clock.isNotEmpty ? clock : 'Live';
      case GameState.post:
        final st = status.trim();
        // Keep short finals like "AET" or "FT-Pens"; anything longer becomes FT.
        return st.isNotEmpty && st.length <= 7 ? st : 'FT';
      case GameState.pre:
        return status;
    }
  }

  Game copyWith({GameState? state, int? homeScore, int? awayScore, String? clock, String? status}) => Game(
        id: id,
        league: league,
        home: home,
        away: away,
        homeScore: homeScore ?? this.homeScore,
        awayScore: awayScore ?? this.awayScore,
        state: state ?? this.state,
        clock: clock ?? this.clock,
        status: status ?? this.status,
      );
}

String two(int n) => n.toString().padLeft(2, '0');
String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
