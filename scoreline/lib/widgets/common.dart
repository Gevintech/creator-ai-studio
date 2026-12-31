import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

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

/// Round badge with a team's initials (the scores feed has no logos).
class TeamBadge extends StatelessWidget {
  const TeamBadge({super.key, required this.name, this.size = 24});
  final String name;
  final double size;

  static const _palette = [
    Color(0xFFD7263D), Color(0xFF1E88E5), Color(0xFF00897B), Color(0xFF7B1FA2),
    Color(0xFFF57C00), Color(0xFF2E7D32), Color(0xFF5C6BC0), Color(0xFFC2185B),
  ];

  static String initials(String name) {
    final words = name.split(RegExp(r'[\s.\-]+')).where((w) => w.isNotEmpty && !RegExp(r'^\d+$').hasMatch(w)).toList();
    if (words.isEmpty) return name.isEmpty ? '?' : name.characters.first.toUpperCase();
    if (words.length == 1) return words.first.characters.take(2).toString().toUpperCase();
    return (words[0].characters.first + words[1].characters.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = _palette[name.codeUnits.fold<int>(0, (a, b) => a + b) % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.black, 0.45)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: size > 40 ? 2 : 1),
      ),
      child: Text(
        initials(name),
        style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3),
      ),
    );
  }
}

/// Header above a league's games.
class LeagueHeader extends StatelessWidget {
  const LeagueHeader({super.key, required this.label, this.icon});
  final String label;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Row(children: [
        Icon(icon ?? Icons.sports_soccer_rounded, size: 15, color: C.muted2),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.muted2)),
        ),
      ]),
    );
  }
}

/// Amber "Delayed" tag shown instead of the live dot when scores may lag.
class DelayedTag extends StatelessWidget {
  const DelayedTag({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(color: C.amber.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
        child: const Text('DELAYED', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: C.amber, letterSpacing: 0.4)),
      );
}

/// One game row: minute column, both teams, both scores.
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.onTap, this.delayed = false, this.favorite = false});
  final Game game;
  final VoidCallback onTap;
  final bool delayed;
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final live = g.isLive;
    final post = g.state == GameState.post;
    final homeLoses = post && g.homeScore < g.awayScore;
    final awayLoses = post && g.awayScore < g.homeScore;
    Widget teamRow(String name, bool loses) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            TeamBadge(name: name, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: loses ? C.muted2 : C.text)),
            ),
          ]),
        );
    Widget score(int n, bool loses) => SizedBox(
          height: 30,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              g.hasScore ? '$n' : '',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: loses ? C.dim : C.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        );
    final pre = g.state == GameState.pre;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: C.card,
            gradient: live ? const LinearGradient(colors: [Color(0xFF16202A), C.card]) : null,
            border: live ? Border(left: BorderSide(color: delayed ? C.amber : C.lime, width: 3)) : null,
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
                    if (pre)
                      const Icon(Icons.schedule_rounded, size: 18, color: C.muted)
                    else
                      Text(
                        g.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: live ? (delayed ? C.amber : C.lime) : C.muted),
                      ),
                    if (live) ...[const SizedBox(height: 6), delayed ? const DelayedTag() : const LiveDot()],
                    if (favorite && !live) ...[
                      const SizedBox(height: 4),
                      const Icon(Icons.star_rounded, size: 13, color: C.lime),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    teamRow(g.home, homeLoses),
                    teamRow(g.away, awayLoses),
                    if (pre && g.status.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 34, top: 2),
                        child: Text(g.status,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.muted)),
                      ),
                  ]),
                ),
                const SizedBox(width: 8),
                Column(children: [score(g.homeScore, homeLoses), score(g.awayScore, awayLoses)]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
