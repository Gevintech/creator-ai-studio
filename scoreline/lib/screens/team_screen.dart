import 'package:flutter/material.dart';

import '../models.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'alerts.dart';
import 'league_screen.dart';
import 'match_screen.dart';

void openTeam(BuildContext context, String id, String name) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamScreen(id: id, name: name)));

/// A club: overview (stadium, coach, form, trophies), fixtures and squad.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key, required this.id, required this.name});
  final String id;
  final String name;
  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  late Future<TeamInfo> _future = AppScope.read(context).api.team(widget.id);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final following = s.followsTeam(widget.id, widget.name);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: detailBar(context, widget.name, actions: [
          IconButton(
            tooltip: following ? 'Unfollow' : 'Follow',
            icon: Icon(following ? Icons.star_rounded : Icons.star_outline_rounded, color: following ? C.accent : C.text),
            onPressed: () => toggleFollow(context, widget.id, widget.name),
          ),
        ]),
        body: FutureBuilder<TeamInfo>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) {
              return ListView(children: [
                ErrorRetry(error: snap.error!, onRetry: () => setState(() => _future = s.api.team(widget.id))),
              ]);
            }
            final t = snap.data;
            if (t == null) return const LoadingView();
            return NestedScrollView(
              headerSliverBuilder: (_, _) => [
                SliverToBoxAdapter(child: _Header(team: t, following: following)),
                const SliverToBoxAdapter(child: PillTabBar(tabs: ['Overview', 'Fixtures', 'Squad'])),
              ],
              body: TabBarView(children: [_Overview(team: t), _Fixtures(team: t), _Squad(team: t)]),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.team, required this.following});
  final TeamInfo team;
  final bool following;
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(colors: [C.heroA, C.heroB], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Row(children: [
        TeamBadge(name: team.name, size: 64),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(team.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
            if (team.country.isNotEmpty) Text(team.country, style: TextStyle(color: C.muted2)),
            if (team.form.isNotEmpty) ...[const SizedBox(height: 8), FormBadges(form: team.form, size: 18)],
          ]),
        ),
        FilledButton.icon(
          onPressed: () => toggleFollow(context, team.id, team.name),
          style: FilledButton.styleFrom(
            backgroundColor: following ? C.lime.withValues(alpha: 0.16) : C.lime,
            foregroundColor: following ? C.accent : C.onLime,
            side: following ? BorderSide(color: C.accent, width: 1.4) : null,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          icon: Icon(following ? Icons.star_rounded : Icons.star_outline_rounded, size: 18),
          label: Text(following ? 'Following' : 'Follow', style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.team});
  final TeamInfo team;
  @override
  Widget build(BuildContext context) {
    final t = team;
    final now = DateTime.now();
    final next = t.fixtures.where((g) => g.state == GameState.pre && (g.kickoff?.isAfter(now.subtract(const Duration(hours: 3))) ?? false)).toList();
    final live = t.fixtures.where((g) => g.isLive).toList();
    final upcoming = [...live, ...next];
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      if (upcoming.isNotEmpty)
        SectionCard(
          title: live.isNotEmpty ? 'Playing now' : 'Next match',
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
          child: GameCard(game: upcoming.first, onTap: () => openGame(context, upcoming.first)),
        ),
      SectionCard(
        title: 'Club',
        child: Column(children: [
          if (t.coach.isNotEmpty) InfoRow(icon: Icons.person_outline_rounded, label: 'Coach', value: t.coach),
          if (t.venue.isNotEmpty) InfoRow(icon: Icons.stadium_outlined, label: 'Stadium', value: [t.venue, t.city].where((e) => e.isNotEmpty).join(', ')),
          if (t.capacity.isNotEmpty) InfoRow(icon: Icons.groups_outlined, label: 'Capacity', value: t.capacity),
          if (t.surface.isNotEmpty) InfoRow(icon: Icons.grass_rounded, label: 'Surface', value: t.surface),
          if (t.founded.isNotEmpty) InfoRow(icon: Icons.history_edu_rounded, label: 'Founded', value: t.founded),
          if (t.website.isNotEmpty)
            InkWell(
              onTap: () => openLink(t.website),
              child: InfoRow(icon: Icons.language_rounded, label: 'Website', value: Uri.parse(t.website).host),
            ),
        ]),
      ),
      if (t.leagues.isNotEmpty)
        SectionCard(
          title: 'Competitions',
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
          child: Column(children: [
            for (final l in t.leagues)
              ListTile(
                dense: true,
                leading: Icon(Icons.emoji_events_outlined, color: C.accent),
                title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: l.country.isEmpty ? null : Text(l.country, style: TextStyle(color: C.muted)),
                trailing: Icon(Icons.chevron_right_rounded, color: C.muted),
                onTap: () => openLeague(context, l),
              ),
          ]),
        ),
      if (t.sidelined.isNotEmpty)
        SectionCard(
          title: 'Injuries & suspensions',
          child: Column(children: [
            for (final p in t.sidelined)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Icon(Icons.personal_injury_outlined, size: 18, color: C.live),
                  const SizedBox(width: 10),
                  Expanded(child: Text(p.$1, style: const TextStyle(fontWeight: FontWeight.w600))),
                  Flexible(child: Text(p.$2, textAlign: TextAlign.right, style: TextStyle(color: C.muted, fontSize: 12.5))),
                ]),
              ),
          ]),
        ),
      if (t.trophies.isNotEmpty)
        SectionCard(
          title: 'Trophies',
          child: Column(children: [
            for (final tr in t.trophies.take(12))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Icon(Icons.emoji_events_rounded, size: 18, color: C.amber),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr.league, style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text('×${tr.count}', style: TextStyle(fontWeight: FontWeight.w800, color: C.accent)),
                ]),
              ),
          ]),
        ),
      const BannerSlot(),
      if (t.about.isNotEmpty)
        SectionCard(title: 'About', child: Text(t.about, style: TextStyle(color: C.muted2, height: 1.45))),
    ]);
  }
}

