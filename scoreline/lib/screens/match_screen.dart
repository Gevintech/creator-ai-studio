import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../models.dart';
import 'predictions_screen.dart';
import 'premium_screen.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'alerts.dart';
import 'league_screen.dart';
import 'team_screen.dart';

void openGame(BuildContext context, Game g) {
  Ads.onMatchOpened();
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => MatchScreen(gameId: g.id, initial: g)));
}

void openGameById(BuildContext context, String id) {
  final g = AppScope.read(context).scores.byId(id);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => MatchScreen(gameId: id, initial: g)));
}

/// One match: header with score and tabs for summary, line-ups, stats, commentary,
/// head-to-head and table. Details come from the main API; games that only exist in
/// the backup feed show the score and status.
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.gameId, this.initial});
  final String gameId;
  final Game? initial;
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  MatchDetail? _detail;
  Object? _error;
  bool _loading = false;
  Timer? _timer;

  bool get _hasDetails => widget.initial == null || widget.initial!.isPrimary;

  @override
  void initState() {
    super.initState();
    Ads.changes.addListener(_adsChanged);
    if (_hasDetails) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        final g = _game(AppScope.read(context));
        if (g != null && g.isLive && mounted) _load(force: true);
      });
    }
  }

  @override
  void dispose() {
    Ads.changes.removeListener(_adsChanged);
    _timer?.cancel();
    super.dispose();
  }

  void _adsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool force = false}) async {
    if (_loading) return;
    setState(() => _loading = true);
    final api = AppScope.read(context).api;
    try {
      var d = await api.match(widget.gameId, force: force);
      try {
        final c = await api.commentary(widget.gameId, force: force);
        d = d.withCommentary(c);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _detail = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Live score from the poller wins over the (slower) detail copy.
  Game? _game(AppState s) => s.scores.byId(widget.gameId) ?? _detail?.game ?? widget.initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = _game(s);
    final d = _detail;
    if (g == null) {
      return Scaffold(
        appBar: detailBar(context, 'Match'),
        body: _error != null ? Center(child: ErrorRetry(error: _error!, onRetry: _load)) : const LoadingView(),
      );
    }
    final table = g.leagueKey.isNotEmpty;
    final tabs = <String>[
      'Summary',
      if (d != null && !d.lineups.isEmpty) 'Line-ups',
      if (d != null && d.stats.isNotEmpty) 'Stats',
      if (d != null && d.ticker.isNotEmpty) 'Commentary',
      if (d != null && (d.hasH2H || d.homeForm.isNotEmpty || d.homeRecent.isNotEmpty)) 'H2H',
      if (table) 'Table',
    ];
    final alertOn = s.hasMatchAlert(g.id);
    return DefaultTabController(
      key: ValueKey(tabs.join('|')),
      length: tabs.length,
      child: Scaffold(
        appBar: detailBar(context, g.league.isEmpty ? 'Match' : g.league, actions: [
          if (g.isPrimary && g.state != GameState.post && s.settings.alertsEnabled)
            IconButton(
              tooltip: alertOn ? 'Alerts on' : 'Get alerts for this match',
              icon: Icon(alertOn ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                  color: alertOn ? C.accent : C.text),
              onPressed: () => toggleMatchAlert(context, g),
            ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share_rounded, size: 21),
            onPressed: () {
              Ads.skipNextAppOpen();
              SharePlus.instance.share(ShareParams(text: _shareText(g)));
            },
          ),
        ]),
        body: NestedScrollView(
          headerSliverBuilder: (_, _) => [
            SliverToBoxAdapter(child: _Hero(game: g, detail: d, delayed: s.scores.delayed && g.isLive)),
            if (tabs.length > 1)
              SliverPersistentHeader(pinned: true, delegate: _TabsHeader(PillTabBar(tabs: tabs))),
          ],
          body: TabBarView(children: [
            for (final t in tabs)
              if (const {'Line-ups', 'Stats', 'Commentary', 'H2H'}.contains(t) && !Ads.isUnlocked(g.id))
                _LockedTab(matchId: g.id, what: t, tabIndex: tabs.indexOf(t))
              else
                switch (t) {
                'Line-ups' => _LineupsTab(detail: d!),
                'Stats' => _StatsTab(detail: d!),
                'Commentary' => _CommentaryTab(detail: d!),
                'H2H' => _H2HTab(detail: d!),
                'Table' => _TableTab(game: g),
                _ => _SummaryTab(game: g, detail: d, loading: _loading && d == null, error: d == null ? _error : null, onRetry: _load, hasDetails: _hasDetails),
              },
          ]),
        ),
      ),
    );
  }

  String _shareText(Game g) {
    final score = g.hasScore ? '${g.home} ${g.homeScore}-${g.awayScore} ${g.away}' : '${g.home} vs ${g.away}';
    final when = g.isLive ? ' (${g.label})' : (g.state == GameState.post ? ' (FT)' : '');
    return '$score$when · ${g.league}\nFollow it live on ${AppConfig.appName}: ${AppConfig.playStoreUrl}';
  }
}

