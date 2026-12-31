import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../admin_state.dart';
import '../remote_settings.dart';
import '../theme.dart';

// ---------- small building blocks ----------

class Group extends StatelessWidget {
  const Group(this.title, this.children, {super.key, this.note});
  final String title;
  final String? note;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700, color: C.muted)),
          ),
          Material(
            color: C.card,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(note!, style: const TextStyle(fontSize: 12, color: C.muted, height: 1.4)),
            ),
        ]),
      );
}

class Toggle extends StatelessWidget {
  const Toggle(this.label, this.value, this.onChanged, {super.key, this.sub});
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile(
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: C.muted, fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );
}

/// A text field that edits one draft key. Keeps its own controller in sync when the draft
/// changes from elsewhere (reload or discard).
class DraftField extends StatefulWidget {
  const DraftField(this.label, this.value, this.onChanged,
      {super.key, this.number = false, this.lines = 1, this.hint, this.help, this.mono = false});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool number;
  final int lines;
  final String? hint;
  final String? help;
  final bool mono;
  @override
  State<DraftField> createState() => _DraftFieldState();
}

class _DraftFieldState extends State<DraftField> {
  late final _c = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(DraftField old) {
    super.didUpdateWidget(old);
    if (widget.value != _c.text) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: TextField(
          controller: _c,
          onChanged: widget.onChanged,
          minLines: 1,
          maxLines: widget.lines,
          keyboardType: widget.number ? TextInputType.number : (widget.lines > 1 ? TextInputType.multiline : TextInputType.text),
          inputFormatters: widget.number ? [FilteringTextInputFormatter.digitsOnly] : null,
          style: widget.mono ? const TextStyle(fontFamily: 'monospace', fontSize: 13) : null,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            helperText: widget.help,
            helperMaxLines: 3,
            filled: true,
            fillColor: C.card2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
      );
}

class NumberStepper extends StatelessWidget {
  const NumberStepper(this.label, this.value, this.min, this.max, this.onChanged, {super.key, this.unit = '', this.sub});
  final String label;
  final String unit;
  final String? sub;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: C.muted, fontSize: 12)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Less', onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
          SizedBox(width: 56, child: Text('$value$unit', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
          IconButton(tooltip: 'More', onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_circle_outline_rounded, color: C.lime)),
        ]),
      );
}

int _int(String v) => int.tryParse(v) ?? 0;
String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

// ---------- Dashboard ----------

class DashboardSection extends StatefulWidget {
  const DashboardSection({super.key});
  @override
  State<DashboardSection> createState() => _DashboardSectionState();
}

class _DashboardSectionState extends State<DashboardSection> {
  String _league = 'all';
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final f = s.feed;
    Widget stat(String label, String value, {Color color = C.text}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 11, color: C.muted)),
            ]),
          ),
        );
    final health = f == null
        ? ('Checking…', C.muted)
        : !f.ok
            ? (f.status == 0 ? 'Unreachable' : 'Error ${f.status}', C.live)
            : f.stale
                ? ('Stale (cached)', C.amber)
                : ('Healthy', C.lime);
    return RefreshIndicator(
      onRefresh: () => s.checkFeed(_league),
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        if (cfg.maintenance || cfg.announcement.visible || cfg.minVersionCode > 0)
          Group('Live on phones', [
            if (cfg.maintenance)
              const ListTile(leading: Icon(Icons.construction_rounded, color: C.amber), title: Text('Maintenance mode is ON')),
            if (cfg.minVersionCode > 0)
              ListTile(leading: const Icon(Icons.system_update_rounded, color: C.amber), title: Text('Forced update below version code ${cfg.minVersionCode}')),
            if (cfg.announcement.visible)
              ListTile(leading: const Icon(Icons.campaign_rounded, color: C.lime), title: Text('Announcement: ${cfg.announcement.title}')),
          ]),
        Group('Scores feed', [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.circle, size: 10, color: health.$2),
                const SizedBox(width: 8),
                Expanded(child: Text(health.$1, style: TextStyle(fontWeight: FontWeight.w800, color: health.$2))),
                if (s.checkingFeed) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                stat('games', '${f?.games.length ?? '–'}'),
                const SizedBox(width: 8),
                stat('live now', '${f?.live ?? '–'}', color: C.lime),
                const SizedBox(width: 8),
                stat('response', f == null ? '–' : '${f.millis} ms'),
              ]),
              if (f?.error != null) ...[
                const SizedBox(height: 10),
                Text(f!.error!, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.live, fontSize: 12)),
              ],
              if (f != null && f.fetchedAt.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Feed fetched at ${f.fetchedAt}', style: const TextStyle(color: C.muted, fontSize: 12)),
              ],
            ]),
          ),
          ListTile(
            title: const Text('League to test'),
            trailing: DropdownButton<String>(
              value: _league,
              underline: const SizedBox(),
              items: [for (final e in allLeagues.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) {
                setState(() => _league = v ?? 'all');
                s.checkFeed(_league);
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.network_check_rounded, color: C.lime),
            title: const Text('Test feed now'),
            subtitle: Text(cfg.scoresUrl, style: const TextStyle(fontSize: 12, color: C.muted)),
            onTap: s.checkingFeed ? null : () => s.checkFeed(_league),
          ),
        ]),
        Group('Settings', [
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(s.saved?.exists == false ? 'Never saved: phones use built-in defaults' : 'Last saved ${s.saved?.updatedAt == null ? '' : _ago(s.saved!.updatedAt!)}'),
            subtitle: (s.saved?.updatedBy ?? '').isEmpty ? null : Text('by ${s.saved!.updatedBy}', style: const TextStyle(color: C.muted)),
          ),
          ListTile(
            leading: const Icon(Icons.timer_rounded),
            title: Text('Phones poll every ${cfg.safePollSeconds} s'),
            subtitle: Text('${cfg.leagues.length} leagues · ads ${cfg.adsEnabled ? 'on' : 'off'}', style: const TextStyle(color: C.muted)),
          ),
        ]),
      ]),
    );
  }
}

