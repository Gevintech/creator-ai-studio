import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'common.dart';

/// League table. Rows for [highlight] team ids are tinted lime.
class StandingsTable extends StatelessWidget {
  const StandingsTable({super.key, required this.groups, this.highlight = const {}});
  final List<StandingGroup> groups;
  final Set<int> highlight;

  @override
  Widget build(BuildContext context) {
    return Column(children: [for (final g in groups) _group(g)]);
  }

  Widget _group(StandingGroup g) {
    const num = TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]);
    const head = TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.muted);
    Widget row(List<Widget> cells, {Color? bg}) => Container(
          color: bg,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(children: cells),
        );
    Widget n(String t, {double w = 30, TextStyle style = num}) =>
        SizedBox(width: w, child: Text(t, textAlign: TextAlign.right, style: style));
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        if (groups.length > 1 || g.name.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700, color: C.muted2, fontSize: 13)),
            ),
          ),
        row([
          const SizedBox(width: 24, child: Text('#', style: head)),
          const Expanded(child: Text('TEAM', style: head)),
          n('P', style: head),
          n('GD', w: 38, style: head),
          n('PTS', w: 38, style: head),
        ]),
        for (final r in g.rows)
          row(
            [
              SizedBox(width: 24, child: Text('${r.rank}', style: num)),
              Expanded(
                child: Row(children: [
                  Crest(url: r.team.logo, name: r.team.name, size: 20, ring: false),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(r.team.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: highlight.contains(r.team.id) ? FontWeight.w800 : FontWeight.w500)),
                  ),
                ]),
              ),
              n('${r.played}'),
              n(r.goalsDiff > 0 ? '+${r.goalsDiff}' : '${r.goalsDiff}', w: 38),
              n('${r.points}', w: 38, style: num.copyWith(fontWeight: FontWeight.w800)),
            ],
            bg: highlight.contains(r.team.id) ? C.lime.withValues(alpha: 0.12) : null,
          ),
        const SizedBox(height: 6),
      ]),
    );
  }
}