/// Match details behind a short rewarded video (24 h per match). Score, events and
/// the table stay free; Premium unlocks everything.
class _LockedTab extends StatefulWidget {
  const _LockedTab({required this.matchId, required this.what, required this.tabIndex});
  final String matchId;
  final String what;
  final int tabIndex;
  @override
  State<_LockedTab> createState() => _LockedTabState();
}

/// When the tab comes into view, the watch-video offer pops up (the video starts on tap);
/// the button stays for anyone who said no thanks or when no ad was ready.
class _LockedTabState extends State<_LockedTab> {
  TabController? _tabs;

  String get matchId => widget.matchId;
  String get what => widget.what;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = DefaultTabController.maybeOf(context);
    if (c != _tabs) {
      _tabs?.removeListener(_check);
      _tabs = c?..addListener(_check);
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  void _check() {
    final c = _tabs;
    if (!mounted || c == null || c.indexIsChanging || c.index != widget.tabIndex) return;
    Ads.autoUnlock(context, matchId, what);
  }

  @override
  void dispose() {
    _tabs?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line)),
        child: Column(children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(color: C.lime, shape: BoxShape.circle),
            child: Icon(Icons.play_arrow_rounded, size: 34, color: C.onLime),
          ),
          const SizedBox(height: 14),
          Text('Unlock $what', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Watch a short video to see line-ups, stats, commentary and head-to-head for this match for 24 hours.',
              textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.4)),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Ads.unlockMatch(matchId),
              style: FilledButton.styleFrom(
                  backgroundColor: C.lime, foregroundColor: C.onLime, padding: const EdgeInsets.symmetric(vertical: 14), shape: const StadiumBorder()),
              icon: const Icon(Icons.smart_display_rounded),
              label: const Text('Watch video to unlock', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
          if (s.settings.premiumEnabled) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => openPremium(context),
              child: Text('Or go Premium: everything unlocked, no ads', style: TextStyle(color: C.accent, fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
      ),
    ]);
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader(this.bar);
  final PillTabBar bar;
  @override
  double get minExtent => 56;
  @override
  double get maxExtent => 56;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      Container(color: C.bg, padding: const EdgeInsets.only(bottom: 6), child: bar);
  @override
  bool shouldRebuild(_TabsHeader old) => old.bar.tabs.join() != bar.tabs.join();
}