// ---------- Matches: feature or hide games from the live feed ----------

class MatchesSection extends StatelessWidget {
  const MatchesSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final games = s.feed?.games ?? const <Map<String, dynamic>>[];
    final ids = {for (final g in games) '${g['id']}'};
    final orphans = {...cfg.featured, ...cfg.hidden}.where((id) => !ids.contains(id)).toList();
    return RefreshIndicator(
      onRefresh: s.checkFeed,
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Group(
          'Games in the feed now',
          [
            if (games.isEmpty)
              ListTile(
                title: Text(s.checkingFeed ? 'Loading…' : 'No games in the feed right now'),
                subtitle: const Text('Pull down to refresh', style: TextStyle(color: C.muted)),
              ),
            for (final g in games) _GameRow(g: g),
          ],
          note: '★ Feature pins a game to the top of the app. 🚫 Hide removes it from the app. Save to apply.',
        ),
        if (orphans.isNotEmpty)
          Group(
            'Pinned or hidden, not in the feed',
            [
              for (final id in orphans)
                ListTile(
                  title: Text('Game $id'),
                  subtitle: Text(cfg.featured.contains(id) ? 'Featured' : 'Hidden', style: const TextStyle(color: C.muted)),
                  trailing: TextButton(
                    onPressed: () {
                      if (cfg.featured.contains(id)) s.toggleInList('featured', id);
                      if (cfg.hidden.contains(id)) s.toggleInList('hidden', id);
                    },
                    child: const Text('Clear'),
                  ),
                ),
            ],
          ),
      ]),
    );
  }
}

class _GameRow extends StatelessWidget {
  const _GameRow({required this.g});
  final Map<String, dynamic> g;
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final id = '${g['id']}';
    final state = '${g['state']}';
    final score = state == 'pre' ? '${g['status'] ?? ''}' : '${g['home_score']} – ${g['away_score']}  ${state == 'in' ? g['clock'] : 'FT'}';
    final featured = cfg.featured.contains(id), hidden = cfg.hidden.contains(id);
    return ListTile(
      title: Text('${g['home']} v ${g['away']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: hidden ? C.dim : C.text)),
      subtitle: Text('${g['league']}\n$score', maxLines: 2, style: TextStyle(color: state == 'in' ? C.lime : C.muted, fontSize: 12)),
      isThreeLine: true,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: featured ? 'Unfeature' : 'Feature',
          onPressed: () {
            if (hidden) s.toggleInList('hidden', id);
            s.toggleInList('featured', id);
          },
          icon: Icon(featured ? Icons.star_rounded : Icons.star_outline_rounded, color: featured ? C.lime : C.muted),
        ),
        IconButton(
          tooltip: hidden ? 'Unhide' : 'Hide',
          onPressed: () {
            if (featured) s.toggleInList('featured', id);
            s.toggleInList('hidden', id);
          },
          icon: Icon(hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: hidden ? C.live : C.muted),
        ),
      ]),
    );
  }
}

