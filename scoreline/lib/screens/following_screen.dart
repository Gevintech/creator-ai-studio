import 'package:flutter/material.dart';

import '../models.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'alerts.dart';
import 'match_screen.dart';
import 'notifications_screen.dart';
import 'shell.dart';
import 'team_screen.dart';

/// Followed teams, their games today and matches with alerts on.
class FollowingScreen extends StatelessWidget {
  const FollowingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final teams = s.followedTeams;
    final games = s.scores.games.where((g) => s.followsGame(g) || s.hasMatchAlert(g.id)).toList()
      ..sort((a, b) => a.state.index == b.state.index ? 0 : (a.isLive ? -1 : (b.isLive ? 1 : a.state.index - b.state.index)));
    final alertsOn = s.settings.alertsEnabled;
    return SafeArea(
      bottom: false,
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
          child: Row(children: [
            const Expanded(child: Text('Following', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8))),
            if (alertsOn)
              SquareIcon(
                icon: Icons.notifications_rounded,
                tooltip: 'Notification settings',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              ),
          ]),
        ),
        if (alertsOn && teams.isNotEmpty && !s.pushAllowed) _PermissionBanner(),
        if (teams.isEmpty)
          MessageView(
            icon: Icons.star_outline_rounded,
            title: 'Follow your teams',
            body: 'Open any match or table and tap Follow. You get goal alerts, and their games show first on Matches.',
            action: 'Browse matches',
            onAction: () => s.setTab(0),
          )
        else ...[
          const LeagueHeader(label: 'Teams', icon: Icons.star_rounded),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: teams.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final t = teams[i];
                return Material(
                  color: C.card,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: t.id.isEmpty ? null : () => openTeam(context, t.id, t.name),
                    onLongPress: () => toggleFollow(context, t.id, t.name),
                    child: SizedBox(
                      width: 96,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        TeamBadge(name: t.name, size: 44),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(t.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.2)),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text('Tap a team for fixtures and squad · hold to unfollow', style: TextStyle(fontSize: 11.5, color: C.muted)),
          ),
        ],
        if (games.isNotEmpty) ...[
          const SizedBox(height: 8),
          const LeagueHeader(label: 'Today', icon: Icons.today_rounded),
          for (final g in games)
            GameCard(
              key: ValueKey(g.id),
              game: g,
              delayed: s.scores.delayed,
              favorite: s.followsGame(g),
              alert: s.hasMatchAlert(g.id),
              onTap: () => openGame(context, g),
            ),
        ] else if (teams.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Text('None of your teams play today. Open a team to see its next match.',
                style: TextStyle(color: C.muted, height: 1.4)),
          ),
        const BannerSlot(),
        const SizedBox(height: navClearance),
      ]),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(color: C.amber.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.notifications_off_rounded, color: C.amber, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text('Notifications are off, so you will miss goal alerts.', style: TextStyle(color: C.amber, fontSize: 12.5, fontWeight: FontWeight.w600))),
        TextButton(
          onPressed: () => s.ensurePushPermission(force: true),
          child: Text('Turn on', style: TextStyle(color: C.amber, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

/// Used by tests and the matches list to know whether a game belongs on this tab.
bool onFollowingTab(AppState s, Game g) => s.followsGame(g) || s.hasMatchAlert(g.id);