class _Hero extends StatelessWidget {
  const _Hero({required this.game, required this.detail, required this.delayed});
  final Game game;
  final MatchDetail? detail;
  final bool delayed;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = game;
    final goals = detail?.events.where((e) => e.isGoal).toList() ?? const <MatchEvent>[];
    Widget team(String name, String id, Side side) {
      final following = s.followsTeam(id, name);
      final form = side == Side.home ? (detail?.homeForm ?? '') : (detail?.awayForm ?? '');
      final scorers = goals.where((e) => e.side == side).map((e) => "${e.player.split(' ').last} ${e.minute}'").toList();
      return Expanded(
        child: Column(children: [
          InkWell(
            borderRadius: BorderRadius.circular(40),
            onTap: id.isEmpty ? null : () => openTeam(context, id, name),
            child: Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Colors.white.withValues(alpha: C.light ? 0.9 : 0.10), Colors.white.withValues(alpha: 0)]),
              ),
              child: TeamBadge(name: name, size: 66),
            ),
          ),
          const SizedBox(height: 6),
          Text(name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -0.2)),
          if (form.isNotEmpty) ...[const SizedBox(height: 7), FormDots(form: form)],
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => toggleFollow(context, id, name),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: following ? C.lime : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: following ? C.lime : C.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(following ? Icons.star_rounded : Icons.star_outline_rounded, size: 15, color: following ? C.onLime : C.muted2),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(following ? 'Following' : 'Follow',
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: following ? C.onLime : C.muted2)),
                ),
              ]),
            ),
          ),
          if (scorers.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final sc in scorers.take(6))
              Text(sc, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: C.muted2, height: 1.4)),
          ],
        ]),
      );
    }

    final k = g.kickoff;
    final pill = switch (g.state) {
      GameState.live => g.label,
      GameState.post => g.label,
      GameState.pre => k != null ? '${dayLabel(k)} · ${hhmm(k)}' : (g.status.isEmpty ? 'Not started' : g.status),
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(colors: [C.heroA, C.heroB], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: C.border.withValues(alpha: 0.5)),
        boxShadow: [BoxShadow(color: C.shadow, blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: CustomPaint(
        painter: _FloodlightPainter(light: C.light),
        child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 18),
      child: Column(children: [
        if (detail?.round.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(detail!.round, style: TextStyle(fontSize: 12, color: C.muted2, fontWeight: FontWeight.w600)),
          ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          team(g.home, g.homeId, Side.home),
          SizedBox(
            width: 112,
            child: Column(children: [
              const SizedBox(height: 12),
              Text(
                g.hasScore ? '${g.homeScore} - ${g.awayScore}' : 'vs',
                style: TextStyle(
                  fontSize: g.hasScore ? 38 : 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  color: g.hasScore ? C.text : C.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: g.isLive ? (delayed ? C.amber : C.lime) : C.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (g.isLive && !delayed) ...[LiveDot(color: C.onLime, size: 6), const SizedBox(width: 6)],
                  Flexible(
                    child: Text(delayed ? '$pill · delayed' : pill,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: g.isLive ? C.onLime : C.muted2)),
                  ),
                ]),
              ),
              if (g.homeRed + g.awayRed > 0) ...[
                const SizedBox(height: 10),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < g.homeRed; i++) const Padding(padding: EdgeInsets.all(2), child: RedCardIcon()),
                  const SizedBox(width: 14),
                  for (var i = 0; i < g.awayRed; i++) const Padding(padding: EdgeInsets.all(2), child: RedCardIcon()),
                ]),
              ],
            ]),
          ),
          team(g.away, g.awayId, Side.away),
        ]),
      ]),
        ),
      ),
    );
  }
}

