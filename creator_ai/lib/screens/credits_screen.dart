import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'paywall_screen.dart';

/// Credits dashboard: balance, Buy Credits, purchase history and generation history.
class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreditsScreen()));

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.read(context).refreshAccount());
  }

  static String _date(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${m[d.month - 1]} ${d.day}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final purchases = state.ledger.where((l) => l['kind'] != 'generation').toList();
    final gens = state.generationHistory;
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: RefreshIndicator(
            color: AppColors.amber,
            onRefresh: state.refreshAccount,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                TopBar(title: 'Credits', onBack: () => Navigator.of(context).pop()),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: AppColors.amberGradient,
                    boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.3), blurRadius: 30)],
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Current balance', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.bolt_rounded, color: Colors.white, size: 34),
                      Text('${state.credits}', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.burnt,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () => PaywallScreen.open(context),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Buy Credits', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 20),
                SegmentSelector(
                  label: 'History',
                  options: const ['Generations', 'Purchases'],
                  value: _tab == 0 ? 'Generations' : 'Purchases',
                  onChanged: (v) => setState(() => _tab = v == 'Generations' ? 0 : 1),
                ),
                const SizedBox(height: 14),
                if (state.accountError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(state.accountError!, style: const TextStyle(color: AppColors.muted)),
                  ),
                if (_tab == 0) ...[
                  if (gens.isEmpty) const _Empty('No generations yet'),
                  for (final g in gens)
                    _Row(
                      icon: g['kind'] == 'video' ? Icons.videocam_rounded : Icons.image_rounded,
                      title: (g['prompt'] ?? '').toString(),
                      subtitle: '${_date(g['created_at'].toString())} · ${_status(g['status'].toString())}',
                      amount: '-${g['cost']}',
                      negative: true,
                    ),
                ] else ...[
                  if (purchases.isEmpty) const _Empty('No purchases yet'),
                  for (final l in purchases)
                    _Row(
                      icon: l['kind'] == 'refund'
                          ? Icons.undo_rounded
                          : l['kind'] == 'trial'
                              ? Icons.card_giftcard_rounded
                              : Icons.shopping_bag_outlined,
                      title: (l['description'] ?? '').toString(),
                      subtitle: '${_date(l['created_at'].toString())} · balance ${l['balance_after']}',
                      amount: '+${l['delta']}',
                      negative: false,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _status(String s) => switch (s) {
        'completed' => 'Done',
        'failed' => 'Failed · refunded',
        _ => 'In progress',
      };
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Center(child: Text(text, style: const TextStyle(color: AppColors.muted))),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.subtitle, required this.amount, required this.negative});
  final IconData icon;
  final String title;
  final String subtitle;
  final String amount;
  final bool negative;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassPanel(
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          Text(amount,
              style: TextStyle(fontWeight: FontWeight.w800, color: negative ? AppColors.text : AppColors.amberLight)),
        ]),
      ),
    );
  }
}
