import 'package:flutter/material.dart';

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
class LeagueScreen extends StatelessWidget {
  const LeagueScreen({super.key, required this.league});
  final LeagueRef league;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final games = s.scores.games.where((g) => g.leagueKey == league.key).toList();
    return DefaultTabController(
      length: games.isEmpty ? 1 : 2,
      child: Scaffold(
        appBar: detailBar(context, league.name, bottom: games.isEmpty ? null : const PillTabBar(tabs: ['Table', 'Matches'])),
        body: games.isEmpty
            ? LeagueTableView(leagueKey: league.key)
            : TabBarView(children: [
                LeagueTableView(leagueKey: league.key),
                ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
                  for (final g in games)
                    GameCard(
                      game: g,
                      delayed: s.scores.delayed,
                      favorite: s.followsGame(g),
                      alert: s.hasMatchAlert(g.id),
                      onTap: () => openGame(context, g),
                    ),
                ]),
              ]),
      ),
    );
  }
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