/// Stadium-night backdrop for the match header: two floodlight glows and sweeping lines.
class _FloodlightPainter extends CustomPainter {
  const _FloodlightPainter({required this.light});
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = light ? Colors.white : const Color(0xFFD9FF8A);
    for (final c in [Offset(size.width * 0.12, -size.height * 0.15), Offset(size.width * 0.88, -size.height * 0.15)]) {
      canvas.drawCircle(
        c,
        size.width * 0.55,
        Paint()
          ..shader = RadialGradient(colors: [glow.withValues(alpha: light ? 0.55 : 0.10), glow.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: size.width * 0.55)),
      );
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = (light ? Colors.black : Colors.white).withValues(alpha: light ? 0.035 : 0.045);
    for (var i = 0; i < 9; i++) {
      final y = size.height * (0.35 + i * 0.09);
      final path = Path()
        ..moveTo(size.width * 0.45, size.height + 10)
        ..quadraticBezierTo(size.width * 0.8, y, size.width + 10, y - size.height * 0.25);
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(_FloodlightPainter old) => old.light != light;
}

// ---------- Summary ----------

class _SummaryTab extends StatelessWidget {
  const _SummaryTab({required this.game, required this.detail, required this.loading, required this.error, required this.onRetry, required this.hasDetails});
  final Game game;
  final MatchDetail? detail;
  final bool loading;
  final Object? error;
  final VoidCallback onRetry;
  final bool hasDetails;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final g = game;
    final timeline = <Widget>[];
    if (d != null) {
      final items = <(int, Widget)>[];
      for (final e in d.events) {
        items.add((e.sortMinute, _EventRow(event: e)));
      }
      for (final sub in d.substitutions) {
        final m = int.tryParse(sub.minute.split('+').first) ?? 0;
        items.add((m * 100 + 1, _SubRow(sub: sub)));
      }
      items.sort((a, b) => a.$1.compareTo(b.$1));
      var htAdded = false;
      for (final it in items) {
        if (!htAdded && it.$1 > 4599 && (g.state == GameState.post || g.status.toUpperCase() == 'HT' || items.last.$1 > 4599)) {
          timeline.add(_PhaseRow(label: 'Half-time'));
          htAdded = true;
        }
        timeline.add(it.$2);
      }
      if (g.state == GameState.post && items.isNotEmpty) timeline.add(_PhaseRow(label: 'Full-time · ${g.homeScore} - ${g.awayScore}'));
    }
    final k = g.kickoff;
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      if (loading) const LoadingView(),
      if (error != null) ErrorRetry(error: error!, onRetry: onRetry),
      PredictCard(game: g),
      if (timeline.isNotEmpty) SectionCard(title: 'Match events', child: Column(children: timeline)),
      if (d != null && timeline.isEmpty && g.state != GameState.pre)
        SectionCard(
          title: 'Match events',
          child: Text('No goals or cards yet.', style: TextStyle(color: C.muted)),
        ),
      const BannerSlot(large: true),
      SectionCard(
        title: 'Match info',
        child: Column(children: [
          if (g.league.isNotEmpty) InfoRow(icon: Icons.emoji_events_outlined, label: 'Competition', value: g.league),
          if (k != null) InfoRow(icon: Icons.event_rounded, label: 'Kick-off', value: '${dayLabel(k)}, ${hhmm(k)}'),
          if (d?.venue.isNotEmpty ?? false) InfoRow(icon: Icons.stadium_outlined, label: 'Stadium', value: d!.venue),
          if (d?.referee.isNotEmpty ?? false) InfoRow(icon: Icons.sports_rounded, label: 'Referee', value: d!.referee),
          if (d?.homeCoach.isNotEmpty ?? false) InfoRow(icon: Icons.person_outline_rounded, label: 'Coaches', value: '${d!.homeCoach} · ${d.awayCoach}'),
          if (d?.season.isNotEmpty ?? false) InfoRow(icon: Icons.calendar_month_outlined, label: 'Season', value: d!.season),
          if (!hasDetails && g.status.isNotEmpty) InfoRow(icon: Icons.info_outline_rounded, label: 'Status', value: g.status),
        ]),
      ),
      if (!hasDetails)
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 4, 28, 0),
          child: Text('Line-ups, stats and events appear when this match is covered by our main feed.',
              textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 12.5, height: 1.4)),
        ),
    ]);
  }
}

class _PhaseRow extends StatelessWidget {
  const _PhaseRow({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(child: Divider(color: C.line)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.muted)),
          ),
          Expanded(child: Divider(color: C.line)),
        ]),
      );
}

/// Event centred on the minute: home on the left, away on the right.
class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});
  final MatchEvent event;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final home = e.side == Side.home;
    final (Widget icon, String title, String sub) = switch (e.type) {
      'goal' || 'penalty' => (Icon(Icons.sports_soccer_rounded, size: 18, color: C.accent), e.player, [if (e.type == 'penalty') 'Penalty', if (e.assist.isNotEmpty) 'Assist: ${e.assist}'].join(' · ')),
      'owngoal' => (Icon(Icons.sports_soccer_rounded, size: 18, color: C.live), e.player, 'Own goal'),
      'yellowcard' => (const RedCardIcon(yellow: true, size: 15), e.player, ''),
      'redcard' => (const RedCardIcon(size: 15), e.player, 'Red card'),
      'yellowred' => (const RedCardIcon(size: 15), e.player, 'Second yellow'),
      'var' => (Icon(Icons.tv_rounded, size: 17, color: C.amber), e.player.isEmpty ? 'VAR check' : e.player, e.assist.isNotEmpty ? 'VAR · ${e.assist}' : 'VAR'),
      'missedpenalty' || 'penaltymissed' => (Icon(Icons.close_rounded, size: 18, color: C.live), e.player, 'Missed penalty'),
      _ => (Icon(Icons.circle, size: 7, color: C.muted), e.player, e.type),
    };
    final score = e.isGoal && e.result.isNotEmpty ? e.result : '';
    final content = Column(
      crossAxisAlignment: home ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: home ? TextAlign.right : TextAlign.left,
            style: TextStyle(fontWeight: e.isGoal ? FontWeight.w800 : FontWeight.w600, fontSize: 13.5)),
        if (sub.isNotEmpty)
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: C.muted)),
      ],
    );
    final side = Row(mainAxisAlignment: home ? MainAxisAlignment.end : MainAxisAlignment.start, children: [
      if (!home) ...[icon, const SizedBox(width: 8)],
      Flexible(child: content),
      if (home) ...[const SizedBox(width: 8), icon],
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: home ? side : (score.isNotEmpty ? Text(score, textAlign: TextAlign.right, style: TextStyle(color: C.muted2, fontWeight: FontWeight.w800)) : const SizedBox())),
        Container(
          width: 46,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(color: e.isGoal ? C.lime : C.card2, borderRadius: BorderRadius.circular(10)),
          child: Text("${e.minute}'", textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: e.isGoal ? C.onLime : C.muted2)),
        ),
        Expanded(child: !home ? side : (score.isNotEmpty ? Text(score, style: TextStyle(color: C.muted2, fontWeight: FontWeight.w800)) : const SizedBox())),
      ]),
    );
  }
}

