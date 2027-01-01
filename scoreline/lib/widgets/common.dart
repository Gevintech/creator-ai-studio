import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../services/logos.dart';
import '../services/ads.dart';
import '../config.dart';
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
    final fg = selected && !outlined ? C.onLime : (selected ? C.text : C.muted2);
    return Material(
      color: selected ? (outlined ? C.selected : C.lime) : C.card,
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
          child: Icon(icon, color: C.accent, size: 30),
        ),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(body!, textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.4)),
        ],
        if (action != null) ...[
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.onLime, shape: const StadiumBorder()),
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
          child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: active ? C.onLime : C.text)),
        ),
      ),
    );
  }
}

/// The club crest (from TheSportsDB, by name), or a round badge with the team's
/// initials while the crest loads or when there is none.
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
    return ValueListenableBuilder<int>(
      valueListenable: Logos.changes,
      builder: (context, _, _) {
        final url = Logos.urlFor(name);
        if (url == null) return _initials();
        final test = Logos.testImage;
        if (test != null) return Image(image: test(url), width: size, height: size, fit: BoxFit.contain);
        return SizedBox(
          width: size,
          height: size,
          child: CachedNetworkImage(
            imageUrl: Logos.sized(url, size),
            width: size,
            height: size,
            fit: BoxFit.contain,
            // Decode at the size drawn (crests are up to 350 px): less memory, faster lists.
            memCacheWidth: (size * 3).round(),
            fadeInDuration: const Duration(milliseconds: 120),
            placeholder: (_, _) => _initials(),
            errorWidget: (_, _, _) => _initials(),
          ),
        );
      },
    );
  }

  Widget _initials() {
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
  const LeagueHeader({super.key, required this.label, this.icon, this.badge});
  final String label;
  final IconData? icon;
  final String? badge; // competition crest

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 20, 8),
      child: Row(children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(7), border: Border.all(color: C.line)),
          child: badge != null && badge!.startsWith('https://') && Logos.enabled
              ? Padding(
                  padding: const EdgeInsets.all(2),
                  child: CachedNetworkImage(
                    imageUrl: Logos.sized(badge!, 24),
                    memCacheWidth: 64,
                    fadeInDuration: Duration.zero,
                    errorWidget: (_, _, _) => Icon(icon ?? Icons.emoji_events_rounded, size: 14, color: C.accent),
                    placeholder: (_, _) => Icon(icon ?? Icons.emoji_events_rounded, size: 14, color: C.accent),
                  ),
                )
              : Icon(icon ?? Icons.emoji_events_rounded, size: 14, color: C.accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: C.text, letterSpacing: -0.1)),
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
        child: Text('DELAYED', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: C.amber, letterSpacing: 0.4)),
      );
}

/// One game row: minute column, both teams, both scores.
class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.onTap, this.delayed = false, this.favorite = false, this.alert = false});
  final Game game;
  final VoidCallback onTap;
  final bool delayed;
  final bool favorite;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final live = g.isLive;
    final post = g.state == GameState.post;
    final homeLoses = post && g.homeScore < g.awayScore;
    final awayLoses = post && g.awayScore < g.homeScore;
    Widget teamRow(String name, bool loses, int reds) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            TeamBadge(name: name, size: 26),
            const SizedBox(width: 10),
            Flexible(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: loses ? C.muted2 : C.text)),
            ),
            for (var i = 0; i < reds && i < 3; i++) const Padding(padding: EdgeInsets.only(left: 5), child: RedCardIcon()),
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
            gradient: live ? LinearGradient(colors: [C.liveCard, C.card]) : null,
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
                    if (pre && !g.isPrimary && !g.isFixture)
                      Icon(Icons.schedule_rounded, size: 18, color: C.muted)
                    else
                      Text(
                        g.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: live ? (delayed ? C.amber : C.accent) : C.muted),
                      ),
                    if (live) ...[const SizedBox(height: 6), delayed ? const DelayedTag() : const LiveDot()],
                    if ((favorite || alert) && !live) ...[
                      const SizedBox(height: 4),
                      Icon(alert ? Icons.notifications_active_rounded : Icons.star_rounded, size: 13, color: C.accent),
                    ],
                  ]),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    teamRow(g.home, homeLoses, g.homeRed),
                    teamRow(g.away, awayLoses, g.awayRed),
                    if (pre && !g.isPrimary && g.status.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 34, top: 2),
                        child: Text(g.status,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: C.muted)),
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

