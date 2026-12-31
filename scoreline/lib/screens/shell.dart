import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import 'following_screen.dart';
import 'leagues_screen.dart';
import 'matches_screen.dart';
import 'more_screen.dart';

/// Four tabs with the floating bottom bar from the design.
class Shell extends StatelessWidget {
  const Shell({super.key});

  static const _tabs = [
    (Icons.sports_soccer_rounded, 'Matches'),
    (Icons.emoji_events_rounded, 'Leagues'),
    (Icons.star_rounded, 'Following'),
    (Icons.more_horiz_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PopScope(
      canPop: s.tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) s.setTab(0);
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: s.tab,
          children: const [MatchesScreen(), LeaguesScreen(), FollowingScreen(), MoreScreen()],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: C.card2.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 30, offset: Offset(0, 10))],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Row(children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => s.setTab(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(_tabs[i].$1, size: 23, color: s.tab == i ? C.lime : const Color(0xFF6D7887)),
                        const SizedBox(height: 3),
                        Text(
                          _tabs[i].$2,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: s.tab == i ? FontWeight.w700 : FontWeight.w500,
                            color: s.tab == i ? C.lime : const Color(0xFF6D7887),
                          ),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Space at the bottom of each tab so content clears the floating bar.
const navClearance = 110.0;
