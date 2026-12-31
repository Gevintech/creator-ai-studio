import 'package:flutter/material.dart';

import '../admin_state.dart';
import '../theme.dart';
import 'widgets.dart';

/// Automatic match alerts: on/off switch and what the notifier sent today.
class AlertsSection extends StatelessWidget {
  const AlertsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final n = s.notifier;
    IconData icon(String kind) => switch (kind) {
          'goal' => Icons.sports_soccer_rounded,
          'red' => Icons.style_rounded,
          'start' => Icons.play_circle_outline_rounded,
          'ht' => Icons.pause_circle_outline_rounded,
          'ft' => Icons.flag_rounded,
          'admin' => Icons.campaign_rounded,
          _ => Icons.notifications_rounded,
        };
    return RefreshIndicator(
      onRefresh: s.refreshPush,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Group('Automatic match alerts', [
          Toggle('Match alerts', cfg.alertsEnabled, (v) => s.set('alertsEnabled', v),
              sub: 'Goals, red cards, kick-off, half-time and full-time for followed teams, match bells and featured matches'),
          ListTile(
            leading: Icon(Icons.circle, size: 12, color: n == null ? C.amber : (n.running ? C.lime : C.live)),
            title: Text(n == null ? 'Notifier not set up yet' : (n.running ? 'Notifier running' : 'Notifier stopped')),
            subtitle: Text(
              n?.lastRun == null
                  ? 'Deploy workers/scoremate-notifier (see its README).'
                  : 'Last check ${ago(n!.lastRun!)} · ${n.liveMatches} live · ${n.queued} waiting${n.error.isEmpty ? '' : '\n${n.error}'}',
              style: const TextStyle(color: C.muted, fontSize: 12),
            ),
          ),
        ], note: 'Off stops new match alerts on every phone (after Save). Your own pushes still send. '
            'Phones receive alerts even when ScoreMate is closed.'),
        Group('Sent today (${s.log.length})', [
          if (s.log.isEmpty)
            ListTile(title: Text(s.loadingPush ? 'Loading…' : 'Nothing sent today'), subtitle: const Text('Pull down to refresh', style: TextStyle(color: C.muted))),
          for (final e in s.log.take(150))
            ListTile(
              dense: true,
              leading: Icon(icon(e.kind), color: e.ok ? C.lime : C.live),
              title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${hhmm(e.at)} · ${e.ok ? e.body : 'Failed: ${e.error}'}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: 12)),
            ),
        ]),
      ]),
    );
  }
}
