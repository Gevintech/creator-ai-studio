import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../models.dart';
import '../services/ads.dart';
import '../services/api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pitch.dart';
import '../widgets/standings_table.dart';
import 'matches_screen.dart';

enum _Tab { timeline, stats, lineups, table, h2h }

const _tabNames = {
  _Tab.timeline: 'Timeline',
  _Tab.stats: 'Stats',
  _Tab.lineups: 'Lineups',
  _Tab.table: 'Table',
  _Tab.h2h: 'H2H',
};

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.match});
  final Match match;
  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  late Match _match = widget.match;
  MatchDetail? _detail;
  ApiException? _error;
  Timer? _timer;
  _Tab _tab = _Tab.timeline;
  Future<Standings>? _table;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(AppConfig.liveRefresh, (_) {
      if (_match.isLive) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await FootballApi.instance.match(_match.id);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _match = d.match;
        _error = null;
        if (_tab == _Tab.timeline && d.events.isEmpty && d.match.state == MatchState.upcoming) {
          _tab = d.lineups.isNotEmpty ? _Tab.lineups : _Tab.h2h;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _star() async {
    final s = AppScope.read(context);
    final m = _match;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: C.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        Widget teamTile(Team t) => ListenableBuilder(
              listenable: s,
              builder: (_, _) => ListTile(
                leading: Crest(url: t.logo, name: t.name, size: 34),
                title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(s.follows(t.id) ? 'Following' : 'Follow this team', style: const TextStyle(color: C.muted)),
                trailing: Icon(s.follows(t.id) ? Icons.star_rounded : Icons.star_outline_rounded, color: C.lime),
                onTap: () => s.toggleTeam(t),
              ),
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 10),
              if (m.state == MatchState.upcoming)
                ListenableBuilder(
                  listenable: s,
                  builder: (_, _) => ListTile(
                    leading: const CircleAvatar(backgroundColor: C.card2, child: Icon(Icons.alarm_rounded, color: C.lime)),
                    title: const Text('Kick-off reminder', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      s.hasReminder(m.id) ? 'On · ${Remind.leadText}' : 'Get a notification ${Remind.leadText}',
                      style: const TextStyle(color: C.muted),
                    ),
                    trailing: Icon(s.hasReminder(m.id) ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                        color: C.lime),
                    onTap: () async {
                      final msg = await s.toggleReminder(m);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                      }
                    },
                  ),
                ),
              teamTile(m.home),
              teamTile(m.away),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final d = _detail;
    final starred = s.isFavorite(_match);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: C.lime,
          backgroundColor: C.card2,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              _Hero(match: _match, detail: d, starred: starred, onStar: _star),
              _tabs(),
              if (d == null && _error == null) const LoadingView(),
              if (d == null && _error != null)
                MessageView(
                  icon: Icons.wifi_off_rounded,
                  title: "Couldn't load this match",
                  body: _error!.friendly,
                  action: 'Try again',
                  onAction: _load,
                ),
              if (d != null) _content(d),
              const SizedBox(height: 12),
              const BannerSlot(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() {
    // All five tabs fit on screen, so none hides off the edge on small phones.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
      child: Row(children: [
        for (final t in _Tab.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Material(
                color: _tab == t ? C.lime : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _tab = t),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _tabNames[t]!,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _tab == t ? C.bg : C.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _content(MatchDetail d) {
    switch (_tab) {
      case _Tab.timeline:
        return _Timeline(detail: d);
      case _Tab.stats:
        if (d.stats.isEmpty) {
          return const MessageView(icon: Icons.bar_chart_rounded, title: 'No stats yet', body: 'Stats appear once the match starts.');
        }
        return Column(children: [for (final st in d.stats) _StatRow(stat: st)]);
      case _Tab.lineups:
        if (d.lineups.length < 2) {
          return const MessageView(
              icon: Icons.groups_rounded, title: 'Lineups not out yet', body: 'They usually arrive about an hour before kick-off.');
        }
        return LineupsView(detail: d);
      case _Tab.table:
        final season = _match.league.season;
        if (season == null) {
          return const MessageView(icon: Icons.table_rows_rounded, title: 'No table for this competition');
        }
        _table ??= FootballApi.instance.standings(_match.league.id, season);
        return FutureBuilder<Standings>(
          future: _table,
          builder: (_, snap) {
            if (snap.hasError) {
              return MessageView(
                icon: Icons.table_rows_rounded,
                title: 'No table available',
                body: snap.error is ApiException ? (snap.error as ApiException).friendly : null,
              );
            }
            if (!snap.hasData) return const LoadingView();
            final st = snap.data!;
            if (st.groups.isEmpty) return const MessageView(icon: Icons.table_rows_rounded, title: 'No table for this competition');
            // In group stages show only the group with these teams.
            final groups = st.groups.where((g) => g.rows.any((r) => r.team.id == _match.home.id || r.team.id == _match.away.id));
            return StandingsTable(
              groups: groups.isEmpty ? st.groups : groups.toList(),
              highlight: {_match.home.id, _match.away.id},
            );
          },
        );
      case _Tab.h2h:
        if (d.h2h.isEmpty) return const MessageView(icon: Icons.history_rounded, title: 'No previous meetings found');
        return Column(children: [
          _H2hSummary(match: _match, list: d.h2h),
          for (final m in d.h2h) MatchCard(match: m, showDate: true, onTap: () => openMatch(context, m)),
        ]);
    }
  }
}

class Remind {
  static const leadText = '10 min before kick-off';
}

class _Hero extends StatelessWidget {
  const _Hero({required this.match, required this.detail, required this.starred, required this.onStar});
  final Match match;
  final MatchDetail? detail;
  final bool starred;
  final VoidCallback onStar;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final k = m.kickoff;
    final center = m.hasScore
        ? '${m.homeGoals} – ${m.awayGoals}'
        : (k == null ? 'vs' : hhmm(k));
    String scorers(int teamId) => (detail?.goalsFor(teamId) ?? const [])
        .map((e) => '${e.player.split(' ').last} ${e.clock}${e.isOwnGoal ? ' (OG)' : e.detail.toLowerCase().contains('penalty') ? ' (P)' : ''}')
        .join(' · ');
    Widget side(Team t) => Column(children: [
          Crest(url: t.logo, name: t.name, size: 62),
          const SizedBox(height: 8),
          Text(t.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ]);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const RadialGradient(
          center: Alignment.topCenter,
          radius: 1.3,
          colors: [Color(0xFF1F3D17), Color(0xFF0F1A12), C.bg],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Column(children: [
        Row(children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.muted2),
            tooltip: 'Back',
          ),
          Expanded(
            child: Text(
              [m.league.name, if (m.league.round.isNotEmpty) m.league.round.replaceAll('Regular Season - ', 'Matchday ')].join(' · '),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: C.muted2),
            ),
          ),
          IconButton(
            onPressed: onStar,
            tooltip: 'Follow',
            icon: Icon(starred ? Icons.star_rounded : Icons.star_outline_rounded, color: starred ? C.lime : C.muted2),
          ),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: side(m.home)),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(children: [
              FittedBox(
                child: Text(center,
                    style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, letterSpacing: -1.5, height: 1.1)),
              ),
              const SizedBox(height: 6),
              _StatusPill(match: m),
              if (m.homePens != null && m.awayPens != null) ...[
                const SizedBox(height: 6),
                Text('Pens ${m.homePens} – ${m.awayPens}', style: const TextStyle(fontSize: 12, color: C.muted2)),
              ],
            ]),
          ),
          Expanded(child: side(m.away)),
        ]),
        if (scorers(m.home.id).isNotEmpty || scorers(m.away.id).isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(scorers(m.home.id), style: const TextStyle(fontSize: 11, color: C.muted2))),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(scorers(m.away.id), textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, color: C.muted2))),
            ]),
          ),
        if (m.state == MatchState.upcoming && k != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              [_longDate(k), if (m.venue != null) m.venue!].join(' · '),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: C.muted2),
            ),
          ),
      ]),
    );
  }
}