/// Small red card next to a team that had a player sent off.
class RedCardIcon extends StatelessWidget {
  const RedCardIcon({super.key, this.yellow = false, this.size = 11});
  final bool yellow;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size * 0.72,
        height: size,
        decoration: BoxDecoration(color: yellow ? const Color(0xFFFFC400) : C.live, borderRadius: BorderRadius.circular(2)),
      );
}

/// "ScoreMate" with a football as the "o" and "Mate" in the accent colour.
class AppTitle extends StatelessWidget {
  const AppTitle({super.key, this.size = 26});
  final double size;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: C.text, height: 1.1);
    return Semantics(
      label: AppConfig.appName,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
        Text('Sc', style: style),
        Padding(
          padding: EdgeInsets.only(left: size * 0.03, right: size * 0.03, top: size * 0.1),
          child: Image.asset('assets/brand/ball.png', width: size * 0.62, height: size * 0.62),
        ),
        Text('re', style: style),
        Text('Mate', style: style.copyWith(color: C.accent)),
      ]),
    );
  }
}

/// Rounded card with an optional title, used for sections on detail pages.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16)});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(20)),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  Expanded(
                    child: Text(title!.toUpperCase(),
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: C.muted)),
                  ),
                  ?trailing,
                ]),
              ),
            child,
          ]),
        ),
      ),
    );
  }
}

/// Recent results as W / D / L squares (newest last).
/// Recent results as small dots (green win, grey draw, red loss), newest last.
class FormDots extends StatelessWidget {
  const FormDots({super.key, required this.form, this.size = 8});
  final String form;
  final double size;
  @override
  Widget build(BuildContext context) {
    final all = form.toUpperCase().split('').where((c) => 'WDL'.contains(c)).toList();
    final letters = all.length > 5 ? all.sublist(all.length - 5) : all;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final c in letters)
        Container(
          width: size,
          height: size,
          margin: EdgeInsets.symmetric(horizontal: size * 0.22),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: switch (c) {
              'W' => const Color(0xFF22C55E),
              'L' => C.live,
              _ => const Color(0xFF9AA6B4),
            },
          ),
        ),
    ]);
  }
}

class FormBadges extends StatelessWidget {
  const FormBadges({super.key, required this.form, this.size = 20});
  final String form;
  final double size;
  @override
  Widget build(BuildContext context) {
    final all = form.toUpperCase().split('').where((c) => 'WDL'.contains(c)).toList();
    final letters = all.length > 5 ? all.sublist(all.length - 5) : all;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
      for (final c in letters)
        Container(
          width: size,
          height: size,
          margin: const EdgeInsets.only(right: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            color: switch (c) {
              'W' => const Color(0xFF22B455),
              'L' => C.live,
              _ => const Color(0xFF8A96A3),
            },
          ),
          child: Text(c, style: TextStyle(fontSize: size * 0.5, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
      ]),
    );
  }
}

/// Label / value row inside a [SectionCard].
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: C.muted),
          const SizedBox(width: 12),
          SizedBox(width: 92, child: Text(label, style: TextStyle(color: C.muted, fontSize: 13))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
        ]),
      );
}

/// Error with a retry button, for pages that load from the API.
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => MessageView(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load this",
        body: error is Exception && '$error'.length < 120 ? '$error' : 'Check your connection and try again.',
        action: 'Try again',
        onAction: onRetry,
      );
}

/// Opens a web link outside the app.
Future<void> openLink(String url) async {
  final u = Uri.tryParse(url);
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) return;
  Ads.skipNextAppOpen();
  await launchUrl(u, mode: LaunchMode.externalApplication);
}

/// App bar used by every detail page.
PreferredSizeWidget detailBar(BuildContext context, String title, {List<Widget> actions = const [], PreferredSizeWidget? bottom}) =>
    AppBar(
      backgroundColor: C.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: C.text,
      elevation: 0,
      titleSpacing: 0,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      actions: [...actions, const SizedBox(width: 6)],
      bottom: bottom,
    );

/// Scrollable lime tab bar used under detail headers.
class PillTabBar extends StatelessWidget implements PreferredSizeWidget {
  const PillTabBar({super.key, required this.tabs});
  final List<String> tabs;
  @override
  Size get preferredSize => const Size.fromHeight(50);
  @override
  Widget build(BuildContext context) => Container(
        height: 50,
        alignment: Alignment.centerLeft,
        child: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(20)),
          labelColor: C.onLime,
          unselectedLabelColor: C.muted2,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          splashBorderRadius: BorderRadius.circular(20),
          tabs: [for (final t in tabs) Tab(height: 36, text: t)],
        ),
      );
}
