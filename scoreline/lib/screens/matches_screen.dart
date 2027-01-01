import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/fixtures.dart';
import '../models.dart';
import '../remote_settings.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'match_screen.dart';
import 'shell.dart';
import 'predictions_screen.dart';
import 'premium_screen.dart';

enum MatchFilter { all, live, favorites, upcoming, finished }

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});
  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  MatchFilter _filter = MatchFilter.all;
  int _day = 0; // -1 yesterday, 0 today, 1.. days ahead

  DateTime get _date {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + _day);
  }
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
      MatchFilter.favorites => s.followsGame(g) || s.hasMatchAlert(g.id),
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
    // Today: the live feeds plus scheduled fixtures they don't list yet. Other days: the schedule.
    final dayFixtures = s.fixtures.on(_date);
    final base = _day == 0 ? Fixtures.mergeDay(sc.games, dayFixtures) : dayFixtures;
    final all = base.where((g) => !hidden.contains(g.id)).toList();
    final shown = all.where((g) => _keep(s, g)).toList();
    final featuredIds = settings.featured.toSet();
    final featured = shown.where((g) => featuredIds.contains(g.id)).toList();

    // Group by the feed's league label, keeping feed order; groups with live games first.
    final groups = <String, List<Game>>{};
    for (final g in shown) {
      if (featuredIds.contains(g.id)) continue;
      groups.putIfAbsent(g.league, () => []).add(g);
    }
    // Within a competition: live first, then by kick-off time, finished last.
    int phase(Game g) => g.isLive ? 0 : (g.state == GameState.pre ? 1 : 2);
    for (final l in groups.values) {
      l.sort((a, b) {
        final p = phase(a) - phase(b);
        if (p != 0) return p;
        final ka = a.kickoff, kb = b.kickoff;
        if (ka == null || kb == null) return ka == null ? (kb == null ? 0 : 1) : -1;
        return ka.compareTo(kb);
      });
    }
    final entries = groups.entries.toList();
    int rank(List<Game> l) => l.any((g) => g.isLive) ? 0 : (l.any((g) => g.state == GameState.pre) ? 1 : 2);
    final followed = <String>{
      for (final e in entries)
        if (e.value.any(s.followsGame)) e.key,
    };
    // Followed teams first, then the admin's competition order, then live, upcoming, finished.
    final order = {for (var i = 0; i < settings.leagues.length; i++) settings.leagues[i].key: i};
    int pos(List<Game> l) => order[l.first.leagueKey] ?? 999;
    entries.sort((a, b) {
      final fa = followed.contains(a.key) ? 0 : 1, fb = followed.contains(b.key) ? 0 : 1;
      if (fa != fb) return fa - fb;
      final ra = rank(a.value), rb = rank(b.value);
      if (ra != rb) return ra - rb;
      return pos(a.value) - pos(b.value);
    });
    final liveCount = all.where((g) => g.isLive).length;

    final items = <Widget>[
      _header(s),
      if (_searching) _searchField(),
      if (settings.announcement.visible && s.dismissedAnnouncement != settings.announcement.id)
        _AnnouncementCard(a: settings.announcement, onClose: () => s.dismissAnnouncement(settings.announcement.id)),
      _days(s),
      _chips(liveCount),
      if (s.scores.games.any(s.canPredict) || s.predictions.isNotEmpty) const PredictionsBanner(),
      if (sc.delayed) _DelayedBanner(fetchedAt: sc.fetchedAt, failed: sc.lastFailed),
    ];
    if (_day == 0 && sc.loading && !sc.lastFailed && all.isEmpty) {
      items.add(const LoadingView());
    } else if (_day == 0 && sc.failedEmpty && all.isEmpty) {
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
        items.add(LeagueHeader(
          label: entries[i].key.isEmpty ? 'Other matches' : entries[i].key,
          badge: s.fixtures.leagueBadges[entries[i].value.first.leagueKey],
        ));
        for (final g in entries[i].value) {
          items.add(_card(s, g));
        }
        if (i == 0 || i % settings.bannerEveryGroups == 0) items.add(BannerSlot(key: ValueKey('ad-$i'), large: i > 0 && i % (settings.bannerEveryGroups * 2) == 0));
      }
    }
    items.add(const SizedBox(height: navClearance));

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.accent,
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
        favorite: s.followsGame(g),
        alert: s.hasMatchAlert(g.id),
        onTap: () => openGame(context, g),
      );

  Widget _header(AppState s) {
    final sc = s.scores;
    final t = sc.fetchedAt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: AppTitle())),
          const SizedBox(width: 8),
          SquareIcon(
            icon: _searching ? Icons.close_rounded : Icons.search_rounded,
            tooltip: 'Search',
            onTap: () => setState(() {
              _searching = !_searching;
              if (!_searching) _search.clear();
            }),
          ),
          const SizedBox(width: 8),
          if (s.premium || s.settings.premiumEnabled)
            _ProButton(active: s.premium)
          else
            SquareIcon(icon: Icons.emoji_events_rounded, tooltip: 'Leagues', onTap: () => s.setTab(1)),
        ]),
        const SizedBox(height: 6),
        Text(
          _day != 0
              ? '${dayLabel(_date)} · kick-off times in your time zone'
              : sc.loading
                  ? 'Loading live scores…'
                  : '${dayLabel(DateTime.now())}${t == null ? '' : ' · updated ${hhmm(t)}'}',
          style: TextStyle(color: C.muted2, fontWeight: FontWeight.w600, fontSize: 13),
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
          hintStyle: TextStyle(color: C.muted),
          prefixIcon: Icon(Icons.search_rounded, color: C.muted),
          filled: true,
          fillColor: C.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  /// Yesterday, Today, Tomorrow and the next days: tap to see that day's fixtures.
  Widget _days(AppState s) {
    final now = DateTime.now();
    String short(int d) {
      final day = DateTime(now.year, now.month, now.day + d);
      if (d >= -1 && d <= 1) return dayLabel(day);
      const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return '${names[day.weekday - 1]} ${day.day}';
    }

    return SizedBox(
      height: 42,
      child: ListView(
        key: const ValueKey('days'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
        children: [
          for (var d = -1; d <= 7; d++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                key: ValueKey('day$d'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() {
                  _day = d;
                  if (d != 0 && _filter == MatchFilter.live) _filter = MatchFilter.all;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _day == d ? C.lime : C.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _day == d ? C.lime : C.line),
                  ),
                  child: Text(short(d),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _day == d ? C.onLime : C.text)),
                ),
              ),
            ),
        ],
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
    if (feedEmpty && _day != 0) {
      return const MessageView(
        icon: Icons.event_busy_rounded,
        title: 'No big matches this day',
        body: 'Fixtures of the main competitions appear here with their kick-off times.',
      );
    }
    if (feedEmpty) {
      return const MessageView(
        icon: Icons.event_busy_rounded,
        title: 'No matches right now',
        body: 'There are no games on right now. Scores appear here as soon as matches kick off.',
      );
    }
    return switch (_filter) {
      MatchFilter.live =>
        const MessageView(icon: Icons.sports_soccer_rounded, title: 'No live matches right now', body: 'Check All for later kick-offs.'),
      MatchFilter.favorites => const MessageView(
          icon: Icons.star_outline_rounded,
          title: 'Your teams are not playing',
          body: 'Open a match and tap Follow, or the bell for alerts on one match.',
        ),
      _ => const MessageView(icon: Icons.event_busy_rounded, title: 'Nothing here right now'),
    };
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
        Icon(Icons.schedule_rounded, size: 16, color: C.amber),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${failed ? 'Connection lost. ' : ''}Scores may be delayed${t == null ? '' : ' · updated ${hhmm(t)}'}',
            style: TextStyle(fontSize: 12, color: C.amber, fontWeight: FontWeight.w600),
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
        gradient: LinearGradient(colors: [C.heroA, C.card]),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.campaign_rounded, color: C.accent, size: 20)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.title.isNotEmpty) Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (a.body.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(a.body, style: TextStyle(color: C.muted2, fontSize: 13, height: 1.35)),
            ],
            if (canOpen)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: C.accent),
                onPressed: () => launchUrl(link, mode: LaunchMode.externalApplication),
                child: const Text('Open', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
        IconButton(onPressed: onClose, tooltip: 'Dismiss', icon: Icon(Icons.close_rounded, size: 18, color: C.muted)),
      ]),
    );
  }
}

/// Gold "PRO" pill at the top: opens ScoreMate Premium (remove ads). Subscribers see a badge.
class _ProButton extends StatelessWidget {
  const _ProButton({required this.active});
  final bool active;
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: active ? 'ScoreMate Premium' : 'Remove ads',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => openPremium(context),
          child: Ink(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(colors: [Color(0xFFFFD66B), Color(0xFFF5A623)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: [BoxShadow(color: const Color(0xFFF5A623).withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 4))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.workspace_premium_rounded, size: 19, color: Color(0xFF3A2500)),
              const SizedBox(width: 4),
              Text(active ? 'PRO' : 'GO PRO',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, letterSpacing: 0.6, color: Color(0xFF3A2500))),
            ]),
          ),
        ),
      ),
    );
  }
}