String _longDate(DateTime d) {
  const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${wd[d.weekday - 1]} ${d.day} ${mo[d.month - 1]}';
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.match});
  final Match match;
  @override
  Widget build(BuildContext context) {
    final m = match;
    if (m.isLive) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const LiveDot(color: C.bg, size: 6),
          const SizedBox(width: 6),
          Text('LIVE ${m.clock}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: C.bg)),
        ]),
      );
    }
    final label = switch (m.state) {
      MatchState.finished => m.short == 'FT' ? 'Full time' : (m.short == 'AET' ? 'After extra time' : 'After penalties'),
      MatchState.upcoming => 'Kick-off',
      _ => m.long.isEmpty ? m.clock : m.long,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.muted2)),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final m = detail.match;
    final events = detail.events.reversed.toList();
    if (events.isEmpty) {
      return MessageView(
        icon: Icons.timeline_rounded,
        title: m.state == MatchState.upcoming ? 'Not started yet' : 'No events yet',
        body: m.state == MatchState.upcoming && m.kickoff != null
            ? 'Kick-off at ${hhmm(m.kickoff!)}. Goals and cards will show here.'
            : 'Goals, cards and substitutions show here as they happen.',
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Stack(children: [
        const Positioned.fill(child: Center(child: VerticalDivider(color: C.line, thickness: 2, width: 2))),
        Column(children: [
          for (final e in events) _EventRow(event: e, home: e.teamId == m.home.id),
        ]),
      ]),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.home});
  final MatchEvent event;
  final bool home;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final detail = e.detail.toLowerCase();
    final (Widget icon, String sub) = switch (e.type) {
      'goal' => (
          Icon(detail.contains('missed') ? Icons.close_rounded : Icons.sports_soccer_rounded,
              size: 16, color: detail.contains('missed') ? C.live : C.text),
          e.isOwnGoal
              ? 'Own goal'
              : detail.contains('missed')
                  ? 'Missed penalty'
                  : e.assist != null
                      ? 'Assist: ${e.assist}'
                      : (detail.contains('penalty') ? 'Penalty' : 'Goal'),
        ),
      'card' => (
          Container(
            width: 11,
            height: 15,
            decoration: BoxDecoration(
              color: e.isRed ? C.live : const Color(0xFFFFD43B),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          e.detail.isEmpty ? 'Card' : e.detail,
        ),
      'subst' => (const Icon(Icons.swap_horiz_rounded, size: 17, color: C.lime), e.assist == null ? 'Substitution' : 'Sub: ${e.assist}'),
      _ => (const Icon(Icons.videocam_rounded, size: 16, color: C.muted2), e.detail.isEmpty ? 'VAR' : 'VAR: ${e.detail}'),
    };
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: home ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          icon,
          const SizedBox(width: 6),
          Flexible(
            child: Text(e.player, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 2),
        Text(sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: home ? TextAlign.right : TextAlign.left,
            style: const TextStyle(fontSize: 11, color: C.muted)),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: home ? Align(alignment: Alignment.centerRight, child: box) : const SizedBox()),
        SizedBox(
          width: 56,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: C.card2,
                border: Border.all(color: C.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(e.clock, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
        Expanded(child: home ? const SizedBox() : Align(alignment: Alignment.centerLeft, child: box)),
      ]),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.stat});
  final Stat stat;
  @override
  Widget build(BuildContext context) {
    final st = stat;
    final total = st.home + st.away;
    final hf = total == 0 ? 1 : (st.home / total * 1000).round().clamp(1, 1000);
    final af = total == 0 ? 1 : (st.away / total * 1000).round().clamp(1, 1000);
    final homeLeads = st.home >= st.away;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        Row(children: [
          Text(st.fmt(st.home), style: const TextStyle(fontWeight: FontWeight.w700)),
          Expanded(
            child: Text(st.name, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontWeight: FontWeight.w600, fontSize: 13)),
          ),
          Text(st.fmt(st.away), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            flex: hf,
            child: Container(height: 6, decoration: BoxDecoration(color: homeLeads ? C.lime : C.bar, borderRadius: BorderRadius.circular(4))),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: af,
            child: Container(height: 6, decoration: BoxDecoration(color: homeLeads ? C.bar : C.lime, borderRadius: BorderRadius.circular(4))),
          ),
        ]),
      ]),
    );
  }
}

class _H2hSummary extends StatelessWidget {
  const _H2hSummary({required this.match, required this.list});
  final Match match;
  final List<Match> list;
  @override
  Widget build(BuildContext context) {
    var hw = 0, aw = 0, dr = 0;
    for (final m in list.where((m) => m.state == MatchState.finished && m.hasScore)) {
      final hg = m.homeGoals!, ag = m.awayGoals!;
      if (hg == ag) {
        dr++;
      } else {
        final winner = hg > ag ? m.home.id : m.away.id;
        if (winner == match.home.id) {
          hw++;
        } else {
          aw++;
        }
      }
    }
    Widget cell(String n, String label, Color c) => Expanded(
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: c)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.muted)),
          ]),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        cell('$hw', match.home.name, C.lime),
        cell('$dr', 'Draws', C.text),
        cell('$aw', match.away.name, C.muted2),
      ]),
    );
  }
}
