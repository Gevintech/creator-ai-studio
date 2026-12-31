import 'package:flutter/material.dart';

import '../admin_state.dart';
import '../backend.dart';
import '../theme.dart';
import 'widgets.dart';

/// Live matches from the main API plus today's games from the backup feed.
/// Feature (pinned on top, "big match" alerts) or hide, and send an alert.
class MatchesSection extends StatefulWidget {
  const MatchesSection({super.key, required this.compose});
  final void Function(LiveMatch m) compose;
  @override
  State<MatchesSection> createState() => _MatchesSectionState();
}

class _MatchesSectionState extends State<MatchesSection> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = AdminScope.of(context);
    final cfg = s.current;
    bool hit(String text) => _q.isEmpty || text.toLowerCase().contains(_q);
    final live = (s.primary?.matches ?? const <LiveMatch>[]).where((m) => hit('${m.home} ${m.away} ${m.league}')).toList();
    final backup = (s.feed?.games ?? const <Map<String, dynamic>>[]).where((g) => g['state'] != 'in' && hit('${g['home']} ${g['away']} ${g['league']}')).toList();
    final ids = {...?s.primary?.matches.map((m) => m.id), ...?s.feed?.games.map((g) => '${g['id']}')};
    final orphans = {...cfg.featured, ...cfg.hidden}.where((id) => !ids.contains(id)).toList();

    Widget actions(String id, {LiveMatch? m}) {
      final featured = cfg.featured.contains(id), hidden = cfg.hidden.contains(id);
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (m != null)
          IconButton(
            tooltip: 'Send alert',
            onPressed: () => widget.compose(m),
            icon: const Icon(Icons.campaign_rounded, color: C.muted2),
          ),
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
      ]);
    }

    return RefreshIndicator(
      onRefresh: () => Future.wait([s.checkPrimary(), s.checkFeed()]),
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search teams or competitions',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: C.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        Group(
          'Live now · main API',
          [
            if (live.isEmpty)
              ListTile(
                title: Text(s.checkingPrimary ? 'Loading…' : 'No live matches right now'),
                subtitle: const Text('Pull down to refresh', style: TextStyle(color: C.muted)),
              ),
            for (final m in live)
              ListTile(
                title: Text('${m.home} ${m.h}-${m.a} ${m.away}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: cfg.hidden.contains(m.id) ? C.dim : C.text)),
                subtitle: Text('${m.label} · ${m.league}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.lime, fontSize: 12)),
                trailing: actions(m.id, m: m),
              ),
          ],
          note: '★ Feature pins a match to the top of the app and sends its goals to everyone with "Big matches" alerts on. '
              '📣 sends your own message to people following the match. Save to apply features.',
        ),
        Group('Today · backup feed', [
          if (backup.isEmpty)
            ListTile(title: Text(s.checkingFeed ? 'Loading…' : 'No upcoming or finished games'), subtitle: const Text('Pull down to refresh', style: TextStyle(color: C.muted))),
          for (final g in backup.take(80))
            ListTile(
              title: Text('${g['home']} v ${g['away']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                '${g['state'] == 'post' ? '${g['home_score']}-${g['away_score']} FT' : g['status']} · ${g['league']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: C.muted, fontSize: 12),
              ),
              trailing: actions('${g['id']}'),
            ),
        ]),
        if (orphans.isNotEmpty)
          Group('Pinned or hidden, not in the feeds now', [
            for (final id in orphans)
              ListTile(
                title: Text('Match $id'),
                subtitle: Text(cfg.featured.contains(id) ? 'Featured' : 'Hidden', style: const TextStyle(color: C.muted)),
                trailing: TextButton(
                  onPressed: () {
                    if (cfg.featured.contains(id)) s.toggleInList('featured', id);
                    if (cfg.hidden.contains(id)) s.toggleInList('hidden', id);
                  },
                  child: const Text('Clear'),
                ),
              ),
          ]),
      ]),
    );
  }
}
