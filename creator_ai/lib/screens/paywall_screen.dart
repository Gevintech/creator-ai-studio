import 'package:flutter/material.dart';

import '../services/purchase_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Pro plans (weekly / yearly subscriptions) and credit packs, paid through Google Play.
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
  String _selected = Products.yearly;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _store = PurchaseService(
      onCredited: _credited,
      onError: (_) {}, // shown in the status banner
      onSubscription: (id, token) async {
        final err = await state.syncSubscription(productId: id, token: token);
        if (err == null && mounted) _subscribed(id);
        return err;
      },
    );
    _store.start().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  void _subscribed(String id) {
    final plan = Products.plans[id]!;
    _celebrate('Welcome to ${plan.name}', 'No watermark, and ${plan.credits} credits every ${plan.every}.');
  }

  Future<void> _credited(String id, int balance) async {
    final state = AppScope.read(context);
    final pack = Products.packs[id];
    state.markPaid();
    state.setBalance(balance);
    state.refreshAccount();
    await state.notify('${pack?.credits ?? ''} credits added', 'Your new balance is $balance credits.', 'credits');
    if (!mounted) return;
    _celebrate('Payment successful', 'Balance: $balance credits');
  }

  void _celebrate(String title, String body) {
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
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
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

  String _price(String id) => _store.products[id]?.price ?? Products.plans[id]?.price ?? Products.packs[id]!.price;

  String get _buyLabel {
    final plan = Products.plans[_selected];
    if (plan != null) return 'Start ${plan.name} · ${_price(_selected)}';
    return 'Buy ${Products.packs[_selected]!.credits} credits · ${_price(_selected)}';
  }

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
                child: TopBar(title: 'Get credits', onBack: () => Navigator.of(context).pop()),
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
                        child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 44),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('${state.credits} credits',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(widget.reason ?? 'Credits never expire. Pay only for what you create.',
                        textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 20),
                    Row(children: [
                      const Text('Creator Pro', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      if (state.isPro)
                        const Text('· active', style: TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 6),
                    const _Benefit('Fresh credits every week or month - best price per credit'),
                    const _Benefit('No watermark on your images'),
                    const _Benefit('Cancel anytime in Google Play'),
                    const SizedBox(height: 10),
                    for (final e in Products.plans.entries) ...[
                      _PackTile(
                        name: e.value.name,
                        credits: e.value.credits,
                        creditsLabel: '${e.value.credits} credits every ${e.value.every}',
                        price: '${_price(e.key)}${e.key == Products.yearly ? '/yr' : '/wk'}',
                        badge: e.key == Products.yearly ? 'BEST VALUE' : null,
                        selected: _selected == e.key,
                        onTap: () => setState(() => _selected = e.key),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 10),
                    const Text('Credit packs · one-time', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    for (final e in Products.packs.entries) ...[
                      _PackTile(
                        name: e.value.name,
                        credits: e.value.credits,
                        price: _price(e.key),
                        badge: e.key == Products.creator ? 'POPULAR' : null,
                        selected: _selected == e.key,
                        onTap: () => setState(() => _selected = e.key),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 8),
                    const Text('What credits buy', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    const GlassPanel(
                      child: Column(children: [
                        _CostRow('Chat message', 1),
                        _CostRow('Image · Fast', 2),
                        _CostRow('Image · Standard (or photo edit)', 4),
                        _CostRow('Image · HD', 10),
                        _CostRow('Image · Ultra', 25),
                        _CostRow('Remove background', 2),
                        _CostRow('HD upscale', 3),
                        _CostRow('Song or instrumental', 10),
                        _CostRow('Voice-over', 5),
                        _CostRow('Talking photo · short / long', 60),
                        _CostRow('Video · 5s 480p', 40),
                        _CostRow('Video · 10s 480p or 5s 720p', 80),
                        _CostRow('Video · 10s 720p', 170),
                      ]),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(children: [
                  ValueListenableBuilder<PurchaseStatusInfo>(
                    valueListenable: _store.status,
                    builder: (_, st, __) => _StatusBanner(
                      status: st,
                      onRetry: _store.retry,
                      onDismiss: _store.dismiss,
                    ),
                  ),
                  if (_loading)
                    const SizedBox(height: 58, child: Center(child: CircularProgressIndicator(color: AppColors.amber)))
                  else
                    ValueListenableBuilder<PurchaseStatusInfo>(
                      valueListenable: _store.status,
                      builder: (_, st, __) {
                        final busy = st.phase == PurchasePhase.buying || st.phase == PurchasePhase.verifying;
                        return AmberButton(
                          label: busy
                              ? (st.phase == PurchasePhase.verifying ? 'Confirming credits…' : 'Opening Google Play…')
                              : _buyLabel,
                          icon: busy ? Icons.hourglass_top_rounded : Icons.lock_rounded,
                          onTap: busy ? () {} : () => _store.buy(_selected),
                        );
                      },
                    ),
                  const SizedBox(height: 8),
                  Text(
                      Products.isPlan(_selected)
                          ? 'Renews automatically at the price shown until you cancel. Cancel anytime in Google Play > Payments & subscriptions.'
                          : 'Secure one-time payment with Google Play.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CostRow extends StatelessWidget {
  const _CostRow(this.label, this.cost);
  final String label;
  final int cost;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        const Icon(Icons.bolt_rounded, size: 16, color: AppColors.amberLight),
        Text('$cost', style: const TextStyle(fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.amberLight),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ]),
      );
}

class _PackTile extends StatelessWidget {
  const _PackTile({required this.name, required this.credits, required this.price, required this.selected, required this.onTap, this.badge, this.creditsLabel});
  final String name;
  final int credits;
  final String? creditsLabel;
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
              Wrap(spacing: 0, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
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
              Text(creditsLabel ?? '$credits credits', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          Text(price, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

/// Shows the current purchase state with Retry when it makes sense.
class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.status, required this.onRetry, required this.onDismiss});
  final PurchaseStatusInfo status;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final pack = Products.packs[status.productId];
    final plan = Products.plans[status.productId];
    final name = plan != null ? plan.name : pack == null ? 'Your pack' : '${pack.name} · ${pack.credits} credits';
    late IconData icon;
    late Color color;
    late String title;
    String? body = status.message;
    var retry = false;
    switch (status.phase) {
      case PurchasePhase.idle:
      case PurchasePhase.buying:
        return const SizedBox.shrink();
      case PurchasePhase.verifying:
        icon = Icons.sync_rounded;
        color = AppColors.amberLight;
        title = 'Payment received - confirming credits';
        body = name;
      case PurchasePhase.pending:
        icon = Icons.schedule_rounded;
        color = AppColors.amberLight;
        title = 'Payment pending';
        retry = true;
      case PurchasePhase.confirmed:
        icon = Icons.verified_rounded;
        color = const Color(0xFF4ADE80);
        title = plan != null ? 'Plan active' : 'Credits confirmed';
        body = plan != null ? '$name · credits added' : '$name added · balance ${status.balance ?? ''} credits';
      case PurchasePhase.failed:
        icon = Icons.error_outline_rounded;
        color = const Color(0xFFF87171);
        title = status.canRetry ? 'Credits not confirmed yet' : 'Purchase failed';
        retry = true;
      case PurchasePhase.canceled:
        icon = Icons.info_outline_rounded;
        color = AppColors.muted;
        title = 'Purchase canceled';
        retry = true;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(children: [
        status.phase == PurchasePhase.verifying
            ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: color))
            : Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            if (body != null) Text(body, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        ),
        if (retry) TextButton(onPressed: onRetry, child: Text(status.phase == PurchasePhase.pending ? 'Check' : 'Retry')),
        if (status.phase != PurchasePhase.verifying)
          IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: onDismiss, tooltip: 'Dismiss'),
      ]),
    );
  }
}
