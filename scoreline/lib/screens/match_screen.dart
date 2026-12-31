import 'package:flutter/material.dart';

import '../models.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// One game, updated live from the same poller as the list.
class MatchScreen extends StatelessWidget {
  const MatchScreen({super.key, required this.gameId, required this.initial});
  final String gameId;
  final Game initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = s.scores.byId(gameId) ?? initial;
    final delayed = s.scores.delayed;
    final gone = s.scores.byId(gameId) == null && !s.scores.loading;
    Widget side(String team) => Column(children: [
          TeamBadge(name: team, size: 64),
          const SizedBox(height: 8),
          Text(team, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ]);
    Widget follow(String team) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: OutlinedButton.icon(
              onPressed: () => s.toggleTeam(team),
              style: OutlinedButton.styleFrom(
                foregroundColor: s.follows(team) ? C.bg : C.text,
                backgroundColor: s.follows(team) ? C.lime : C.card,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: Icon(s.follows(team) ? Icons.star_rounded : Icons.star_outline_rounded, size: 18),
              label: Text(s.follows(team) ? 'Following' : 'Follow', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.only(bottom: 30), children: [
          Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const RadialGradient(
                center: Alignment.topCenter,
                radius: 1.3,
                colors: [Color(0xFF1F3D17), Color(0xFF0F1A12), C.bg],
                stops: [0, 0.55, 1],
              ),
            ),
            child: Column(children: [
              Row(children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.muted2),
                  tooltip: 'Back',
                ),
                Expanded(
                  child: Text(g.league, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: C.muted2)),
                ),
                const SizedBox(width: 48),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: side(g.home)),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(children: [
                    FittedBox(
                      child: Text(
                        g.hasScore ? '${g.homeScore} – ${g.awayScore}' : 'vs',
                        style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, letterSpacing: -1.5, height: 1.1),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _StatusPill(game: g, delayed: delayed),
                  ]),
                ),
                Expanded(child: side(g.away)),
              ]),
              if (g.state == GameState.pre && g.status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(g.status, textAlign: TextAlign.center, style: const TextStyle(color: C.muted2, fontSize: 13)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Row(children: [follow(g.home), follow(g.away)]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Text(
              gone
                  ? 'This match is no longer in the live feed. Showing the last score we had.'
                  : switch (g.state) {
                      GameState.live => delayed
                          ? 'Scores may be delayed. We keep retrying automatically.'
                          : 'Updates automatically every ${s.scores.interval.inSeconds} seconds.',
                      GameState.post => 'Final score.',
                      GameState.pre => 'The score appears here once the match kicks off.',
                    },
              textAlign: TextAlign.center,
              style: const TextStyle(color: C.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          const BannerSlot(),
        ]),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.game, required this.delayed});
  final Game game;
  final bool delayed;
  @override
  Widget build(BuildContext context) {
    final g = game;
    if (g.isLive) {
      final c = delayed ? C.amber : C.lime;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (!delayed) ...[const LiveDot(color: C.bg, size: 6), const SizedBox(width: 6)],
          Text('${delayed ? 'DELAYED' : 'LIVE'} ${g.label}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: C.bg)),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(20)),
      child: Text(
        g.state == GameState.post ? (g.label == 'FT' ? 'Full time' : g.label) : 'Not started',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.muted2),
      ),
    );
  }
}

