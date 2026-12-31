import 'dart:async';

import 'package:flutter/material.dart';

import '../services/billing.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

void openPremium(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PremiumScreen()));

/// ScoreMate Premium: a subscription that removes every ad.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  String _selected = Premium.yearly;
  bool _buying = false;
  StreamSubscription<BillingEvent>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = AppScope.read(context);
      _sub = s.billingEvents.listen(_onEvent);
      s.loadPlans();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onEvent(BillingEvent e) {
    if (!mounted) return;
    setState(() => _buying = false);
    final text = switch (e) {
      BillingEvent.purchased => 'Welcome to Premium! Ads are gone.',
      BillingEvent.pending => 'Payment pending. Premium starts as soon as Google Play confirms it.',
      BillingEvent.canceled => null,
      BillingEvent.error => 'Google Play could not finish the purchase. Please try again.',
    };
    if (text != null) _snack(text);
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _restore(AppState s) async {
    final r = await s.refreshPremium();
    if (!mounted) return;
    _snack(r == null
        ? "Couldn't reach Google Play. Check your connection and try again."
        : r
            ? 'Premium restored. Ads are gone.'
            : 'No active Premium subscription on this Google account.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final plans = s.plans;
    PremiumPlan? plan;
    for (final p in plans) {
      if (p.basePlan == _selected) plan = p;
    }
    plan ??= plans.isEmpty ? null : plans.first;
    PremiumPlan? monthly;
    for (final p in plans) {
      if (!p.isYearly) monthly = p;
    }

    String? saving(PremiumPlan p) {
      if (!p.isYearly || monthly == null || monthly.currency != p.currency || monthly.priceMicros == 0) return null;
      final pct = (100 - p.priceMicros * 100 / (monthly.priceMicros * 12)).round();
      return pct >= 5 ? 'Save $pct%' : null;
    }

    return Scaffold(
      appBar: AppBar(backgroundColor: C.bg, title: const Text('Premium', style: TextStyle(fontWeight: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.fromLTRB(4, 8, 4, 32), children: [
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(22)),
            child: Icon(Icons.workspace_premium_rounded, size: 44, color: C.onLime),
          ),
        ),
        const SizedBox(height: 16),
        const Text('ScoreMate Premium', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
        const SizedBox(height: 6),
        Text('No ads. Just football.', textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 15)),
        const SizedBox(height: 20),
        SectionCard(
          child: Column(children: [
            for (final (icon, text) in const [
              (Icons.block_rounded, 'No banner ads anywhere'),
              (Icons.fullscreen_exit_rounded, 'No full-screen ads between matches'),
              (Icons.bolt_rounded, 'Cleaner, faster scores'),
              (Icons.favorite_rounded, 'Support an independent app'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Icon(icon, color: C.accent, size: 22),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        if (s.premium) ...[
          SectionCard(
            child: Row(children: [
              Icon(Icons.check_circle_rounded, color: C.accent, size: 28),
              const SizedBox(width: 12),
              const Expanded(
                child: Text("You're Premium. Thanks for supporting ScoreMate!", style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton(onPressed: () => openLink(Premium.manageUrl), child: const Text('Manage subscription')),
          ),
        ] else if (s.loadingPlans && plans.isEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (plans.isEmpty)
          SectionCard(
            child: Text(
              "Premium isn't available right now. Make sure the Google Play Store is installed and signed in, then try again.",
              style: TextStyle(color: C.muted, height: 1.4),
            ),
          )
        else ...[
          for (final p in plans)
            _PlanCard(
              plan: p,
              selected: p == plan,
              badge: saving(p),
              onTap: () => setState(() => _selected = p.basePlan),
            ),
          const SizedBox(height: 8),
          Container(
            height: 54,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.onLime, shape: const StadiumBorder()),
              onPressed: _buying || plan == null
                  ? null
                  : () {
                      setState(() => _buying = true);
                      s.buyPremium(plan!);
                      // The sheet may be closed without a result; don't keep the button locked.
                      Future.delayed(const Duration(seconds: 8), () => mounted ? setState(() => _buying = false) : null);
                    },
              child: Text(
                plan != null && plan.trialDays > 0 ? 'Start ${plan.trialDays}-day free trial' : 'Subscribe',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (plan != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
              plan.trialDays > 0
                  ? 'Free for ${plan.trialDays} days, then ${plan.price} per ${plan.isYearly ? 'year' : 'month'}. '
                      'Renews automatically until you cancel. Cancel any time in Google Play before the trial ends and you won\'t be charged.'
                  : '${plan.price} per ${plan.isYearly ? 'year' : 'month'}. Renews automatically until you cancel. Cancel any time in Google Play.',
              textAlign: TextAlign.center,
              style: TextStyle(color: C.muted, fontSize: 12, height: 1.45),
            ),
            ),
        ],
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.center, children: [
          TextButton(onPressed: () => _restore(s), child: const Text('Restore purchase')),
          TextButton(onPressed: () => openLink(Premium.manageUrl), child: const Text('Manage in Google Play')),
        ]),
      ]),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.selected, required this.onTap, this.badge});
  final PremiumPlan plan;
  final bool selected;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = plan.isYearly ? 'Yearly' : 'Monthly';
    final sub = plan.isYearly
        ? [if (plan.trialDays > 0) '${plan.trialDays}-day free trial', if (plan.perMonth != null) 'just ${plan.perMonth}/month'].join(' · ')
        : 'Billed monthly';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? C.lime : C.line, width: selected ? 2 : 1),
            ),
            child: Row(children: [
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? C.accent : C.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(6)),
                        child: Text(badge!, style: TextStyle(color: C.onLime, fontSize: 11, fontWeight: FontWeight.w800)),
                      ),
                  ]),
                  const SizedBox(height: 3),
                  Text(sub, style: TextStyle(color: C.muted, fontSize: 12)),
                ]),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text('${plan.price}\n/${plan.isYearly ? 'year' : 'month'}',
                    textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.25)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
