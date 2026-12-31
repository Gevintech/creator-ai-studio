import 'package:flutter/material.dart';

import '../remote_settings.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

class LeaguesScreen extends StatelessWidget {
  const LeaguesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final slugs = ['all', ...s.settings.leagues];
    return SafeArea(
      bottom: false,
      child: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text('Leagues', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: Text('Pick a competition to see its live scores', style: TextStyle(color: C.muted)),
        ),
        for (final slug in slugs)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Material(
              color: s.scores.league == slug ? const Color(0xFF1C2530) : C.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: s.scores.league == slug ? BorderSide(color: C.lime.withValues(alpha: 0.4)) : BorderSide.none,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  s.scores.setLeague(slug);
                  s.setTab(0);
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    slug == 'all'
                        ? Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(color: C.card2, shape: BoxShape.circle),
                            child: const Icon(Icons.public_rounded, color: C.lime, size: 20),
                          )
                        : TeamBadge(name: allLeagues[slug]!, size: 38),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(allLeagues[slug] ?? slug, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(slug == 'all' ? 'Every game in the feed' : (leagueCountry[slug] ?? ''),
                            style: const TextStyle(color: C.muted, fontSize: 12)),
                      ]),
                    ),
                    Icon(s.scores.league == slug ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                        color: s.scores.league == slug ? C.lime : C.muted),
                  ]),
                ),
              ),
            ),
          ),
        const SizedBox(height: navClearance),
      ]),
    );
  }
}
