import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'matches_screen.dart';
import 'shell.dart';

/// Followed teams and their games in the current feed.
class FollowingScreen extends StatelessWidget {
  const FollowingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final teams = s.followedTeams.toList()..sort();
    final games = s.scores.games.where((g) => s.follows(g.home) || s.follows(g.away)).toList();
    return SafeArea(
      bottom: false,
      child: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 14),
          child: Text('Following', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        ),
        if (teams.isEmpty)
          MessageView(
            icon: Icons.star_outline_rounded,
            title: 'Follow your teams',
            body: 'Open any match and tap Follow. Their games will show here and at the top of Matches.',
            action: 'Browse matches',
            onAction: () => s.setTab(0),
          )
        else ...[
          _label('Teams'),
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final t in teams)
                  GestureDetector(
                    onLongPress: () {
                      s.toggleTeam(t);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('Unfollowed $t'),
                        action: SnackBarAction(label: 'Undo', textColor: C.light ? C.lime : C.accent, onPressed: () => s.toggleTeam(t)),
                      ));
                    },
                    child: Container(
                      width: 84,
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        TeamBadge(name: t, size: 40),
                        const SizedBox(height: 6),
                        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text('Long-press a team to unfollow', style: TextStyle(fontSize: 11, color: C.muted)),
          ),
          _label('Their games now'),
          if (games.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text('Your teams are not in the live feed right now.', style: TextStyle(color: C.muted)),
            ),
          for (final g in games)
            GameCard(key: ValueKey(g.id), game: g, favorite: true, delayed: s.scores.delayed, onTap: () => openGame(context, g)),
        ],
        const SizedBox(height: navClearance),
      ]),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted2)),
      );
}