class _SubRow extends StatelessWidget {
  const _SubRow({required this.sub});
  final Substitution sub;
  @override
  Widget build(BuildContext context) {
    final home = sub.side == Side.home;
    final body = Column(crossAxisAlignment: home ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.arrow_upward_rounded, size: 13, color: const Color(0xFF22B455)),
        Flexible(child: Text(sub.playerIn, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
      ]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.arrow_downward_rounded, size: 13, color: C.live),
        Flexible(child: Text('${sub.playerOut}${sub.injury ? ' (injury)' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.muted))),
      ]),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: home ? Align(alignment: Alignment.centerRight, child: body) : const SizedBox()),
        Container(
          width: 46,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          child: Text("${sub.minute}'", textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.muted)),
        ),
        Expanded(child: !home ? Align(alignment: Alignment.centerLeft, child: body) : const SizedBox()),
      ]),
    );
  }
}

// ---------- Line-ups ----------

Color _hex(String h, Color fallback) {
  final v = int.tryParse(h.replaceAll('#', ''), radix: 16);
  if (v == null || h.replaceAll('#', '').length != 6) return fallback;
  return Color(0xFF000000 | v);
}

class _LineupsTab extends StatelessWidget {
  const _LineupsTab({required this.detail});
  final MatchDetail detail;
  @override
  Widget build(BuildContext context) {
    final l = detail.lineups;
    final g = detail.game;
    final homeColor = _hex(l.homeColor, const Color(0xFF1E88E5));
    var awayColor = _hex(l.awayColor, const Color(0xFFD7263D));
    if ((homeColor.r - awayColor.r).abs() + (homeColor.g - awayColor.g).abs() + (homeColor.b - awayColor.b).abs() < 0.3) {
      awayColor = const Color(0xFFF5F5F5);
    }
    Widget bench(String team, List<LineupPlayer> players) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(team, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 6),
            for (final p in players)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(width: 24, child: Text(p.number, style: TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w700))),
                  Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                ]),
              ),
          ]),
        );
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      SectionCard(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          _formationLabel(g.away, l.awayFormation),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio: 0.66,
            child: _Pitch(home: l.home, away: l.away, homeColor: homeColor, awayColor: awayColor),
          ),
          const SizedBox(height: 8),
          _formationLabel(g.home, l.homeFormation),
        ]),
      ),
      if (detail.homeCoach.isNotEmpty || detail.awayCoach.isNotEmpty)
        SectionCard(
          title: 'Coaches',
          child: Row(children: [
            Expanded(child: Text(detail.homeCoach, style: const TextStyle(fontWeight: FontWeight.w600))),
            Expanded(child: Text(detail.awayCoach, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ),
      if (l.homeBench.isNotEmpty || l.awayBench.isNotEmpty)
        SectionCard(
          title: 'Substitutes',
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            bench(g.home, l.homeBench),
            const SizedBox(width: 16),
            bench(g.away, l.awayBench),
          ]),
        ),
    ]);
  }

  Widget _formationLabel(String team, String formation) => Row(children: [
        TeamBadge(name: team, size: 22),
        const SizedBox(width: 8),
        Expanded(child: Text(team, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
        if (formation.isNotEmpty) Text(formation, style: TextStyle(color: C.muted2, fontWeight: FontWeight.w800)),
      ]);
}

class _Pitch extends StatelessWidget {
  const _Pitch({required this.home, required this.away, required this.homeColor, required this.awayColor});
  final List<LineupPlayer> home, away;
  final Color homeColor, awayColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      List<Widget> place(List<LineupPlayer> players, bool isHome, Color color) {
        final out = <Widget>[];
        for (var i = 0; i < players.length; i++) {
          final p = players[i];
          // Fallback when a feed has no coordinates: spread by order.
          final x = p.x ?? ((i % 4) + 1) / 5;
          final y = p.y ?? (i == 0 ? 0.05 : ((i - 1) ~/ 4 + 1) / 4);
          // Home attacks upwards from the bottom half, away downwards from the top.
          final px = isHome ? x : 1 - x;
          final py = isHome ? 1 - (0.04 + y * 0.42) : 0.04 + y * 0.42;
          out.add(Positioned(
            left: px * w - 36,
            top: py * h - 20,
            width: 72,
            child: Column(children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  border: Border.all(color: Colors.white, width: 1.5),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))],
                ),
                child: Text(p.number,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: color.computeLuminance() > 0.55 ? const Color(0xFF0A0E13) : Colors.white)),
              ),
              const SizedBox(height: 2),
              Text(
                p.name.split(' ').last,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white, shadows: [Shadow(blurRadius: 3)]),
              ),
            ]),
          ));
        }
        return out;
      }

      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _PitchPainter())),
          ...place(away, false, awayColor),
          ...place(home, true, homeColor),
        ]),
      );
    });
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final stripes = Paint();
    for (var i = 0; i < 10; i++) {
      stripes.color = i.isEven ? const Color(0xFF2E7D32) : const Color(0xFF2A7430);
      canvas.drawRect(Rect.fromLTWH(0, s.height * i / 10, s.width, s.height / 10), stripes);
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    const m = 8.0;
    canvas.drawRect(Rect.fromLTWH(m, m, s.width - 2 * m, s.height - 2 * m), line);
    canvas.drawLine(Offset(m, s.height / 2), Offset(s.width - m, s.height / 2), line);
    canvas.drawCircle(Offset(s.width / 2, s.height / 2), s.width * 0.14, line);
    final bw = s.width * 0.56, bh = s.height * 0.13, gw = s.width * 0.26, gh = s.height * 0.05;
    canvas.drawRect(Rect.fromLTWH((s.width - bw) / 2, m, bw, bh), line);
    canvas.drawRect(Rect.fromLTWH((s.width - bw) / 2, s.height - m - bh, bw, bh), line);
    canvas.drawRect(Rect.fromLTWH((s.width - gw) / 2, m, gw, gh), line);
    canvas.drawRect(Rect.fromLTWH((s.width - gw) / 2, s.height - m - gh, gw, gh), line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------- Stats ----------

class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.detail});
  final MatchDetail detail;
  @override
  Widget build(BuildContext context) {
    final g = detail.game;
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      SectionCard(
        child: Column(children: [
          Row(children: [
            TeamBadge(name: g.home, size: 26),
            const Spacer(),
            Text('Team stats', style: TextStyle(color: C.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
            const Spacer(),
            TeamBadge(name: g.away, size: 26),
          ]),
          const SizedBox(height: 14),
          for (final st in detail.stats) _StatBar(stat: st),
        ]),
      ),
    ]);
  }
}

