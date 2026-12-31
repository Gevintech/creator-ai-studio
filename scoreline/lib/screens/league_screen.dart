import 'package:flutter/material.dart';

import '../models.dart';
import '../services/ads.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/standings_table.dart';
import 'matches_screen.dart';

class LeagueScreen extends StatefulWidget {
  const LeagueScreen({super.key, required this.league});
  final League league;
  @override
  State<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends State<LeagueScreen> {
  late Future<LeagueOverview> _future = FootballApi.instance.league(widget.league.id);
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = widget.league;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<LeagueOverview>(
          future: _future,
          builder: (context, snap) {
            final children = <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
                child: Row(children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.muted2),
                    tooltip: 'Back',
                  ),
                  Crest(url: l.logo.isEmpty ? leagueLogo(l.id) : l.logo, name: l.name, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                      Text(
                        [if (l.country.isNotEmpty) l.country, if (snap.data != null) _season(snap.data!.season)].join(' · '),
                        style: const TextStyle(color: C.muted, fontSize: 12),
                      ),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (i, name) in const ['Table', 'Fixtures', 'Results'].indexed)
                    PillButton(label: name, selected: _tab == i, onTap: () => setState(() => _tab = i)),
                ]),
              ),
            ];
            if (snap.hasError) {
              final e = snap.error;
              children.add(MessageView(
                icon: Icons.wifi_off_rounded,
                title: "Couldn't load this league",
                body: e is ApiException ? e.friendly : null,
                action: 'Try again',
                onAction: () => setState(() => _future = FootballApi.instance.league(l.id)),
              ));
            } else if (!snap.hasData) {
              children.add(const LoadingView());
            } else {
              final o = snap.data!;
              if (_tab == 0) {
                children.add(o.standings.groups.isEmpty
                    ? const MessageView(icon: Icons.table_rows_rounded, title: 'No table yet', body: 'Check Fixtures for upcoming games.')
                    : StandingsTable(groups: o.standings.groups));
              } else {
                final list = _tab == 1 ? o.upcoming : o.results;
                if (list.isEmpty) {
                  children.add(MessageView(
                      icon: Icons.event_busy_rounded, title: _tab == 1 ? 'No fixtures scheduled' : 'No results yet'));
                }
                for (final m in list) {
                  children.add(MatchCard(match: m, showDate: true, onTap: () => openMatch(context, m)));
                }
              }
              children.add(const BannerSlot());
            }
            children.add(const SizedBox(height: 40));
            return ListView(children: children);
          },
        ),
      ),
    );
  }

  String _season(int y) => '$y/${(y + 1) % 100 < 10 ? '0' : ''}${(y + 1) % 100}';
}