// ---------- Feed settings ----------

class FeedSection extends StatelessWidget {
  const FeedSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final urlOk = '${s.draft['scoresUrl']}'.trim().startsWith('https://');
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('Endpoint', [
        DraftField('Scores base URL', '${s.draft['scoresUrl'] ?? ''}', (v) => s.set('scoresUrl', v.trim()),
            mono: true, help: urlOk ? 'Phones call <url>/live?league=…' : 'Must start with https:// or the default is used.'),
        ListTile(
          leading: const Icon(Icons.restore_rounded),
          title: const Text('Reset to default URL'),
          onTap: () => s.set('scoresUrl', defaultScoresUrl),
        ),
        NumberStepper('Poll every', cfg.pollSeconds, 15, 120, (v) => s.set('pollSeconds', v),
            unit: ' s', sub: 'Never below 15 s. Each open phone makes one request per interval.'),
      ]),
      Group('Leagues tab', [
        ListTile(
          title: const Text('Default league'),
          subtitle: const Text('What a fresh install opens with', style: TextStyle(color: C.muted, fontSize: 12)),
          trailing: DropdownButton<String>(
            value: cfg.defaultLeague,
            underline: const SizedBox(),
            items: [
              for (final slug in ['all', ...cfg.leagues]) DropdownMenuItem(value: slug, child: Text(allLeagues[slug] ?? slug)),
            ],
            onChanged: (v) => s.set('defaultLeague', v),
          ),
        ),
        for (final e in allLeagues.entries)
          if (e.key != 'all')
            CheckboxListTile(
              value: cfg.leagues.contains(e.key),
              onChanged: (_) => s.toggleInList('leagues', e.key),
              title: Text(e.value),
              subtitle: Text(e.key, style: const TextStyle(color: C.muted, fontSize: 12, fontFamily: 'monospace')),
            ),
      ], note: 'Ticked leagues appear on the Leagues tab, in this order.'),
    ]);
  }
}

// ---------- Ads ----------

class AdsSection extends StatelessWidget {
  const AdsSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final on = cfg.adsEnabled;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('Switches', [
        Toggle('All ads', on, (v) => s.set('adsEnabled', v), sub: 'Master switch. Off hides every ad.'),
        Toggle('Banners', cfg.bannersEnabled, on ? (v) => s.set('bannersEnabled', v) : null, sub: 'Between match groups and on match pages'),
        Toggle('Full-screen ads', cfg.interstitialEnabled, on ? (v) => s.set('interstitialEnabled', v) : null, sub: 'Shown when opening a match'),
      ]),
      Group('Frequency', [
        NumberStepper('Full-screen ad every', cfg.interstitialEvery, 2, 50, (v) => s.set('interstitialEvery', v), unit: '', sub: 'matches opened'),
        NumberStepper('At least', cfg.interstitialGapMinutes, 1, 120, (v) => s.set('interstitialGapMinutes', v), unit: ' min', sub: 'between full-screen ads'),
        NumberStepper('Banner every', cfg.bannerEveryGroups, 1, 20, (v) => s.set('bannerEveryGroups', v), sub: 'league groups (plus one after the first)'),
      ], note: 'Google Play policy: keep full-screen ads infrequent and never during taps. Every 4 matches and 3 minutes apart is a safe start.'),
      Group('AdMob unit ids', [
        DraftField('Banner unit id', '${s.draft['bannerUnit'] ?? ''}', (v) => s.set('bannerUnit', v.trim()), mono: true, hint: 'ca-app-pub-…/…'),
        DraftField('Full-screen unit id', '${s.draft['interstitialUnit'] ?? ''}', (v) => s.set('interstitialUnit', v.trim()), mono: true, hint: 'ca-app-pub-…/…'),
        ListTile(
          leading: const Icon(Icons.science_rounded),
          title: const Text("Use Google's test ids"),
          onTap: () {
            s.set('bannerUnit', RemoteSettings.defaults.bannerUnit);
            s.set('interstitialUnit', RemoteSettings.defaults.interstitialUnit);
          },
        ),
      ], note: 'The AdMob app id is built into the APK; changing it needs a new release. Unit ids change here instantly.'),
    ]);
  }
}

