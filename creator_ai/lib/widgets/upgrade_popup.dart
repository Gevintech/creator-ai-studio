import 'package:flutter/material.dart';

import '../screens/paywall_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// "Go Premium" reminder with an X close button. Shown at most once a day.
class UpgradePopup extends StatelessWidget {
  const UpgradePopup({super.key});

  static Future<void> maybeShow(BuildContext context) async {
    final state = AppScope.read(context);
    if (state.isPro || !state.shouldShowUpgrade()) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (_) => const UpgradePopup(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final credits = AppScope.of(context).credits;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.5)),
          boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.25), blurRadius: 40)],
        ),
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 34, 22, 22),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
                child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 40),
              ),
              const SizedBox(height: 16),
              const Text('Go Pro', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('You have $credits credits. Go Pro for fresh credits every week and no watermark.',
                  textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 18),
              const _Perk(Icons.bolt_rounded, '150 credits every week, or 200 a month on yearly'),
              const _Perk(Icons.music_note_rounded, 'Songs, talking photos, HD videos'),
              const _Perk(Icons.water_drop_outlined, 'No watermark on your images'),
              const _Perk(Icons.all_inclusive_rounded, 'Credits never expire · cancel anytime'),
              const SizedBox(height: 18),
              AmberButton(
                label: 'Upgrade now',
                icon: Icons.bolt_rounded,
                onTap: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  nav.push(MaterialPageRoute(builder: (_) => const PaywallScreen()));
                },
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Maybe later', style: TextStyle(color: AppColors.muted)),
              ),
            ]),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded, color: Colors.white70),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Perk extends StatelessWidget {
  const _Perk(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Icon(icon, size: 18, color: AppColors.amberLight),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
