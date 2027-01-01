import 'package:flutter/material.dart';

import '../config.dart';
import '../services/push.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Which alerts to receive. Alerts are sent by our server to topics, so they
/// arrive even when the app is closed.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    Widget sw(String title, String sub, bool value, ValueChanged<bool> onChanged, {IconData? icon}) => SwitchListTile(
          value: value,
          onChanged: onChanged,
          secondary: icon == null ? null : Icon(icon, color: C.accent),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(sub, style: TextStyle(color: C.muted, fontSize: 12.5)),
        );
    return Scaffold(
      appBar: detailBar(context, 'Notifications'),
      body: ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
        if (!s.pushAllowed)
          SectionCard(
            child: Row(children: [
              Icon(Icons.notifications_off_rounded, color: C.amber),
              const SizedBox(width: 12),
              Expanded(child: Text('Notifications are turned off for ${AppConfig.appName}.', style: const TextStyle(fontWeight: FontWeight.w600))),
              FilledButton(
                onPressed: () => s.ensurePushPermission(force: true),
                style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.onLime, shape: const StadiumBorder()),
                child: const Text('Allow', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        SectionCard(
          title: 'Match alerts',
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text('For teams you follow and matches with the bell on.', style: TextStyle(color: C.muted, fontSize: 12.5)),
            ),
            for (final k in AlertKind.values)
              sw(k.title, k.subtitle, s.alertKinds.contains(k), (v) => s.setAlertKind(k, v), icon: switch (k) {
                AlertKind.goal => Icons.sports_soccer_rounded,
                AlertKind.red => Icons.style_rounded,
                AlertKind.start => Icons.play_circle_outline_rounded,
                AlertKind.ht => Icons.pause_circle_outline_rounded,
                AlertKind.ft => Icons.flag_rounded,
              }),
          ]),
        ),
        SectionCard(
          title: 'More',
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
          child: Column(children: [
            sw('Big matches', 'Alerts for big leagues and top matches, and a morning list of today\'s big games', s.featuredAlerts, s.setFeaturedAlerts, icon: Icons.local_fire_department_rounded),
            sw('News & updates', 'Breaking news and app announcements', s.newsAlerts, s.setNewsAlerts, icon: Icons.newspaper_rounded),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: Text(
            'Following: ${s.followedTeams.where((t) => t.id.isNotEmpty).length} teams · ${s.alertMatches.length} matches with alerts.',
            style: TextStyle(color: C.muted, fontSize: 12),
          ),
        ),
      ]),
    );
  }
}