// ---------- App: status, announcement, info, admins ----------

class AppSection extends StatelessWidget {
  const AppSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final a = cfg.announcement;
    final ad = (s.draft['announcement'] as Map?) ?? const {};
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('Announcement banner', [
        Toggle('Show announcement', a.active, (v) => s.setAnnouncement('active', v), sub: 'Top of the Matches screen; users can dismiss it'),
        DraftField('Title', '${ad['title'] ?? ''}', (v) => s.setAnnouncement('title', v)),
        DraftField('Message', '${ad['body'] ?? ''}', (v) => s.setAnnouncement('body', v), lines: 4),
        DraftField('Link (optional, https)', '${ad['link'] ?? ''}', (v) => s.setAnnouncement('link', v.trim()), mono: true),
        ListTile(
          leading: const Icon(Icons.restart_alt_rounded),
          title: const Text('Show again to everyone'),
          subtitle: const Text('New id, so users who dismissed it see it again', style: TextStyle(color: C.muted, fontSize: 12)),
          onTap: () => s.setAnnouncement('id', DateTime.now().millisecondsSinceEpoch.toString()),
        ),
      ]),
      Group('App status', [
        Toggle('Maintenance mode', cfg.maintenance, (v) => s.set('maintenance', v), sub: 'Blocks the app with a message'),
        DraftField('Maintenance message', '${s.draft['maintenanceMessage'] ?? ''}', (v) => s.set('maintenanceMessage', v), lines: 3),
        DraftField('Minimum version code', cfg.minVersionCode == 0 ? '' : '${cfg.minVersionCode}', (v) => s.set('minVersionCode', _int(v)),
            number: true, hint: '0 = off', help: 'Builds below this must update. ScoreLine release N has version code N + 2000.'),
        DraftField('Update message', '${s.draft['updateMessage'] ?? ''}', (v) => s.set('updateMessage', v), lines: 3),
      ]),
      Group('Info shown in the app', [
        DraftField('Support email', '${s.draft['supportEmail'] ?? ''}', (v) => s.set('supportEmail', v.trim())),
        DraftField('Privacy policy URL (optional)', '${s.draft['privacyUrl'] ?? ''}', (v) => s.set('privacyUrl', v.trim()),
            mono: true, help: 'Empty = the built-in policy screen'),
        DraftField('Share text', '${s.draft['shareText'] ?? ''}', (v) => s.set('shareText', v), lines: 3),
      ]),
      const _AdminsGroup(),
    ]);
  }
}

class _AdminsGroup extends StatefulWidget {
  const _AdminsGroup();
  @override
  State<_AdminsGroup> createState() => _AdminsGroupState();
}

class _AdminsGroupState extends State<_AdminsGroup> {
  final _uid = TextEditingController();
  @override
  void dispose() {
    _uid.dispose();
    super.dispose();
  }

  Future<void> _run(AdminState s, String uid, bool admin) async {
    final err = await s.setAdmin(uid, admin);
    if (!mounted) return;
    if (err == null && admin) _uid.clear();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? (admin ? 'Admin added' : 'Admin removed'))));
  }

  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final me = s.backend.uid;
    return Group('Admins', [
      for (final uid in s.adminList)
        ListTile(
          leading: const Icon(Icons.verified_user_rounded, color: C.lime),
          title: Text(uid, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          subtitle: uid == me ? const Text('You', style: TextStyle(color: C.muted)) : null,
          trailing: uid == me
              ? null
              : IconButton(tooltip: 'Remove admin', icon: const Icon(Icons.person_remove_rounded, color: C.live), onPressed: () => _run(s, uid, false)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 10),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _uid,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: InputDecoration(
                labelText: 'User id to add',
                filled: true,
                fillColor: C.card2,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Add admin',
            icon: const Icon(Icons.person_add_rounded, color: C.lime),
            onPressed: () {
              final v = _uid.text.trim();
              if (RegExp(r'^[A-Za-z0-9]{10,128}$').hasMatch(v)) _run(s, v, true);
            },
          ),
        ]),
      ),
    ], note: 'New admins sign up with email and password in the Firebase console (Authentication), open this app once to see their user id, and you add it here.');
  }
}

