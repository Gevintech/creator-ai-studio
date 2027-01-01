import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/fixtures.dart';
import '../services/logos.dart';
import '../services/scores.dart' show sameTeam;
import '../models.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'match_screen.dart';
import 'team_screen.dart';

void openLeague(BuildContext context, LeagueRef l) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LeagueScreen(league: l)));

/// A competition: standings plus today's matches in it.
class LeagueScreen extends StatefulWidget {
  const LeagueScreen({super.key, required this.league});
  final LeagueRef league;
  @override
  State<LeagueScreen> createState() => _LeagueScreenState();
}

/// One competition: Overview (live, next games, results, top of the table, season
/// stats, star players), Table, Fixtures with kick-off times, Results and Players.
class _LeagueScreenState extends State<LeagueScreen> {
  late final Future<LeagueTable> _table = AppScope.read(context).api.table(widget.league.key);
  late final Future<List<TopPlayer>> _players = AppScope.read(context).api.players();

  LeagueRef get league => widget.league;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // Live and today's games from the feeds, plus the schedule (kick-off times) from our worker.
    final live = s.scores.games.where((g) => g.leagueKey == league.key).toList();
    final all = Fixtures.mergeDay(live, s.fixtures.forLeague(league.key));
    final upcoming = all.where((g) => g.state == GameState.pre).toList()
      ..sort((a, b) => (a.kickoff ?? DateTime(2100)).compareTo(b.kickoff ?? DateTime(2100)));
    final results = all.where((g) => g.state == GameState.post).toList()
      ..sort((a, b) => (b.kickoff ?? DateTime(1900)).compareTo(a.kickoff ?? DateTime(1900)));
    final liveNow = all.where((g) => g.isLive).toList();
    final badge = s.fixtures.leagueBadges[league.key];
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: detailBar(context, league.name, bottom: const PillTabBar(tabs: ['Overview', 'Table', 'Fixtures', 'Results', 'Players'])),
        body: TabBarView(children: [
          _overview(s, badge, liveNow, upcoming, results),
          LeagueTableView(leagueKey: league.key),
          _gameList(s, upcoming, empty: 'No upcoming fixtures yet', emptyBody: 'Fixtures appear here with their kick-off times.'),
          _gameList(s, results, empty: 'No results yet', emptyBody: 'Final scores of recent games appear here.'),
          _playersList(s),
        ]),
      ),
    );
  }

  Widget _card(AppState s, Game g) => GameCard(
        game: g,
        delayed: s.scores.delayed,
        favorite: s.followsGame(g),
        alert: s.hasMatchAlert(g.id),
        onTap: () => openGame(context, g),
      );

  Widget _dayHeader(DateTime d) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
        child: Text(dayLabel(d).toUpperCase(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.muted, letterSpacing: 0.6)),
      );

  /// Games with a day header whenever the date changes.
  List<Widget> _byDay(AppState s, List<Game> games) => [
        for (var i = 0; i < games.length; i++) ...[
          if (games[i].kickoff != null && (i == 0 || games[i - 1].kickoff == null || dayLabel(games[i - 1].kickoff!) != dayLabel(games[i].kickoff!)))
            _dayHeader(games[i].kickoff!),
          _card(s, games[i]),
        ],
      ];

  Widget _gameList(AppState s, List<Game> games, {required String empty, required String emptyBody}) => ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 40),
        children: games.isEmpty
            ? [MessageView(icon: Icons.event_rounded, title: empty, body: emptyBody)]
            : [..._byDay(s, games), const BannerSlot()],
      );

  Widget _seeAll(String label, int tab) => Builder(
        builder: (context) => TextButton(
          onPressed: () => DefaultTabController.of(context).animateTo(tab),
          child: Text(label, style: TextStyle(color: C.accent, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ),
      );

  Widget _overview(AppState s, String? badge, List<Game> liveNow, List<Game> upcoming, List<Game> results) {
    return FutureBuilder<LeagueTable>(
      future: _table,
      builder: (context, snap) {
        final t = snap.data;
        final rows = t == null || t.groups.isEmpty ? const <StandingRow>[] : t.groups.first.rows;
        return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
          _leagueHeader(badge, t, rows),
          if (liveNow.isNotEmpty) ...[
            const LeagueHeader(label: 'Live now', icon: Icons.sensors_rounded),
            for (final g in liveNow) _card(s, g),
          ],
          if (upcoming.isNotEmpty) ...[
            Row(children: [
              const Expanded(child: LeagueHeader(label: 'Next matches', icon: Icons.event_rounded)),
              Padding(padding: const EdgeInsets.only(right: 8, top: 8), child: _seeAll('All fixtures', 2)),
            ]),
            ..._byDay(s, upcoming.take(5).toList()),
          ],
          if (results.isNotEmpty) ...[
            Row(children: [
              const Expanded(child: LeagueHeader(label: 'Latest results', icon: Icons.sports_score_rounded)),
              Padding(padding: const EdgeInsets.only(right: 8, top: 8), child: _seeAll('All results', 3)),
            ]),
            for (final g in results.take(4)) _card(s, g),
          ],
          if (rows.isNotEmpty) ...[
            SectionCard(
              title: 'Top of the table',
              trailing: _seeAll('Full table', 1),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(children: [for (final r in rows.take(5)) _miniRow(r)]),
            ),
            const BannerSlot(),
            _seasonStats(rows),
          ] else if (snap.connectionState == ConnectionState.waiting)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
          _starPlayers(s, rows),
        ]);
      },
    );
  }

  Widget _leagueHeader(String? badge, LeagueTable? t, List<StandingRow> rows) {
    final played = rows.fold<int>(0, (a, r) => a + r.played) ~/ 2;
    final goals = rows.fold<int>(0, (a, r) => a + r.goalsFor);
    final facts = [
      if (t != null && t.season.isNotEmpty) 'Season ${t.season}',
      if (rows.isNotEmpty) '${rows.length} teams',
      if (played > 0) '$played games played',
      if (played > 0) '${(goals / played).toStringAsFixed(2)} goals a game',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line)),
        child: Row(children: [
          Container(
            width: 58,
            height: 58,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(16)),
            child: badge != null && Logos.enabled
                ? CachedNetworkImage(
                    imageUrl: Logos.sized(badge, 60),
                    memCacheWidth: 180,
                    errorWidget: (_, _, _) => Icon(Icons.emoji_events_rounded, color: C.accent, size: 30),
                    placeholder: (_, _) => Icon(Icons.emoji_events_rounded, color: C.accent, size: 30),
                  )
                : Icon(Icons.emoji_events_rounded, color: C.accent, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(league.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
              if (league.country.isNotEmpty) Text(league.country, style: TextStyle(color: C.muted2, fontWeight: FontWeight.w600)),
              if (facts.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(facts.join(' · '), style: TextStyle(color: C.muted, fontSize: 12)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _miniRow(StandingRow r) => InkWell(
        onTap: r.teamId.isEmpty ? null : () => openTeam(context, r.teamId, r.team),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          child: Row(children: [
            SizedBox(width: 22, child: Text('${r.position}', style: TextStyle(fontWeight: FontWeight.w800, color: C.muted2))),
            TeamBadge(name: r.team, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(r.team, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
            if (r.form.isNotEmpty) ...[FormDots(form: r.form), const SizedBox(width: 10)],
            SizedBox(width: 30, child: Text('${r.points}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
        ),
      );

  /// Records worked out from the table.
  Widget _seasonStats(List<StandingRow> rows) {
    if (rows.isEmpty) return const SizedBox();
    StandingRow best(int Function(StandingRow) f) => rows.reduce((a, b) => f(b) > f(a) ? b : a);
    int wins(String form) => form.toUpperCase().split('').where((c) => c == 'W').length;
    final withGames = rows.where((r) => r.played > 0).toList();
    if (withGames.isEmpty) return const SizedBox();
    final attack = best((r) => r.goalsFor);
    final defence = withGames.reduce((a, b) => b.goalsAgainst < a.goalsAgainst ? b : a);
    final mostWins = best((r) => r.won);
    final form = best((r) => wins(r.form));
    final unbeaten = withGames.reduce((a, b) => b.lost < a.lost ? b : a);
    Widget stat(IconData icon, String label, StandingRow r, String value) => InkWell(
          onTap: r.teamId.isEmpty ? null : () => openTeam(context, r.teamId, r.team),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Icon(icon, size: 18, color: C.accent),
              const SizedBox(width: 10),
              TeamBadge(name: r.team, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(color: C.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  Text(r.team, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
              const SizedBox(width: 8),
              Text(value, style: TextStyle(fontWeight: FontWeight.w900, color: C.accent)),
            ]),
          ),
        );
    return SectionCard(
      title: 'Season stats',
      child: Column(children: [
        stat(Icons.emoji_events_rounded, 'Leader', rows.first, '${rows.first.points} pts'),
        stat(Icons.sports_soccer_rounded, 'Best attack', attack, '${attack.goalsFor} goals'),
        stat(Icons.shield_rounded, 'Best defence', defence, '${defence.goalsAgainst} conceded'),
        stat(Icons.military_tech_rounded, 'Most wins', mostWins, '${mostWins.won} wins'),
        stat(Icons.trending_up_rounded, 'In form', form, form.form.isEmpty ? '' : form.form.toUpperCase()),
        stat(Icons.verified_rounded, 'Fewest defeats', unbeaten, '${unbeaten.lost} lost'),
      ]),
    );
  }

  /// Most valuable players of this competition's clubs (from the players list).
  List<TopPlayer> _leaguePlayers(List<TopPlayer> all, List<StandingRow> rows) {
    if (rows.isEmpty) return const [];
    final ids = {for (final r in rows) if (r.teamId.isNotEmpty) r.teamId};
    return all.where((p) => (p.teamId.isNotEmpty && ids.contains(p.teamId)) || rows.any((r) => sameTeam(r.team, p.team))).toList();
  }

  Widget _playerTile(TopPlayer p, int i) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        onTap: p.teamId.isEmpty ? null : () => openTeam(context, p.teamId, p.team),
        leading: SizedBox(
          width: 30,
          child: Text('$i', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: i <= 3 ? C.accent : C.muted2)),
        ),
        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
        subtitle: Row(children: [
          TeamBadge(name: p.team, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text([p.team, p.position, p.nationality].where((e) => e.isNotEmpty).join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 12.5)),
          ),
        ]),
        trailing: Text(p.value, style: TextStyle(fontWeight: FontWeight.w800, color: C.accent)),
      );

  Widget _starPlayers(AppState s, List<StandingRow> rows) => FutureBuilder<List<TopPlayer>>(
        future: _players,
        builder: (context, snap) {
          final list = _leaguePlayers(snap.data ?? const [], rows);
          if (list.isEmpty) return const SizedBox();
          return SectionCard(
            title: 'Star players',
            trailing: _seeAll('All players', 4),
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 6),
            child: Column(children: [for (var i = 0; i < list.length && i < 5; i++) _playerTile(list[i], i + 1)]),
          );
        },
      );

  Widget _playersList(AppState s) => FutureBuilder<LeagueTable>(
        future: _table,
        builder: (context, t) => FutureBuilder<List<TopPlayer>>(
          future: _players,
          builder: (context, snap) {
            if (snap.data == null || t.data == null) {
              return snap.hasError || t.hasError
                  ? ListView(children: const [MessageView(icon: Icons.cloud_off_rounded, title: "Couldn't load players")])
                  : const LoadingView();
            }
            final rows = t.data!.groups.isEmpty ? const <StandingRow>[] : t.data!.groups.first.rows;
            final list = _leaguePlayers(snap.data!, rows);
            if (list.isEmpty) {
              return ListView(children: const [
                MessageView(icon: Icons.person_search_rounded, title: 'No players listed', body: 'Star players of this competition appear here.'),
              ]);
            }
            return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
                child: Text('Most valuable players', style: TextStyle(color: C.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              for (var i = 0; i < list.length; i++) _playerTile(list[i], i + 1),
            ]);
          },
        ),
      );
}

/// Standings for one competition, loaded from the main API.
class LeagueTableView extends StatefulWidget {
  const LeagueTableView({super.key, required this.leagueKey, this.highlight = const {}, this.padding = const EdgeInsets.only(top: 8, bottom: 40)});
  final String leagueKey;
  final Set<String> highlight;
  final EdgeInsets padding;
  @override
  State<LeagueTableView> createState() => _LeagueTableViewState();
}

class _LeagueTableViewState extends State<LeagueTableView> {
  late Future<LeagueTable> _future = AppScope.read(context).api.table(widget.leagueKey);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return FutureBuilder<LeagueTable>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ListView(children: [
            ErrorRetry(error: snap.error!, onRetry: () => setState(() => _future = s.api.table(widget.leagueKey))),
          ]);
        }
        final t = snap.data;
        if (t == null) return const LoadingView();
        if (t.isEmpty) {
          return ListView(children: const [
            MessageView(icon: Icons.table_rows_rounded, title: 'No table yet', body: 'Standings appear once the season starts.'),
          ]);
        }
        final zones = <String, Color>{};
        for (final g in t.groups) {
          for (final r in g.rows) {
            if (r.zone.isNotEmpty && r.color.isNotEmpty) zones[r.zone] = _zoneColor(r.color);
          }
        }
        return ListView(padding: widget.padding, children: [
          if (t.season.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text('${t.country.isNotEmpty ? '${t.country} · ' : ''}Season ${t.season}',
                  style: TextStyle(color: C.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          for (final g in t.groups)
            SectionCard(
              title: t.groups.length > 1 ? g.name : null,
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
              child: _Table(group: g, highlight: widget.highlight, followed: (r) => s.followsTeam(r.teamId, r.team)),
            ),
          if (zones.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
              child: Wrap(spacing: 14, runSpacing: 6, children: [
                for (final z in zones.entries)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: z.value, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 6),
                    Text(z.key, style: TextStyle(fontSize: 11.5, color: C.muted2)),
                  ]),
              ]),
            ),
          const BannerSlot(),
        ]);
      },
    );
  }
}

Color _zoneColor(String hex) {
  final h = hex.replaceAll('#', '');
  final v = int.tryParse(h, radix: 16);
  return v == null || h.length != 6 ? C.bar : Color(0xFF000000 | v);
}

class _Table extends StatelessWidget {
  const _Table({required this.group, required this.highlight, required this.followed});
  final TableGroup group;
  final Set<String> highlight;
  final bool Function(StandingRow) followed;

  @override
  Widget build(BuildContext context) {
    TextStyle head = TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.muted);
    Widget num(String v, {bool bold = false, double w = 22, Color? color}) => SizedBox(
          width: w,
          child: Text(v,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                  color: color ?? (bold ? C.text : C.muted2),
                  fontFeatures: const [FontFeature.tabularFigures()])),
        );
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
        child: Row(children: [
          SizedBox(width: 30, child: Text('#', style: head)),
          Expanded(child: Text('Team', style: head)),
          for (final h in ['P', 'W', 'D', 'L']) SizedBox(width: 22, child: Text(h, textAlign: TextAlign.center, style: head)),
          SizedBox(width: 30, child: Text('GD', textAlign: TextAlign.center, style: head)),
          SizedBox(width: 30, child: Text('Pts', textAlign: TextAlign.center, style: head)),
        ]),
      ),
      for (final r in group.rows)
        Material(
          color: highlight.contains(r.teamId) ? C.selected : (followed(r) ? C.card2 : Colors.transparent),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: r.teamId.isEmpty ? null : () => openTeam(context, r.teamId, r.team),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(children: [
                SizedBox(
                  width: 30,
                  child: Row(children: [
                    Container(
                      width: 3,
                      height: 16,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        color: r.color.isEmpty ? Colors.transparent : _zoneColor(r.color),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Flexible(child: Text('${r.position}', maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                  ]),
                ),
                Expanded(
                  child: Row(children: [
                    TeamBadge(name: r.team, size: 18),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(r.team, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                    if (followed(r)) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.star_rounded, size: 13, color: C.accent)),
                  ]),
                ),
                num('${r.played}'),
                num('${r.won}'),
                num('${r.drawn}'),
                num('${r.lost}'),
                num(r.goalDiff, w: 30),
                num('${r.points}', bold: true, w: 30),
              ]),
            ),
          ),
        ),
    ]);
  }
}
