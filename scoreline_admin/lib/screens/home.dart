import 'package:flutter/material.dart';

import '../admin_state.dart';
import '../backend.dart';
import '../theme.dart';
import 'sections.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.backend});
  final AdminBackend backend;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AdminState _state = AdminState(widget.backend)..load();
  int _tab = 0;

  static const _tabs = [
    (Icons.dashboard_rounded, 'Dashboard'),
    (Icons.sports_soccer_rounded, 'Matches'),
    (Icons.rss_feed_rounded, 'Feed'),
    (Icons.ads_click_rounded, 'Ads'),
    (Icons.tune_rounded, 'App'),
  ];

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context) async {
    final err = await _state.save();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ?? 'Saved. Phones pick up the change the next time ScoreLine opens or returns to the front.'),
      backgroundColor: err == null ? C.card2 : const Color(0xFF5A1D1D),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AdminScope(
      notifier: _state,
      child: Builder(builder: (context) {
        final s = AdminScope.of(context);
        return Scaffold(
          appBar: AppBar(
            backgroundColor: C.bg,
            title: Text(_tabs[_tab].$2, style: const TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              IconButton(tooltip: 'Reload', onPressed: s.loading ? null : s.load, icon: const Icon(Icons.refresh_rounded)),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'out') widget.backend.signOut();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(enabled: false, child: Text(widget.backend.email ?? '', style: const TextStyle(fontSize: 12))),
                  const PopupMenuItem(value: 'out', child: Text('Sign out')),
                ],
              ),
            ],
          ),
          body: s.loading && s.saved == null
              ? const Center(child: CircularProgressIndicator())
              : s.error != null && s.saved == null
                  ? _LoadError(message: s.error!, onRetry: s.load)
                  : IndexedStack(index: _tab, children: const [
                      DashboardSection(),
                      MatchesSection(),
                      FeedSection(),
                      AdsSection(),
                      AppSection(),
                    ]),
          bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
            if (s.dirty)
              Container(
                color: C.card2,
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                child: Row(children: [
                  const Icon(Icons.edit_note_rounded, color: C.amber),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Unsaved changes', style: TextStyle(fontWeight: FontWeight.w600))),
                  TextButton(onPressed: s.saving ? null : s.discard, child: const Text('Discard', style: TextStyle(color: C.muted2))),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: s.saving ? null : () => _save(context),
                    style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.bg, shape: const StadiumBorder()),
                    child: s.saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.bg))
                        : const Text('Save', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            NavigationBar(
              backgroundColor: C.card,
              indicatorColor: C.lime,
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (final t in _tabs)
                  NavigationDestination(icon: Icon(t.$1), selectedIcon: Icon(t.$1, color: C.bg), label: t.$2),
              ],
            ),
          ]),
        );
      }),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 48, color: C.amber),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: C.muted2)),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ]),
        ),
      );
}
