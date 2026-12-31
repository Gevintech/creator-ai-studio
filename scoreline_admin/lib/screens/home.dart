import 'package:flutter/material.dart';

import '../admin_state.dart';
import '../backend.dart';
import '../theme.dart';
import 'alerts.dart';
import 'dashboard.dart';
import 'matches.dart';
import 'push.dart';
import 'settings.dart';

/// Sections in the side menu, grouped by what they control.
const sections = <(String group, IconData icon, String title)>[
  ('Overview', Icons.dashboard_rounded, 'Dashboard'),
  ('Overview', Icons.sports_soccer_rounded, 'Live matches'),
  ('Notifications', Icons.send_rounded, 'Push notifications'),
  ('Notifications', Icons.notifications_active_rounded, 'Match alerts'),
  ('App', Icons.campaign_rounded, 'Content'),
  ('App', Icons.cloud_sync_rounded, 'Data sources'),
  ('App', Icons.emoji_events_rounded, 'Competitions'),
  ('App', Icons.ads_click_rounded, 'Ads'),
  ('App', Icons.health_and_safety_rounded, 'App status'),
  ('App', Icons.info_outline_rounded, 'Info & links'),
  ('Team', Icons.admin_panel_settings_rounded, 'Admins'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.backend});
  final AdminBackend backend;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AdminState _state = AdminState(widget.backend)..load();
  int _section = 0;
  PushPrefill _prefill = const PushPrefill();
  int _prefillVersion = 0;

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  void _open(int i) => setState(() => _section = i);

  void _compose(LiveMatch m) => setState(() {
        _prefill = PushPrefill(title: '${m.home} v ${m.away}', body: '${m.home} ${m.h}-${m.a} ${m.away}', target: 'match', targetId: m.id);
        _prefillVersion++;
        _section = 2;
      });

  Future<void> _save(BuildContext context) async {
    final err = await _state.save();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(err ?? 'Saved. Phones pick up the change the next time ScoreMate opens or returns to the front.'),
      backgroundColor: err == null ? C.card2 : const Color(0xFF5A1D1D),
    ));
  }

  Widget _menu(BuildContext context, {required bool inDrawer}) {
    final s = AdminScope.of(context);
    String? lastGroup;
    final items = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.sports_soccer_rounded, color: C.bg, size: 22),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ScoreMate Admin', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('Control centre', style: TextStyle(color: C.muted, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    ];
    for (var i = 0; i < sections.length; i++) {
      final (group, icon, title) = sections[i];
      if (group != lastGroup) {
        lastGroup = group;
        items.add(Padding(
          padding: const EdgeInsets.fromLTRB(28, 18, 16, 6),
          child: Text(group.toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700, color: C.muted)),
        ));
      }
      final badge = switch (i) {
        3 when !s.current.alertsEnabled => 'OFF',
        8 when s.current.maintenance => 'ON',
        _ => null,
      };
      items.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: ListTile(
          selected: _section == i,
          selectedTileColor: C.lime,
          selectedColor: C.bg,
          iconColor: C.muted2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: badge == null
              ? null
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(6)),
                  child: Text(badge, style: const TextStyle(color: C.bg, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
          onTap: () {
            _open(i);
            if (inDrawer) Navigator.of(context).pop();
          },
        ),
      ));
    }
    items.add(const Divider(height: 32));
    items.add(ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 28),
      leading: const Icon(Icons.logout_rounded, color: C.muted2),
      title: const Text('Sign out'),
      subtitle: Text(widget.backend.email ?? '', style: const TextStyle(color: C.muted, fontSize: 12)),
      onTap: widget.backend.signOut,
    ));
    return Material(
      color: C.card,
      child: SafeArea(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminScope(
      notifier: _state,
      child: Builder(builder: (context) {
        final s = AdminScope.of(context);
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final body = s.loading && s.saved == null
            ? const Center(child: CircularProgressIndicator())
            : s.error != null && s.saved == null
                ? _LoadError(message: s.error!, onRetry: s.load)
                : switch (_section) {
                    1 => MatchesSection(compose: _compose),
                    2 => PushSection(key: ValueKey(_prefillVersion), prefill: _prefill),
                    3 => const AlertsSection(),
                    4 => const ContentSection(),
                    5 => const SourcesSection(),
                    6 => const CompetitionsSection(),
                    7 => const AdsSection(),
                    8 => const StatusSection(),
                    9 => const InfoSection(),
                    10 => const AdminsSection(),
                    _ => DashboardSection(open: _open),
                  };
        final scaffold = Scaffold(
          drawer: wide ? null : Drawer(width: 300, child: _menu(context, inDrawer: true)),
          appBar: AppBar(
            backgroundColor: C.bg,
            title: Text(sections[_section].$3, style: const TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              IconButton(tooltip: 'Reload', onPressed: s.loading ? null : s.load, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          body: body,
          bottomNavigationBar: s.dirty
              ? SafeArea(
                  child: Container(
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
                )
              : null,
        );
        if (!wide) return scaffold;
        return Row(children: [SizedBox(width: 280, child: _menu(context, inDrawer: false)), Expanded(child: scaffold)]);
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
