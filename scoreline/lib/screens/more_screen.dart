import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'notifications_screen.dart';
import 'predictions_screen.dart';
import 'premium_screen.dart';
import 'shell.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    Ads.skipNextAppOpen();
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
            child: Icon(icon, size: 20, color: C.accent),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: sub == null ? null : Text(sub, style: TextStyle(color: C.muted, fontSize: 12)),
          trailing: trailing ?? (onTap == null ? null : Icon(Icons.chevron_right_rounded, color: C.muted)),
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
        if (s.premium || s.settings.premiumEnabled || (s.settings.adsEnabled && s.settings.rewardedEnabled && s.settings.adFreeMinutes > 0))
          card([
            if (s.premium || s.settings.premiumEnabled)
              tile(Icons.workspace_premium_rounded, s.premium ? 'ScoreMate Premium' : 'Remove ads',
                  sub: s.premium ? 'Active · no ads' : 'Go Premium · 7-day free trial on yearly',
                  onTap: () => openPremium(context)),
            if (!s.premium && s.settings.adsEnabled && s.settings.rewardedEnabled && s.settings.adFreeMinutes > 0)
              ValueListenableBuilder<int>(
                valueListenable: Ads.changes,
                builder: (_, _, _) {
                  final until = Ads.adFreeUntil;
                  final on = until.isAfter(DateTime.now());
                  final hh = until.hour.toString().padLeft(2, '0'), mm = until.minute.toString().padLeft(2, '0');
                  return tile(Icons.smart_display_rounded, on ? 'Ad-free until $hh:$mm' : 'Watch a video, no ads for ${_mins(s.settings.adFreeMinutes)}',
                      sub: on ? 'Thanks for watching!' : 'A short video turns off banners and full-screen ads',
                      onTap: on ? null : Ads.earnAdFreeTime);
                },
              ),
          ]),
        card([
          tile(Icons.sports_score_rounded, 'Predictions',
              sub: '${s.predictionPoints} pts · ${s.streak}-day streak', onTap: () => openPredictions(context)),
        ]),
        if (s.settings.alertsEnabled)
          card([
            tile(Icons.notifications_rounded, 'Notifications',
                sub: s.pushAllowed ? 'Goals, cards, kick-off and full-time' : 'Off · tap to set up alerts',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
          ]),
        card([
          tile(Icons.palette_rounded, 'Appearance', sub: s.isLight ? 'White theme' : 'Dark theme'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: [
              for (final (choice, label) in const [
                (ThemeChoice.system, 'Auto'),
                (ThemeChoice.light, 'White'),
                (ThemeChoice.dark, 'Dark'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PillButton(label: label, selected: s.themeChoice == choice, onTap: () => s.setTheme(choice)),
                ),
            ]),
          ),
        ]),
        card([
          tile(Icons.share_rounded, 'Share ${AppConfig.appName}',
              onTap: () {
                Ads.skipNextAppOpen();
                SharePlus.instance.share(ShareParams(text: '${s.settings.shareText}\n${AppConfig.playStoreUrl}'));
              }),
          tile(Icons.star_rate_rounded, 'Rate ${AppConfig.appName}', onTap: () => _open(context, Uri.parse(AppConfig.playStoreUrl))),
          tile(Icons.mail_rounded, 'Contact support',
              onTap: () => _open(
                    context,
                    Uri(scheme: 'mailto', path: s.settings.supportEmail, queryParameters: {'subject': '${AppConfig.appName} feedback'}),
                  )),
          tile(Icons.privacy_tip_rounded, 'Privacy policy',
              onTap: () => s.settings.privacyUrl.startsWith('https://')
                  ? _open(context, Uri.parse(s.settings.privacyUrl))
                  : Navigator.of(context).push(MaterialPageRoute(builder: (_) => PrivacyScreen(email: s.settings.supportEmail)))),
          ValueListenableBuilder<bool>(
            valueListenable: Ads.privacyOptionsRequired,
            builder: (_, required, _) => required
                ? tile(Icons.tune_rounded, 'Ad privacy choices', onTap: Ads.showPrivacyOptions)
                : const SizedBox.shrink(),
          ),
        ]),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            '${AppConfig.appName} ${AppConfig.version}\n'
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
  const PrivacyScreen({super.key, required this.email});
  final String email;

  List<(String, String)> get sections => [
    (
      'What stays on your phone',
      'The teams you follow and your settings are saved only on this phone. '
          'There is no account, and we do not collect your name, email or contacts.'
    ),
    (
      'Notifications',
      'If you turn on alerts, the app registers with Google Firebase Cloud Messaging, which gives this phone a random '
          'token. The phone then subscribes to alert topics such as a team or match id (for example "team_9259_goal"). '
          'Our server sends each alert to the topic, not to you, so we never see who follows which team. '
          'You can turn alerts off at any time in the app or in your phone settings.'
    ),
    (
      'Scores',
      'To show scores, tables, teams and news the app asks our servers for public football data. These requests '
          'contain the match, team or competition you are viewing, not who you are. Like any web server they briefly see your IP address to '
          'reply; we do not keep it or build a profile from it.'
    ),
    (
      'Ads',
      'The app is free and shows ads from Google AdMob (none for Premium subscribers). AdMob may collect your device\'s advertising ID, IP address '
          'and app usage to show ads, measure them and prevent fraud. Where the law requires it (for example in the '
          'EEA and UK) you are asked for consent first, and you can change it any time under More > Ad privacy choices. '
          'You can also reset or delete your advertising ID in your phone\'s Google settings. '
          'Google\'s policy: https://policies.google.com/technologies/ads'
    ),
    (
      'Premium',
      'ScoreMate Premium is bought through Google Play, which handles the payment. We never see your card or '
          'payment details; the app only asks Google Play whether this Google account has an active subscription, '
          'so ads can be switched off. Manage or cancel it in Google Play > Payments & subscriptions.'
    ),
    (
      'News',
      'News headlines link to the publisher\'s website, which opens in your browser under its own privacy policy.'
    ),
    (
      'Children',
      'The app is not directed at children under 13.'
    ),
    (
      'Contact',
      'Questions about privacy: $email'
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
            SelectableText(body, style: TextStyle(color: C.muted2, height: 1.5)),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

String _mins(int m) => m % 60 == 0 ? (m == 60 ? '1 hour' : '${m ~/ 60} hours') : '$m min';
