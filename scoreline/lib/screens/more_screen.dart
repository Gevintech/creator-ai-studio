import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import 'shell.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't open that. Please try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    Widget tile(IconData icon, String title, {String? sub, Widget? trailing, VoidCallback? onTap}) => ListTile(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: C.lime),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: sub == null ? null : Text(sub, style: const TextStyle(color: C.muted, fontSize: 12)),
          trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: C.muted)),
          onTap: onTap,
        );
    Widget card(List<Widget> children) => Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
          child: Material(type: MaterialType.transparency, child: Column(children: children)),
        );
    return SafeArea(
      bottom: false,
      child: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 14),
          child: Text('More', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        ),
        card([
          tile(
            Icons.notifications_active_rounded,
            'Kick-off reminders',
            sub: '10 minutes before matches you star',
            trailing: Switch(value: s.remindersOn, onChanged: s.setRemindersOn),
          ),
        ]),
        card([
          tile(Icons.star_rate_rounded, 'Rate ${AppConfig.appName}', onTap: () => _open(context, Uri.parse(AppConfig.playStoreUrl))),
          tile(Icons.mail_rounded, 'Contact support',
              onTap: () => _open(
                    context,
                    Uri(scheme: 'mailto', path: AppConfig.supportEmail, queryParameters: {'subject': '${AppConfig.appName} feedback'}),
                  )),
          tile(Icons.privacy_tip_rounded, 'Privacy policy',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacyScreen()))),
          ValueListenableBuilder<bool>(
            valueListenable: Ads.privacyOptionsRequired,
            builder: (_, required, _) => required
                ? tile(Icons.tune_rounded, 'Ad privacy choices', onTap: Ads.showPrivacyOptions)
                : const SizedBox.shrink(),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            '${AppConfig.appName} ${AppConfig.version}\nScores and statistics provided by API-Football. '
            'Not affiliated with any league, club or federation.',
            style: TextStyle(color: C.muted, fontSize: 12, height: 1.5),
          ),
        ),
        const SizedBox(height: navClearance),
      ]),
    );
  }
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const sections = [
    (
      'What stays on your phone',
      'The teams you follow, your kick-off reminders and your settings are saved only on this phone. '
          'There is no account, and we do not collect your name, email or contacts.'
    ),
    (
      'Scores',
      'To show scores the app asks our server for match data. These requests contain the date and match you '
          'are viewing, not who you are. Like any web server it briefly sees your IP address to reply; we do not '
          'keep it or build a profile from it.'
    ),
    (
      'Ads',
      'The app is free and shows ads from Google AdMob. AdMob may collect your device\'s advertising ID, IP address '
          'and app usage to show ads, measure them and prevent fraud. Where the law requires it (for example in the '
          'EEA and UK) you are asked for consent first, and you can change it any time under More > Ad privacy choices. '
          'You can also reset or delete your advertising ID in your phone\'s Google settings. '
          'Google\'s policy: https://policies.google.com/technologies/ads'
    ),
    (
      'Notifications',
      'Kick-off reminders are created on your phone. You can turn them off in More or in your phone settings.'
    ),
    (
      'Children',
      'The app is not directed at children under 13.'
    ),
    (
      'Contact',
      'Questions about privacy: ${AppConfig.supportEmail}'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: C.bg, title: const Text('Privacy policy', style: TextStyle(fontWeight: FontWeight.w700))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          for (final (title, body) in sections) ...[
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SelectableText(body, style: const TextStyle(color: C.muted2, height: 1.5)),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}
