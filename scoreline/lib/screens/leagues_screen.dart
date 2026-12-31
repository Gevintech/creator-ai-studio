import 'package:flutter/material.dart';

import '../models.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'league_screen.dart';
import 'shell.dart';
import 'team_screen.dart';

/// Competitions (tables) and the most valuable players.
class LeaguesScreen extends StatefulWidget {
  const LeaguesScreen({super.key});
  @override
  State<LeaguesScreen> createState() => _LeaguesScreenState();
}

class _LeaguesScreenState extends State<LeaguesScreen> {
  bool _players = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final playersOn = s.settings.playersEnabled;
    final showPlayers = playersOn && _players;
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Text('Leagues', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        ),
        if (playersOn)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(children: [
              PillButton(label: 'Competitions', selected: !_players, onTap: () => setState(() => _players = false)),
              const SizedBox(width: 8),
              PillButton(label: 'Top players', selected: _players, onTap: () => setState(() => _players = true)),
            ]),
          ),
        Expanded(child: showPlayers ? const _TopPlayers() : const _Competitions()),
      ]),
    );
  }
}

class _Competitions extends StatelessWidget {
  const _Competitions();
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final live = <String, int>{};
    for (final g in s.scores.games) {
      if (g.isLive && g.leagueKey.isNotEmpty) live[g.leagueKey] = (live[g.leagueKey] ?? 0) + 1;
    }
    final leagues = s.settings.leagues;
    return ListView(padding: const EdgeInsets.only(bottom: navClearance), children: [
      for (var i = 0; i < leagues.length; i++) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Material(
            color: C.card,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => openLeague(context, leagues[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.emoji_events_rounded, color: C.accent, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(leagues[i].name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      if (leagues[i].country.isNotEmpty)
                        Text(leagues[i].country, style: TextStyle(color: C.muted, fontSize: 12.5)),
                    ]),
                  ),
                  if ((live[leagues[i].key] ?? 0) > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(color: C.live.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const LiveDot(size: 6),
                        const SizedBox(width: 6),
                        Text('${live[leagues[i].key]} live', style: const TextStyle(color: C.live, fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  Icon(Icons.chevron_right_rounded, color: C.muted),
                ]),
              ),
            ),
          ),
        ),
        if (i == 3) const BannerSlot(),
      ],
    ]);
  }
}

class _TopPlayers extends StatefulWidget {
  const _TopPlayers();
  @override
  State<_TopPlayers> createState() => _TopPlayersState();
}

class _TopPlayersState extends State<_TopPlayers> {
  late Future<List<TopPlayer>> _future = AppScope.read(context).api.players();
  String _query = '';
  int _limit = 100;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<TopPlayer>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ListView(children: [
            ErrorRetry(error: snap.error!, onRetry: () => setState(() => _future = AppScope.read(context).api.players())),
          ]);
        }
        final all = snap.data;
        if (all == null) return const LoadingView();
        final q = _query.toLowerCase();
        final list = q.isEmpty
            ? all
            : all.where((p) => p.name.toLowerCase().contains(q) || p.team.toLowerCase().contains(q) || p.nationality.toLowerCase().contains(q)).toList();
        final shown = list.take(_limit).toList();
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: navClearance),
          itemCount: shown.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  onChanged: (v) => setState(() {
                    _query = v.trim();
                    _limit = 100;
                  }),
                  decoration: InputDecoration(
                    hintText: 'Search players, clubs or countries',
                    hintStyle: TextStyle(color: C.muted),
                    prefixIcon: Icon(Icons.search_rounded, color: C.muted),
                    filled: true,
                    fillColor: C.card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  ),
                ),
              );
            }
            if (i == shown.length + 1) {
              return list.length > _limit
                  ? Center(
                      child: TextButton(
                        onPressed: () => setState(() => _limit += 100),
                        child: Text('Show more', style: TextStyle(color: C.accent, fontWeight: FontWeight.w700)),
                      ),
                    )
                  : (shown.isEmpty ? const MessageView(icon: Icons.person_search_rounded, title: 'No players found') : const SizedBox());
            }
            final p = shown[i - 1];
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              onTap: p.teamId.isEmpty ? null : () => openTeam(context, p.teamId, p.team),
              leading: SizedBox(
                width: 36,
                child: Text('${p.rank}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: p.rank <= 3 ? C.accent : C.muted2)),
              ),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
              subtitle: Text([p.team, p.position, p.nationality].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted, fontSize: 12.5)),
              trailing: Text(p.value, style: TextStyle(fontWeight: FontWeight.w800, color: C.accent)),
            );
          },
        );
      },
    );
  }
}
