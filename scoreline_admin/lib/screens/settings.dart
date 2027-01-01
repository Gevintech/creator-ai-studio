import 'package:flutter/material.dart';

import '../admin_state.dart';
import '../remote_settings.dart';
import '../theme.dart';
import 'widgets.dart';

// ---------- Content ----------

class ContentSection extends StatelessWidget {
  const ContentSection({super.key});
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
      ], note: 'For something urgent, also send a push from Push notifications.'),
      Group('Tabs and features', [
        Toggle('News tab', cfg.newsEnabled, (v) => s.set('newsEnabled', v), sub: 'Football headlines from the main API'),
        Toggle('Top players', cfg.playersEnabled, (v) => s.set('playersEnabled', v), sub: 'Most valuable players on the Leagues tab'),
        Toggle('Team logos', cfg.teamLogos, (v) => s.set('teamLogos', v), sub: 'Club crests from TheSportsDB, matched by team name'),
        DraftField('TheSportsDB API key', '${s.draft['logoApiKey'] ?? '123'}', (v) => s.set('logoApiKey', v.trim()), mono: true, hint: '123 (free)'),
      ], note: 'The free key 123 allows about 30 look-ups a minute per phone; each phone remembers the crests it found, so lists fill in within a few minutes the first time. TheSportsDB asks commercial apps to use a paid key.'),
    ]);
  }
}

// ---------- Data sources ----------

class SourcesSection extends StatelessWidget {
  const SourcesSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    final p = s.primary, f = s.feed;
    String health(int? status, String? error, int? millis, bool ok) =>
        ok ? 'Working · ${millis ?? 0} ms' : (status == null ? 'Not tested' : (status == 0 ? 'Unreachable${error == null ? '' : ''}' : 'Error $status'));
    final apiOk = '${s.draft['apiUrl']}'.trim().startsWith('https://');
    final backupOk = '${s.draft['scoresUrl']}'.trim().startsWith('https://');
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('Main football API', [
        DraftField('Main API URL', '${s.draft['apiUrl'] ?? ''}', (v) => s.set('apiUrl', v.trim()),
            mono: true, help: apiOk ? 'Live scores, match details, tables, teams, players and news.' : 'Must start with https:// or the default is used.'),
        ListTile(
          leading: Icon(Icons.circle, size: 12, color: p == null ? C.muted : (p.ok ? C.lime : C.live)),
          title: Text(health(p?.status, p?.error, p?.millis, p?.ok ?? false)),
          subtitle: p == null ? null : Text('${p.matches.length} live matches', style: const TextStyle(color: C.muted, fontSize: 12)),
          trailing: TextButton(onPressed: s.checkingPrimary ? null : s.checkPrimary, child: const Text('Test')),
        ),
        ListTile(leading: const Icon(Icons.restore_rounded), title: const Text('Reset to default'), onTap: () => s.set('apiUrl', defaultApiUrl)),
      ]),
      Group('Backup feed', [
        Toggle('Use the backup', cfg.backupEnabled, (v) => s.set('backupEnabled', v),
            sub: 'Takes over when the main API fails, and adds today\'s upcoming and finished games'),
        DraftField('Backup URL', '${s.draft['scoresUrl'] ?? ''}', (v) => s.set('scoresUrl', v.trim()),
            mono: true, help: backupOk ? 'Phones call <url>/live?league=all' : 'Must start with https:// or the default is used.'),
        ListTile(
          leading: Icon(Icons.circle, size: 12, color: f == null ? C.muted : (f.ok ? (f.stale ? C.amber : C.lime) : C.live)),
          title: Text(f != null && f.ok && f.stale ? 'Working, but serving a cached copy' : health(f?.status, f?.error, f?.millis, f?.ok ?? false)),
          subtitle: f == null ? null : Text('${f.games.length} games today · ${f.live} live', style: const TextStyle(color: C.muted, fontSize: 12)),
          trailing: TextButton(onPressed: s.checkingFeed ? null : () => s.checkFeed(), child: const Text('Test')),
        ),
        ListTile(leading: const Icon(Icons.restore_rounded), title: const Text('Reset to default'), onTap: () => s.set('scoresUrl', defaultScoresUrl)),
      ]),
      Group('Refresh', [
        NumberStepper('Phones refresh every', cfg.pollSeconds, 15, 120, (v) => s.set('pollSeconds', v),
            unit: ' s', sub: 'Never below 15 s. Each open phone makes one request per interval.'),
      ]),
    ]);
  }
}

// ---------- Competitions ----------

class CompetitionsSection extends StatefulWidget {
  const CompetitionsSection({super.key});
  @override
  State<CompetitionsSection> createState() => _CompetitionsSectionState();
}

class _CompetitionsSectionState extends State<CompetitionsSection> {
  final _key = TextEditingController();
  final _name = TextEditingController();
  final _country = TextEditingController();
  final Map<String, int> _checked = {};

