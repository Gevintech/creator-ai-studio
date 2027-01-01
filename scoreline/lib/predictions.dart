/// Score predictions: a free game kept on the phone. Exact score 3 points, right
/// result (win/draw/loss) 1 point; a rewarded video doubles one prediction.
class Prediction {
  final String id;
  final String home;
  final String away;
  final String league;
  final DateTime? kickoff;
  final int h;
  final int a;
  final bool doubled;
  final int? finalH;
  final int? finalA;

  const Prediction({
    required this.id,
    required this.home,
    required this.away,
    this.league = '',
    this.kickoff,
    required this.h,
    required this.a,
    this.doubled = false,
    this.finalH,
    this.finalA,
  });

  bool get settled => finalH != null && finalA != null;

  int get points => settled ? score(h, a, finalH!, finalA!) * (doubled ? 2 : 1) : 0;

  bool get exact => settled && h == finalH && a == finalA;

  static int score(int ph, int pa, int fh, int fa) {
    if (ph == fh && pa == fa) return 3;
    return (ph - pa).sign == (fh - fa).sign ? 1 : 0;
  }

  Prediction copyWith({int? h, int? a, bool? doubled, int? finalH, int? finalA}) => Prediction(
        id: id,
        home: home,
        away: away,
        league: league,
        kickoff: kickoff,
        h: h ?? this.h,
        a: a ?? this.a,
        doubled: doubled ?? this.doubled,
        finalH: finalH ?? this.finalH,
        finalA: finalA ?? this.finalA,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'home': home,
        'away': away,
        'league': league,
        if (kickoff != null) 'k': kickoff!.toIso8601String(),
        'h': h,
        'a': a,
        if (doubled) 'x2': true,
        if (finalH != null) 'fh': finalH,
        if (finalA != null) 'fa': finalA,
      };

  static Prediction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) return null;
    int? n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    return Prediction(
      id: id,
      home: '${raw['home'] ?? ''}',
      away: '${raw['away'] ?? ''}',
      league: '${raw['league'] ?? ''}',
      kickoff: DateTime.tryParse('${raw['k'] ?? ''}'),
      h: (n(raw['h']) ?? 0).clamp(0, 20),
      a: (n(raw['a']) ?? 0).clamp(0, 20),
      doubled: raw['x2'] == true,
      finalH: n(raw['fh']),
      finalA: n(raw['fa']),
    );
  }
}

/// Titles that grow with a fan's points.
String rankFor(int points) => switch (points) {
      >= 300 => 'Legend',
      >= 150 => 'Expert',
      >= 60 => 'Pundit',
      >= 20 => 'Fan',
      _ => 'Rookie',
    };

/// Points needed for the next title, or null at the top.
int? nextRankAt(int points) => [20, 60, 150, 300].where((p) => p > points).firstOrNull;
