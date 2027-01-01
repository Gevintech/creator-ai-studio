import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';

/// Off in widget tests (they check their own screens).
bool alertsPromptEnabled = !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

/// Full-screen "turn on alerts" page, shown on first launch and again (a few times,
/// at most daily) while notifications stay off. Android only lets an app ask; the
/// choice stays the user's.
Future<void> maybeShowAlertsPrompt(BuildContext context) async {
  final s = AppScope.read(context);
  if (!alertsPromptEnabled || !s.shouldPromptPush) return;
  s.markPushPrompted();
  await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const AlertsPromptScreen()));
}

class AlertsPromptScreen extends StatefulWidget {
  const AlertsPromptScreen({super.key});
  @override
  State<AlertsPromptScreen> createState() => _AlertsPromptScreenState();
}

class _AlertsPromptScreenState extends State<AlertsPromptScreen> {
  bool _denied = false;

  Future<void> _allow() async {
    final s = AppScope.read(context);
    final ok = await s.ensurePushPermission(force: true);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _denied = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget point(IconData icon, String title, String sub) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(13), border: Border.all(color: C.line)),
              child: Icon(icon, color: C.accent, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text(sub, style: TextStyle(color: C.muted2, fontSize: 13)),
              ]),
            ),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(children: [
            const Spacer(),
            Container(
              width: 96,
              height: 96,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: C.lime,
                boxShadow: [BoxShadow(color: C.lime.withValues(alpha: 0.35), blurRadius: 40)],
              ),
              child: Icon(Icons.notifications_active_rounded, size: 48, color: C.onLime),
            ),
            const SizedBox(height: 26),
            const Text('Never miss a goal', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
            const SizedBox(height: 8),
            Text('Turn on notifications to get alerts even when ScoreMate is closed.',
                textAlign: TextAlign.center, style: TextStyle(color: C.muted2, fontSize: 15, height: 1.4)),
            const SizedBox(height: 22),
            point(Icons.sports_soccer_rounded, 'Goals as they happen', 'For your teams and matches you follow'),
            point(Icons.timer_rounded, 'Kick-off, half-time, full-time', 'Know when to tune in'),
            point(Icons.style_rounded, 'Red cards and big moments', 'Pick exactly what you want later'),
            const Spacer(),
            if (_denied)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Notifications are blocked. Turn them on in Android Settings › Apps › ScoreMate › Notifications.',
                    textAlign: TextAlign.center, style: TextStyle(color: C.live, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _allow,
                style: FilledButton.styleFrom(
                  backgroundColor: C.lime,
                  foregroundColor: C.onLime,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  shape: const StadiumBorder(),
                ),
                child: Text(_denied ? 'Try again' : 'Turn on notifications', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Not now', style: TextStyle(color: C.muted, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}
