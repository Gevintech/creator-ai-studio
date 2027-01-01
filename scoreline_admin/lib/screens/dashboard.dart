import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../admin_state.dart';
import '../theme.dart';

import 'widgets.dart';

/// The notifier's safe self-check page (says which setup step fails; shows no key).
const notifierCheckUrl = 'https://scoremate-notifier.gevintechsolutions.workers.dev/check';

/// Overview: both feeds, the notifier, what phones see now, and shortcuts.
class DashboardSection extends StatelessWidget {
  const DashboardSection({super.key, required this.open});
  final void Function(int section) open;

  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final p = s.primary;
    final f = s.feed;
    final n = s.notifier;
    final mainHealth = p == null
        ? ('Checking…', C.muted)
        : p.ok
            ? ('Main API healthy', C.lime)
            : (p.status == 0 ? 'Main API unreachable' : 'Main API error ${p.status}', C.live);
    final backupHealth = !cfg.backupEnabled
        ? ('Backup off', C.muted)
        : f == null
            ? ('Checking…', C.muted)
            : !f.ok
                ? (f.status == 0 ? 'Backup unreachable' : 'Backup error ${f.status}', C.live)
                : f.stale
                    ? ('Backup stale (cached)', C.amber)
                    : ('Backup healthy', C.lime);
    final notifierHealth = n == null
        ? ('Notifier not set up yet', C.amber)
        : n.running
            ? (n.ok ? 'Notifier running' : 'Notifier running with errors', n.ok ? C.lime : C.amber)
            : ('Notifier stopped', C.live);
    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([s.checkPrimary(), s.checkFeed(), s.refreshPush()]);
      },
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        if (cfg.maintenance || cfg.announcement.visible || cfg.minVersionCode > 0 || !cfg.alertsEnabled || !cfg.adsEnabled)
          Group('Live on phones now', [
            if (cfg.maintenance)
              ListTile(leading: const Icon(Icons.construction_rounded, color: C.amber), title: const Text('Maintenance mode is ON'), onTap: () => open(8)),
            if (cfg.minVersionCode > 0)
              ListTile(
                  leading: const Icon(Icons.system_update_rounded, color: C.amber),
                  title: Text('Forced update below version code ${cfg.minVersionCode}'),
                  onTap: () => open(8)),
            if (cfg.announcement.visible)
              ListTile(leading: const Icon(Icons.campaign_rounded, color: C.lime), title: Text('Announcement: ${cfg.announcement.title}'), onTap: () => open(4)),
            if (!cfg.alertsEnabled)
              ListTile(leading: const Icon(Icons.notifications_off_rounded, color: C.amber), title: const Text('Match alerts are OFF'), onTap: () => open(3)),
            if (!cfg.adsEnabled) ListTile(leading: const Icon(Icons.money_off_rounded, color: C.amber), title: const Text('Ads are OFF'), onTap: () => open(7)),
          ]),
        Group('Scores', [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              StatusLine(mainHealth.$1, mainHealth.$2, busy: s.checkingPrimary),
              const SizedBox(height: 8),
              StatusLine(backupHealth.$1, backupHealth.$2, busy: s.checkingFeed),
              const SizedBox(height: 12),
              Row(children: [
                StatBox('live (main)', '${p?.matches.length ?? '–'}', color: C.lime),
                const SizedBox(width: 8),
                StatBox('today (backup)', '${f?.games.length ?? '–'}'),
                const SizedBox(width: 8),
                StatBox('main response', p == null ? '–' : '${p.millis} ms'),
              ]),
              if (p?.error != null) ...[
                const SizedBox(height: 10),
                Text(p!.error!, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.live, fontSize: 12)),
              ],
            ]),
          ),
          ListTile(
            leading: const Icon(Icons.sports_soccer_rounded, color: C.lime),
            title: const Text('Live matches'),
            subtitle: const Text('Feature, hide or send an alert', style: TextStyle(color: C.muted, fontSize: 12)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => open(1),
          ),
        ]),
        Group('Notifications', [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              StatusLine(notifierHealth.$1, notifierHealth.$2, busy: s.loadingPush),
              if (n != null && n.error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                  child: Text('Last error: ${n.error}', style: const TextStyle(color: C.amber, fontSize: 12)),
                )
              else if (n == null && s.notifierError.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                  child: Text(s.notifierError, style: const TextStyle(color: C.amber, fontSize: 12)),
                ),
              if (n?.lastRun != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                  child: Text('Last run: ${n!.lastRun!.toLocal().toString().substring(0, 19)}', style: const TextStyle(color: C.muted, fontSize: 12)),
                ),
              if (n?.lastRun != null) ...[
                const SizedBox(height: 4),
                Text('Last check ${ago(n!.lastRun!)}${n.error.isNotEmpty ? ' · ${n.error}' : ''}', style: const TextStyle(color: C.muted, fontSize: 12)),
              ],
              const SizedBox(height: 12),
              Row(children: [
                StatBox('sent today', '${s.log.where((e) => e.ok).length}', color: C.lime),
                const SizedBox(width: 8),
                StatBox('failed today', '${s.log.where((e) => !e.ok).length}', color: s.log.any((e) => !e.ok) ? C.live : C.text),
                const SizedBox(width: 8),
                StatBox('waiting', '${s.history.where((h) => h.status == 'pending').length + (n?.queued ?? 0)}'),
              ]),
            ]),
          ),
          ListTile(
            leading: const Icon(Icons.send_rounded, color: C.lime),
            title: const Text('Send a notification'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => open(2),
          ),
          if (n == null)
            ListTile(
              leading: const Icon(Icons.health_and_safety_rounded, color: C.amber),
              title: const Text('Find out why: open the notifier check'),
              subtitle: const SelectableText(notifierCheckUrl, style: TextStyle(color: C.muted, fontSize: 12)),
              trailing: const Icon(Icons.copy_rounded, size: 20),
              onTap: () {
                Clipboard.setData(const ClipboardData(text: notifierCheckUrl));
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copied: paste it in Chrome to see which setup step fails')));
              },
            ),
        ]),
        Group('Settings', [
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(s.saved?.exists == false ? 'Never saved: phones use built-in defaults' : 'Last saved ${s.saved?.updatedAt == null ? '' : ago(s.saved!.updatedAt!)}'),
            subtitle: (s.saved?.updatedBy ?? '').isEmpty ? null : Text('by ${s.saved!.updatedBy}', style: const TextStyle(color: C.muted)),
          ),
          ListTile(
            leading: const Icon(Icons.timer_rounded),
            title: Text('Phones refresh scores every ${cfg.safePollSeconds} s'),
            subtitle: Text('${cfg.leagues.length} competitions · ads ${cfg.adsEnabled ? 'on' : 'off'} · news ${cfg.newsEnabled ? 'on' : 'off'}',
                style: const TextStyle(color: C.muted)),
          ),
        ]),
      ]),
    );
  }
}
