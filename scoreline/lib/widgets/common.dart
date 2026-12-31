import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

/// Team or league badge from the data service, with a lettered fallback.
class Crest extends StatelessWidget {
  const Crest({super.key, required this.url, required this.name, this.size = 24, this.ring = true});
  final String url;
  final String name;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: C.text),
      ),
    );
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: C.card2,
        border: ring ? Border.all(color: Colors.white.withValues(alpha: 0.10), width: size > 40 ? 2 : 1) : null,
      ),
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              fit: BoxFit.contain,
              cacheWidth: (size * 3).round(),
              errorBuilder: (_, _, _) => fallback,
              frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : fallback,
            ),
    );
  }
}

/// Red pulsing dot used for live matches.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.color = C.live, this.size = 7});
  final Color color;
  final double size;
  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: 0.6 * (1 - _c.value)),
              spreadRadius: 8 * _c.value,
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded pill used for filters and tabs. Selected = lime.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, required this.selected, required this.onTap, this.leading, this.outlined = false});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final fg = selected && !outlined ? C.bg : (selected ? C.text : C.muted2);
    return Material(
      color: selected ? (outlined ? const Color(0xFF1C2530) : C.lime) : C.card,
      shape: StadiumBorder(side: outlined && selected ? BorderSide(color: C.lime.withValues(alpha: 0.35)) : BorderSide.none),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 7)],
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
          ]),
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator(strokeWidth: 2.5)));
}

class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.icon, required this.title, this.body, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(20)),
          child: Icon(icon, color: C.lime, size: 30),
        ),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(body!, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, height: 1.4)),
        ],
        if (action != null) ...[
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.bg, shape: const StadiumBorder()),
            child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ]),
    );
  }
}

/// Round dark icon button from the header.
class SquareIcon extends StatelessWidget {
  const SquareIcon({super.key, required this.icon, required this.onTap, this.tooltip, this.active = false});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool active;
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: active ? C.lime : C.card2,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: active ? C.bg : C.text)),
        ),
      ),
    );
  }
}

/// Header above a league's matches.
class LeagueHeader extends StatelessWidget {
  const LeagueHeader({super.key, required this.league, this.onTable});
  final League league;
  final VoidCallback? onTable;
  @override
  Widget build(BuildContext context) {
    final img = league.flag ?? league.logo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
      child: Row(children: [
        if (img.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Image.network(img, width: 18, height: 13, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 18)),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            league.country.isEmpty || league.country == 'World' ? league.name : '${league.country} · ${league.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted2),
          ),
        ),
        if (onTable != null)
          InkWell(
            onTap: onTable,
            borderRadius: BorderRadius.circular(8),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text('Table ›', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.lime)),
            ),
          ),
      ]),
    );
  }
}

/// One match row: minute column, both teams, both scores.
class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.match, required this.onTap, this.favorite = false, this.showDate = false});
  final Match match;
  final VoidCallback onTap;
  final bool favorite;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final live = m.isLive;
    final hg = m.homeGoals ?? 0, ag = m.awayGoals ?? 0;
    final homeLoses = m.hasScore && m.state == MatchState.finished && hg < ag;
    final awayLoses = m.hasScore && m.state == MatchState.finished && ag < hg;
    Widget teamRow(Team t, bool loses) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Crest(url: t.logo, name: t.name, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: loses ? C.muted2 : C.text)),
            ),
          ]),
        );
    Widget score(int? g, int? pen, bool loses) => SizedBox(
          height: 30,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              m.hasScore ? '${g ?? 0}${pen != null ? ' ($pen)' : ''}' : '',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: loses ? C.dim : C.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        );
    final d = m.kickoff;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: C.card,
            gradient: live ? const LinearGradient(colors: [Color(0xFF16202A), C.card]) : null,
            border: live ? const Border(left: BorderSide(color: C.lime, width: 3)) : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(live ? 11 : 14, 10, 14, 10),
              child: Row(children: [
                SizedBox(
                  width: 50,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (showDate && d != null)
                      Text('${two(d.day)}/${two(d.month)}', style: const TextStyle(fontSize: 10, color: C.muted)),
                    Text(
                      m.clock,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: live ? C.lime : (m.state == MatchState.upcoming ? C.text : C.muted),
                      ),
                    ),
                    if (live) ...[const SizedBox(height: 6), const LiveDot()],
                    if (favorite && !live) ...[
                      const SizedBox(height: 4),
                      const Icon(Icons.star_rounded, size: 13, color: C.lime),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                Expanded(child: Column(children: [teamRow(m.home, homeLoses), teamRow(m.away, awayLoses)])),
                const SizedBox(width: 8),
                Column(children: [score(m.homeGoals, m.homePens, homeLoses), score(m.awayGoals, m.awayPens, awayLoses)]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