class _StatBar extends StatelessWidget {
  const _StatBar({required this.stat});
  final StatLine stat;
  @override
  Widget build(BuildContext context) {
    final share = stat.homeShare;
    final homeLeads = share > 0.5, awayLeads = share < 0.5;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(children: [
        Row(children: [
          Text(stat.home, style: TextStyle(fontWeight: FontWeight.w800, color: homeLeads ? C.accent : C.text)),
          Expanded(child: Text(stat.label, textAlign: TextAlign.center, style: TextStyle(color: C.muted2, fontSize: 13))),
          Text(stat.away, style: TextStyle(fontWeight: FontWeight.w800, color: awayLeads ? C.accent : C.text)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 6,
                backgroundColor: C.line,
                color: homeLeads ? C.lime : C.bar,
              ).flip(),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: 1 - share, minHeight: 6, backgroundColor: C.line, color: awayLeads ? C.lime : C.bar),
            ),
          ),
        ]),
      ]),
    );
  }
}

extension on Widget {
  Widget flip() => Transform.flip(flipX: true, child: this);
}

// ---------- Commentary ----------

class _CommentaryTab extends StatelessWidget {
  const _CommentaryTab({required this.detail});
  final MatchDetail detail;
  @override
  Widget build(BuildContext context) {
    final items = detail.ticker;
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 40),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final t = items[i];
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.important ? C.selected : C.card,
            borderRadius: BorderRadius.circular(16),
            border: t.important ? Border(left: BorderSide(color: C.lime, width: 3)) : null,
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 40,
              child: Text(t.minute.isEmpty ? '' : "${t.minute.replaceAll("'", '')}'",
                  style: TextStyle(fontWeight: FontWeight.w800, color: t.important ? C.accent : C.muted2)),
            ),
            Expanded(child: Text(t.text, style: const TextStyle(height: 1.4, fontSize: 13.5))),
          ]),
        );
      },
    );
  }
}

