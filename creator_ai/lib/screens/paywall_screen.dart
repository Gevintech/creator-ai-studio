import 'package:flutter/material.dart';

import '../services/purchase_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Creator Ai Pro plans and credit packs, paid through Google Play.
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key, this.reason});

  final String? reason;

  static Future<void> open(BuildContext context, {String? reason}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PaywallScreen(reason: reason)));

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  late final PurchaseService _store;
  bool _loading = true;
  String _selected = Products.proYearly;

  static const _fallbackPrices = {
    Products.proMonthly: r'$7.99',
    Products.proYearly: r'$47.99',
    Products.credits100: r'$1.99',
    Products.credits500: r'$6.99',
    Products.credits1200: r'$12.99',
  };

  @override
  void initState() {
    super.initState();
    _store = PurchaseService(_deliver, (m) {
      if (mounted) showToast(context, m);
    });
    _store.start().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  Future<void> _deliver(String id) async {
    final state = AppScope.read(context);
    if (Products.subscriptions.contains(id)) {
      await state.setPro(true);
      await state.notify('Welcome to Creator Ai Pro', 'Unlimited HD creations are now unlocked.', 'pro');
    } else {
      final amount = Products.creditPacks[id] ?? 0;
      await state.addCredits(amount);
      await state.notify('$amount credits added', 'Your credits are ready to use.', 'credits');
    }
    if (mounted) _success(id);
  }

  void _success(String id) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceHigh,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 44),
          ),
          const SizedBox(height: 18),
          const Text('Payment successful', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            Products.subscriptions.contains(id) ? 'You are now a Pro creator.' : 'Credits were added to your account.',
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 22),
          AmberButton(
            label: 'Start creating',
            onTap: () {
              Navigator.pop(c);
              Navigator.of(context).maybePop();
            },
          ),
        ]),
      ),
    );
  }

  String _price(String id) => _store.products[id]?.price ?? _fallbackPrices[id]!;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: TopBar(
                  title: 'Upgrade',
                  onBack: () => Navigator.of(context).pop(),
                  trailing: TextButton(
                    onPressed: _store.restore,
                    child: const Text('Restore', style: TextStyle(color: AppColors.amberLight)),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  children: [
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.amberGradient,
                          boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.4), blurRadius: 30)],
                        ),
                        child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 42),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      state.isPro ? 'You are Pro' : 'Creator Ai Pro',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.reason ?? 'Create without limits.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 20),
                    GlassPanel(
                      child: Column(children: const [
                        _Perk(Icons.all_inclusive_rounded, '1,000 credits every month'),
                        _Perk(Icons.hd_rounded, 'HD and 4K exports, no watermark'),
                        _Perk(Icons.bolt_rounded, 'Faster generation queue'),
                        _Perk(Icons.auto_awesome_rounded, 'Early access to new styles'),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    _PlanTile(
                      title: 'Yearly',
                      subtitle: 'Billed yearly · cancel anytime',
                      price: _price(Products.proYearly),
                      badge: 'SAVE 50%',
                      selected: _selected == Products.proYearly,
                      onTap: () => setState(() => _selected = Products.proYearly),
                    ),
                    const SizedBox(height: 10),
                    _PlanTile(
                      title: 'Monthly',
                      subtitle: 'Billed monthly · cancel anytime',
                      price: _price(Products.proMonthly),
                      selected: _selected == Products.proMonthly,
                      onTap: () => setState(() => _selected = Products.proMonthly),
                    ),
                    const SizedBox(height: 22),
                    Row(children: [
                      const Text('Credit packs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      Text('Balance: ${state.credits}', style: const TextStyle(color: AppColors.muted)),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      for (final e in Products.creditPacks.entries) ...[
                        Expanded(
                          child: _PackTile(
                            credits: e.value,
                            price: _price(e.key),
                            selected: _selected == e.key,
                            onTap: () => setState(() => _selected = e.key),
                          ),
                        ),
                        if (e.key != Products.credits1200) const SizedBox(width: 10),
                      ],
                    ]),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(children: [
                  _loading
                      ? const SizedBox(height: 58, child: Center(child: CircularProgressIndicator(color: AppColors.amber)))
                      : AmberButton(
                          label: Products.subscriptions.contains(_selected) ? 'Continue · ${_price(_selected)}' : 'Buy credits · ${_price(_selected)}',
                          icon: Icons.lock_rounded,
                          onTap: () => _store.buy(_selected),
                        ),
                  const SizedBox(height: 8),
                  const Text(
                    'Secure payment with Google Play. Subscriptions renew automatically until cancelled in Play Store.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                ]),
              ),
            ],
          ),
        ),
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
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        Icon(icon, color: AppColors.amberLight, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.title, required this.subtitle, required this.price, required this.selected, required this.onTap, this.badge});
  final String title;
  final String subtitle;
  final String price;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? AppColors.amber : AppColors.stroke, width: selected ? 2 : 1),
        ),
        child: Row(children: [
          Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: selected ? AppColors.amber : AppColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(gradient: AppColors.amberGradient, borderRadius: BorderRadius.circular(10)),
                    child: Text(badge!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ],
              ]),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          Text(price, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

class _PackTile extends StatelessWidget {
  const _PackTile({required this.credits, required this.price, required this.selected, required this.onTap});
  final int credits;
  final String price;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppColors.amber : AppColors.stroke, width: selected ? 2 : 1),
        ),
        child: Column(children: [
          const Icon(Icons.bolt_rounded, color: AppColors.amberLight),
          const SizedBox(height: 4),
          Text('$credits', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const Text('credits', style: TextStyle(color: AppColors.muted, fontSize: 11)),
          const SizedBox(height: 6),
          Text(price, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.amberLight)),
        ]),
      ),
    );
  }
}