class _Fixtures extends StatelessWidget {
  const _Fixtures({required this.team});
  final TeamInfo team;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final now = DateTime.now();
    final games = team.fixtures;
    if (games.isEmpty) {
      return const MessageView(icon: Icons.event_busy_rounded, title: 'No fixtures listed');
    }
    final results = games.where((g) => g.state == GameState.post || (g.kickoff?.isBefore(now.subtract(const Duration(hours: 3))) ?? false)).toList().reversed.toList();
    final upcoming = games.where((g) => !results.contains(g)).toList();
    Widget card(Game g) => GameCard(
          game: g,
          favorite: s.followsGame(g),
          alert: s.hasMatchAlert(g.id),
          onTap: () => openGame(context, g),
        );
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      if (upcoming.isNotEmpty) ...[
        const LeagueHeader(label: 'Upcoming', icon: Icons.event_rounded),
        for (final g in upcoming.take(10)) ...[_dateLine(g), card(g)],
      ],
      if (results.isNotEmpty) ...[
        const LeagueHeader(label: 'Results', icon: Icons.history_rounded),
        for (final g in results.take(15)) ...[_dateLine(g), card(g)],
      ],
    ]);
  }

  Widget _dateLine(Game g) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 2, 22, 4),
        child: Text(
          [if (g.kickoff != null) dayLabel(g.kickoff!), g.league].where((e) => e.isNotEmpty).join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: C.muted),
        ),
      );
}

class _Squad extends StatelessWidget {
  const _Squad({required this.team});
  final TeamInfo team;
  @override
  Widget build(BuildContext context) {
    final groups = <String, List<SquadPlayer>>{};
    for (final p in team.squad) {
      groups.putIfAbsent(p.group, () => []).add(p);
    }
    const order = ['Goalkeepers', 'Defenders', 'Midfielders', 'Forwards'];
    if (team.squad.isEmpty) return const MessageView(icon: Icons.groups_rounded, title: 'Squad not available');
    return ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
      for (final name in order)
        if (groups[name] != null)
          SectionCard(
            title: name,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(children: [
              for (final p in groups[name]!)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(9)),
                      child: Text(p.number.isEmpty ? '-' : p.number, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                          if (p.injured) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.healing_rounded, size: 14, color: C.live)),
                        ]),
                        Text([p.nationality, if (p.age.isNotEmpty) '${p.age} yrs'].where((e) => e.isNotEmpty).join(' · '),
                            style: TextStyle(color: C.muted, fontSize: 12)),
                      ]),
                    ),
                    if (p.appearances > 0 || p.goals > 0)
                      Text('${p.appearances} apps · ${p.goals} gls', style: TextStyle(color: C.muted2, fontSize: 12)),
                  ]),
                ),
            ]),
          ),
    ]);
  }
}
