import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'matches_screen.dart';
import 'shell.dart';

class LeaguesScreen extends StatelessWidget {
  const LeaguesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text('Leagues', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: Text('Tables, fixtures and results', style: TextStyle(color: C.muted)),
        ),
        for (final l in popularLeagues)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Material(
              color: C.card,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => openLeague(context, League(id: l.id, name: l.name, country: l.country, logo: leagueLogo(l.id))),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Crest(url: leagueLogo(l.id), name: l.name, size: 38),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(l.country, style: const TextStyle(color: C.muted, fontSize: 12)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: C.muted),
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