  @override
  void dispose() {
    for (final c in [_key, _name, _country]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _test(AdminState s, String key) async {
    final n = await s.backend.checkTable(s.current.apiUrl, key);
    if (mounted) setState(() => _checked[key] = n);
  }

  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final leagues = s.current.leagues;
    InputDecoration dec(String label, {String? hint}) => InputDecoration(
          labelText: label,
          hintText: hint,
          isDense: true,
          filled: true,
          fillColor: C.card2,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        );
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('On the Leagues tab (${leagues.length})', [
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorder: s.moveLeague,
          children: [
            for (var i = 0; i < leagues.length; i++)
              ListTile(
                key: ValueKey(leagues[i].key),
                leading: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_indicator_rounded, color: C.muted)),
                title: Text(leagues[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${leagues[i].country.isEmpty ? '' : '${leagues[i].country} · '}${leagues[i].key}'
                  '${_checked[leagues[i].key] == null ? '' : (_checked[leagues[i].key]! > 0 ? ' · ✓ ${_checked[leagues[i].key]} teams' : ' · ✗ no table')}',
                  style: TextStyle(color: (_checked[leagues[i].key] ?? 1) == 0 ? C.live : C.muted, fontSize: 12),
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Test table', onPressed: () => _test(s, leagues[i].key), icon: const Icon(Icons.table_chart_outlined, color: C.muted2)),
                  IconButton(tooltip: 'Remove', onPressed: () => s.removeLeague(leagues[i].key), icon: const Icon(Icons.remove_circle_outline_rounded, color: C.live)),
                ]),
              ),
          ],
        ),
      ], note: 'Drag to reorder. The same order is used for match groups on the Matches tab.'),
      Group('Add a competition', [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            TextField(controller: _key, onChanged: (_) => setState(() {}), decoration: dec('Table key', hint: 'e.g. ScotlandPremiership')),
            const SizedBox(height: 8),
            TextField(controller: _name, onChanged: (_) => setState(() {}), decoration: dec('Name shown in the app', hint: 'e.g. Premiership')),
            const SizedBox(height: 8),
            TextField(controller: _country, decoration: dec('Country (optional)')),
            const SizedBox(height: 10),
            Row(children: [
              OutlinedButton(
                onPressed: RegExp(r'^[A-Za-z0-9]{3,80}$').hasMatch(_key.text.trim()) ? () => _test(s, _key.text.trim()) : null,
                child: Text(_checked[_key.text.trim()] == null ? 'Test' : (_checked[_key.text.trim()]! > 0 ? '✓ ${_checked[_key.text.trim()]} teams' : '✗ No table')),
              ),
              const Spacer(),
              FilledButton(
                onPressed: RegExp(r'^[A-Za-z0-9]{3,80}$').hasMatch(_key.text.trim()) && _name.text.trim().isNotEmpty
                    ? () {
                        s.addLeague(_key.text.trim(), _name.text.trim(), _country.text.trim());
                        _key.clear();
                        _name.clear();
                        _country.clear();
                        setState(() {});
                      }
                    : null,
                child: const Text('Add'),
              ),
            ]),
          ]),
        ),
      ], note: 'The key is the competition id from the API\'s /table/{key}, e.g. EnglandPremierLeague. The "key" of each league in /live works too.'),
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
        Toggle('Large ads (300x250)', cfg.bigAdsEnabled, on ? (v) => s.set('bigAdsEnabled', v) : null, sub: 'In match summary, news and articles; earn more than small banners'),
        Toggle('Full-screen ads', cfg.interstitialEnabled, on ? (v) => s.set('interstitialEnabled', v) : null, sub: 'Shown when opening a match'),
        Toggle('Rewarded videos', cfg.rewardedEnabled, on ? (v) => s.set('rewardedEnabled', v) : null,
            sub: 'Users watch a video to unlock a match\'s line-ups, stats, commentary and H2H (24 h), or for an ad-free time'),
        Toggle('App-open ads', cfg.appOpenEnabled, on ? (v) => s.set('appOpenEnabled', v) : null, sub: 'When someone comes back to the app after a while'),
      ]),
      Group('ScoreMate Premium', [
        Toggle('Offer Premium (remove ads)', cfg.premiumEnabled, (v) => s.set('premiumEnabled', v),
            sub: 'Shows "Remove ads" in More. Subscribers keep Premium either way.'),
      ], note: 'Subscription scoremate_premium: monthly, and yearly with a 7-day free trial. Prices are set in Play Console → Monetize → Subscriptions.'),
      Group('Frequency', [
        NumberStepper('Full-screen ad every', cfg.interstitialEvery, 2, 50, (v) => s.set('interstitialEvery', v), unit: '', sub: 'matches opened'),
        NumberStepper('At least', cfg.interstitialGapMinutes, 1, 120, (v) => s.set('interstitialGapMinutes', v), unit: ' min', sub: 'between full-screen ads'),
        Toggle('Ads while navigating', cfg.navAdsEnabled, on ? (v) => s.set('navAdsEnabled', v) : null, sub: 'Footer tabs: a watch-video offer, then a normal full-screen ad, in turn'),
        NumberStepper('Navigation ad every', cfg.navAdEvery, 2, 30, (v) => s.set('navAdEvery', v), unit: '', sub: 'footer tab changes'),
        NumberStepper('Navigation ads at least', cfg.navAdGapMinutes, 1, 120, (v) => s.set('navAdGapMinutes', v), unit: ' min', sub: 'after any full-screen ad'),
        NumberStepper('Reward: all match details for', cfg.unlockAllMinutes, 15, 1440, (v) => s.set('unlockAllMinutes', v), unit: ' min', sub: 'after watching from the offer'),
        Toggle('Offer unlock video on locked tabs', cfg.autoUnlock, on ? (v) => s.set('autoUnlock', v) : null, sub: 'Opening Line-ups/Stats/H2H pops up the offer; the video starts on tap'),
        NumberStepper('Banner every', cfg.bannerEveryGroups, 1, 20, (v) => s.set('bannerEveryGroups', v), sub: 'league groups (plus one after the first)'),
        NumberStepper('App-open ad at most every', cfg.appOpenGapMinutes, 1, 240, (v) => s.set('appOpenGapMinutes', v), unit: ' min', sub: 'and never within 2 min of another full-screen ad'),
        NumberStepper('Ad-free time per video', cfg.adFreeMinutes, 0, 1440, (v) => s.set('adFreeMinutes', v), unit: ' min', sub: '0 hides "Watch a video, no ads" in More'),
      ], note: 'Google Play policy: keep full-screen ads infrequent and never during taps. Rewarded videos are always the user\'s choice.'),
      Group('AdMob unit ids', [
        DraftField('Banner unit id', '${s.draft['bannerUnit'] ?? ''}', (v) => s.set('bannerUnit', v.trim()), mono: true, hint: 'ca-app-pub-…/…'),
        DraftField('Full-screen unit id', '${s.draft['interstitialUnit'] ?? ''}', (v) => s.set('interstitialUnit', v.trim()), mono: true, hint: 'ca-app-pub-…/…'),
        DraftField('Rewarded unit id', '${s.draft['rewardedUnit'] ?? ''}', (v) => s.set('rewardedUnit', v.trim()), mono: true, hint: 'ca-app-pub-…/…'),
        DraftField('Rewarded interstitial unit id', '${s.draft['rewardedInterstitialUnit'] ?? ''}', (v) => s.set('rewardedInterstitialUnit', v.trim()),
            mono: true, hint: 'ca-app-pub-…/…'),
        DraftField('App-open unit id', '${s.draft['appOpenUnit'] ?? ''}', (v) => s.set('appOpenUnit', v.trim()), mono: true, hint: 'ca-app-pub-…/…'),
        ListTile(
          leading: const Icon(Icons.restore_rounded),
          title: const Text("Use ScoreMate's AdMob ids"),
          onTap: () {
            const d = RemoteSettings.defaults;
            s.set('bannerUnit', d.bannerUnit);
            s.set('interstitialUnit', d.interstitialUnit);
            s.set('rewardedUnit', d.rewardedUnit);
            s.set('rewardedInterstitialUnit', d.rewardedInterstitialUnit);
            s.set('appOpenUnit', d.appOpenUnit);
          },
        ),
      ], note: 'The AdMob app id is built into the app; changing it needs a new release. Unit ids change here instantly. Google test ids are ignored.'),
    ]);
  }
}


