import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../remote_settings.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'match_screen.dart';
import 'shell.dart';

enum MatchFilter { all, live, favorites, upcoming, finished }

void openGame(BuildContext context, Game g) {
  Ads.onMatchOpened();
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => MatchScreen(gameId: g.id, initial: g)));
}

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});
  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  MatchFilter _filter = MatchFilter.all;
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _keep(AppState s, Game g) {
    final ok = switch (_filter) {
      MatchFilter.all => true,
      MatchFilter.live => g.isLive,
      MatchFilter.favorites => s.follows(g.home) || s.follows(g.away),
      MatchFilter.upcoming => g.state == GameState.pre,
      MatchFilter.finished => g.state == GameState.post,
    };
    if (!ok) return false;
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return g.home.toLowerCase().contains(q) || g.away.toLowerCase().contains(q) || g.league.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final sc = s.scores;
    final settings = s.settings;
    final hidden = settings.hidden.toSet();
    final all = sc.games.where((g) => !hidden.contains(g.id)).toList();
    final shown = all.where((g) => _keep(s, g)).toList();
    final featuredIds = settings.featured.toSet();
    final featured = shown.where((g) => featuredIds.contains(g.id)).toList();

    // Group by the feed's league label, keeping feed order; groups with live games first.
    final groups = <String, List<Game>>{};
    for (final g in shown) {
      if (featuredIds.contains(g.id)) continue;
      groups.putIfAbsent(g.league, () => []).add(g);
    }
    final entries = groups.entries.toList();
    int rank(List<Game> l) => l.any((g) => g.isLive) ? 0 : (l.any((g) => g.state == GameState.pre) ? 1 : 2);
    final followed = <String>{
      for (final e in entries)
        if (e.value.any((g) => s.follows(g.home) || s.follows(g.away))) e.key,
    };
    entries.sort((a, b) {
      final fa = followed.contains(a.key) ? 0 : 1, fb = followed.contains(b.key) ? 0 : 1;
      return fa != fb ? fa - fb : rank(a.value) - rank(b.value);
    });
    final liveCount = all.where((g) => g.isLive).length;

    final items = <Widget>[
      _header(s),
      if (_searching) _searchField(),
      if (settings.announcement.visible && s.dismissedAnnouncement != settings.announcement.id)
        _AnnouncementCard(a: settings.announcement, onClose: () => s.dismissAnnouncement(settings.announcement.id)),
      _chips(liveCount),
      if (sc.delayed) _DelayedBanner(fetchedAt: sc.fetchedAt, failed: sc.lastFailed),
    ];
    if (sc.loading && !sc.lastFailed) {
      items.add(const LoadingView());
    } else if (sc.failedEmpty) {
      items.add(const MessageView(
        icon: Icons.wifi_off_rounded,
        title: "Couldn't load scores",
        body: "Check your connection. We'll keep trying every few seconds.",
      ));
    } else if (shown.isEmpty) {
      items.add(_empty(all.isEmpty));
    } else {
      if (featured.isNotEmpty) {
        items.add(const LeagueHeader(label: 'Featured', icon: Icons.local_fire_department_rounded));
        for (final g in featured) {
          items.add(_card(s, g));
        }
      }
      for (var i = 0; i < entries.length; i++) {
        items.add(LeagueHeader(label: entries[i].key.isEmpty ? 'Other matches' : entries[i].key));
        for (final g in entries[i].value) {
          items.add(_card(s, g));
        }
        if (i == 0 || i % settings.bannerEveryGroups == 0) items.add(BannerSlot(key: ValueKey('ad-$i')));
      }
    }
    items.add(const SizedBox(height: navClearance));

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.lime,
        backgroundColor: C.card2,
        onRefresh: sc.refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: items),
      ),
    );
  }

  Widget _card(AppState s, Game g) => GameCard(
        key: ValueKey(g.id),
        game: g,
        delayed: s.scores.delayed,
        favorite: s.follows(g.home) || s.follows(g.away),
        onTap: () => openGame(context, g),
      );

  Widget _header(AppState s) {
    final league = s.scores.league;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: AppTitle()),
          SquareIcon(
            icon: _searching ? Icons.close_rounded : Icons.search_rounded,
            tooltip: 'Search',
            onTap: () => setState(() {
              _searching = !_searching;
              if (!_searching) _search.clear();
            }),
          ),
          const SizedBox(width: 8),
          SquareIcon(icon: Icons.emoji_events_rounded, tooltip: 'Choose league', onTap: () => s.setTab(1)),
        ]),
        const SizedBox(height: 10),
        InkWell(
          onTap: () => s.setTab(1),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(allLeagues[league] ?? league, style: const TextStyle(color: C.muted2, fontWeight: FontWeight.w600)),
              const Icon(Icons.expand_more_rounded, size: 18, color: C.muted2),
              if (league != 'all') ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => s.scores.setLeague('all'),
                  child: const Text('Show all', style: TextStyle(color: C.lime, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: TextField(
        controller: _search,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Search teams or competitions',
          hintStyle: const TextStyle(color: C.muted),
          prefixIcon: const Icon(Icons.search_rounded, color: C.muted),
          filled: true,
          fillColor: C.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  Widget _chips(int liveCount) {
    Widget chip(MatchFilter f, String label, {Widget? leading}) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: PillButton(
            label: label,
            leading: leading,
            outlined: true,
            selected: _filter == f,
            onTap: () => setState(() => _filter = f),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 14),
      child: Row(children: [
        chip(MatchFilter.all, 'All'),
        chip(MatchFilter.live, 'Live $liveCount', leading: const LiveDot()),
        chip(MatchFilter.favorites, '★ Following'),
        chip(MatchFilter.upcoming, 'Upcoming'),
        chip(MatchFilter.finished, 'Finished'),
      ]),
    );
  }

  Widget _empty(bool feedEmpty) {
    if (_search.text.trim().isNotEmpty) {
      return const MessageView(icon: Icons.search_off_rounded, title: 'No matches found', body: 'Try another team name.');
    }
    if (feedEmpty) {
      return const MessageView(
        icon: Icons.event_busy_rounded,
        title: 'No matches right now',
        body: 'There are no games in this competition at the moment. Scores appear here as soon as games are on.',
      );
    }
    return switch (_filter) {
      MatchFilter.live =>
        const MessageView(icon: Icons.sports_soccer_rounded, title: 'No live matches right now', body: 'Check All for later kick-offs.'),
      MatchFilter.favorites => const MessageView(
          icon: Icons.star_outline_rounded,
          title: 'Your teams are not playing',
          body: 'Open a match and tap the star to follow a team.',
        ),
      _ => const MessageView(icon: Icons.event_busy_rounded, title: 'Nothing here right now'),
    };
  }
}

/// "ScoreLine" with the lime second word.
class AppTitle extends StatelessWidget {
  const AppTitle({super.key});
  @override
  Widget build(BuildContext context) {
    const name = AppConfig.appName;
    final split = name.indexOf(RegExp(r'(?<=[a-z])[A-Z]'));
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: split > 0 ? name.substring(0, split) : name),
        if (split > 0) TextSpan(text: name.substring(split), style: const TextStyle(color: C.lime)),
      ]),
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8),
    );
  }
}

class _DelayedBanner extends StatelessWidget {
  const _DelayedBanner({required this.fetchedAt, required this.failed});
  final DateTime? fetchedAt;
  final bool failed;
  @override
  Widget build(BuildContext context) {
    final t = fetchedAt;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: C.amber.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(Icons.schedule_rounded, size: 16, color: C.amber),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${failed ? 'Connection lost. ' : ''}Scores may be delayed${t == null ? '' : ' · updated ${hhmm(t)}'}',
            style: const TextStyle(fontSize: 12, color: C.amber, fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.a, required this.onClose});
  final Announcement a;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final link = Uri.tryParse(a.link);
    final canOpen = link != null && link.scheme == 'https';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF1F3D17), C.card]),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.campaign_rounded, color: C.lime, size: 20)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.title.isNotEmpty) Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (a.body.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(a.body, style: const TextStyle(color: C.muted2, fontSize: 13, height: 1.35)),
            ],
            if (canOpen)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: C.lime),
                onPressed: () => launchUrl(link, mode: LaunchMode.externalApplication),
                child: const Text('Open', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
        IconButton(onPressed: onClose, tooltip: 'Dismiss', icon: const Icon(Icons.close_rounded, size: 18, color: C.muted)),
      ]),
    );
  }
}
