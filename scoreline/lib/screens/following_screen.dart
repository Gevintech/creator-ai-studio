import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'matches_screen.dart';
import 'shell.dart';

/// Followed teams with today's games, and matches with kick-off reminders.
class FollowingScreen extends StatefulWidget {
  const FollowingScreen({super.key});
  @override
  State<FollowingScreen> createState() => _FollowingScreenState();
}

class _FollowingScreenState extends State<FollowingScreen> {
  Future<List<LeagueGroup>>? _today;
  int _teamsKey = -1;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // Load today's games once the tab is opened, and again when teams change.
    if (s.tab == 2 && s.followedTeams.isNotEmpty && (_today == null || _teamsKey != s.followedTeams.length)) {
      _teamsKey = s.followedTeams.length;
      _today = FootballApi.instance.matches(DateTime.now());
    }
    final reminders = s.reminders.values.toList()..sort((a, b) => a.kickoff.compareTo(b.kickoff));
    final empty = s.followedTeams.isEmpty && reminders.isEmpty;

    return SafeArea(
      bottom: false,
      child: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 14),
          child: Text('Following', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        ),
        if (empty)
          MessageView(
            icon: Icons.star_outline_rounded,
            title: 'Follow your teams',
            body: 'Open any match and tap the star to follow a team or get a reminder before kick-off.',
            action: 'Browse matches',
            onAction: () => s.setTab(0),
          ),
        if (s.followedTeams.isNotEmpty) ...[
          _label('Teams'),
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final t in s.followedTeams.values)
                  GestureDetector(
                    onLongPress: () => _unfollow(s, t),
                    child: Container(
                      width: 84,
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Crest(url: t.logo, name: t.name, size: 40),
                        const SizedBox(height: 6),
                        Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text('Long-press a team to unfollow', style: TextStyle(fontSize: 11, color: C.muted)),
          ),
          _label('Today'),
          FutureBuilder<List<LeagueGroup>>(
            future: _today,
            builder: (_, snap) {
              if (snap.hasError) {
                final e = snap.error;
                return MessageView(icon: Icons.wifi_off_rounded, title: "Couldn't load today's games", body: e is ApiException ? e.friendly : null);
              }
              if (!snap.hasData) return const LoadingView();
              final list = [
                for (final g in snap.data!)
                  for (final m in g.matches)
                    if (s.follows(m.home.id) || s.follows(m.away.id)) m,
              ];
              if (list.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text('Your teams have no games today.', style: TextStyle(color: C.muted)),
                );
              }
              return Column(children: [
                for (final m in list) MatchCard(match: m, favorite: true, onTap: () => openMatch(context, m)),
              ]);
            },
          ),
        ],
        if (reminders.isNotEmpty) ...[
          _label('Kick-off reminders'),
          for (final r in reminders)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
              child: ListTile(
                leading: const Icon(Icons.alarm_rounded, color: C.lime),
                title: Text('${r.home} vs ${r.away}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${_day(r.kickoff)} · ${hhmm(r.kickoff)} · ${r.league}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: 12)),
                trailing: IconButton(
                  tooltip: 'Remove reminder',
                  icon: const Icon(Icons.close_rounded, color: C.muted),
                  onPressed: () => s.toggleReminder(Match(
                    id: r.matchId,
                    kickoff: r.kickoff,
                    short: 'NS',
                    state: MatchState.upcoming,
                    league: League(id: 0, name: r.league),
                    home: Team(id: 0, name: r.home),
                    away: Team(id: 0, name: r.away),
                  )),
                ),
              ),
            ),
        ],
        const SizedBox(height: navClearance),
      ]),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted2)),
      );

  String _day(DateTime d) {
    final today = dayOf(DateTime.now());
    final diff = dayOf(d).difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    return '${two(d.day)}/${two(d.month)}';
  }

  void _unfollow(AppState s, Team t) {
    s.toggleTeam(t);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Unfollowed ${t.name}'),
      action: SnackBarAction(label: 'Undo', textColor: C.lime, onPressed: () => s.toggleTeam(t)),
    ));
  }
}