// ---------- App status ----------

class StatusSection extends StatelessWidget {
  const StatusSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('Maintenance', [
        Toggle('Maintenance mode', cfg.maintenance, (v) => s.set('maintenance', v), sub: 'Blocks the app with a message'),
        DraftField('Maintenance message', '${s.draft['maintenanceMessage'] ?? ''}', (v) => s.set('maintenanceMessage', v), lines: 3),
      ]),
      Group('Force update', [
        DraftField('Minimum version code', cfg.minVersionCode == 0 ? '' : '${cfg.minVersionCode}', (v) => s.set('minVersionCode', toInt(v)),
            number: true, hint: '0 = off', help: 'Builds below this must update. ScoreMate release N has version code N + 2000.'),
        DraftField('Update message', '${s.draft['updateMessage'] ?? ''}', (v) => s.set('updateMessage', v), lines: 3),
      ]),
    ]);
  }
}

// ---------- Info ----------

class InfoSection extends StatelessWidget {
  const InfoSection({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Group('Shown in the app', [
        DraftField('Support email', '${s.draft['supportEmail'] ?? ''}', (v) => s.set('supportEmail', v.trim())),
        DraftField('Privacy policy URL (optional)', '${s.draft['privacyUrl'] ?? ''}', (v) => s.set('privacyUrl', v.trim()),
            mono: true, help: 'Empty = the built-in policy screen'),
        DraftField('Share text', '${s.draft['shareText'] ?? ''}', (v) => s.set('shareText', v), lines: 3),
      ]),
    ]);
  }
}

// ---------- Admins ----------

class AdminsSection extends StatefulWidget {
  const AdminsSection({super.key});
  @override
  State<AdminsSection> createState() => _AdminsSectionState();
}

class _AdminsSectionState extends State<AdminsSection> {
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
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [Group('Admins', [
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
    ], note: 'New admins sign up with email and password in the Firebase console (Authentication), open this app once to see their user id, and you add it here.')]);
  }
}