// ---------- H2H ----------

class _H2HTab extends StatelessWidget {
  const _H2HTab({required this.detail});
  final MatchDetail detail;
  @override
  Widget build(BuildContext context) {
    final d = detail;
    final g = d.game;
    final total = d.h2hHomeWins + d.h2hAwayWins + d.h2hDraws;
    Widget count(String n, String label, Color color, {String? team}) => Expanded(
          child: Column(children: [
            if (team != null) ...[TeamBadge(name: team, size: 34), const SizedBox(height: 6)] else const SizedBox(height: 40),
            Text(n, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: color)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.muted)),
          ]),
        );
    Widget recent(String team, String form, List<Game> games) => SectionCard(
          title: 'Form · $team',
          trailing: FormBadges(form: form, size: 18),
          child: Column(children: [
            for (final r in games.take(5))
              InkWell(
                onTap: () => openGame(context, r),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    SizedBox(
                      width: 52,
                      child: Text(r.kickoff == null ? '' : '${r.kickoff!.day}/${r.kickoff!.month}',
                          style: TextStyle(fontSize: 12, color: C.muted)),
                    ),
                    Expanded(child: Text(r.home, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
                    Container(
                      width: 54,
                      alignment: Alignment.center,
                      child: Text(r.hasScore ? '${r.homeScore} - ${r.awayScore}' : r.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                    Expanded(child: Text(r.away, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                  ]),
                ),
              ),
          ]),
        );
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      if (total > 0)
        SectionCard(
          title: 'Head to head',
          child: Column(children: [
            Row(children: [
              count('${d.h2hHomeWins}', '${g.home} wins', C.accent, team: g.home),
              count('${d.h2hDraws}', 'Draws', C.muted2),
              count('${d.h2hAwayWins}', '${g.away} wins', C.text, team: g.away),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Row(children: [
                Expanded(flex: d.h2hHomeWins.clamp(0, 999), child: Container(height: 6, color: C.lime)),
                Expanded(flex: d.h2hDraws.clamp(0, 999), child: Container(height: 6, color: C.bar)),
                Expanded(flex: d.h2hAwayWins.clamp(0, 999), child: Container(height: 6, color: C.muted2)),
              ]),
            ),
            const SizedBox(height: 8),
            Text('$total previous meetings', style: TextStyle(fontSize: 12, color: C.muted)),
          ]),
        ),
      if (d.homeRecent.isNotEmpty || d.homeForm.isNotEmpty) recent(g.home, d.homeForm, d.homeRecent),
      if (d.awayRecent.isNotEmpty || d.awayForm.isNotEmpty) recent(g.away, d.awayForm, d.awayRecent),
    ]);
  }
}

// ---------- Table ----------

class _TableTab extends StatelessWidget {
  const _TableTab({required this.game});
  final Game game;
  @override
  Widget build(BuildContext context) =>
      LeagueTableView(leagueKey: game.leagueKey, highlight: {game.homeId, game.awayId}, padding: const EdgeInsets.only(top: 4, bottom: 40));
}
