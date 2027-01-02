import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/ads.dart';
import '../config.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'alerts_prompt.dart';
import 'article_screen.dart';
import 'following_screen.dart';
import 'leagues_screen.dart';
import 'match_screen.dart';
import 'matches_screen.dart';
import 'more_screen.dart';
import 'news_screen.dart';

/// Starts the score poller, stops it in the background, and shows the maintenance
/// or update screen when the admin turns those on.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  StreamSubscription<String>? _taps;
  StreamSubscription<String>? _linkTaps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = AppScope.read(context);
      s.resume();
      // A tapped alert opens its match, also when it launched the app.
      _taps = s.openMatchRequests.listen((id) {
        if (mounted) openGameById(context, id);
      });
      _linkTaps = s.openLinkRequests.listen((url) {
        if (mounted) openWebPage(context, url, title: 'News');
      });
      s.startPush().then((_) {
        if (mounted) maybeShowAlertsPrompt(context);
      });
      s.startBilling();
    });
  }

  @override
  void dispose() {
    _taps?.cancel();
    _linkTaps?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    AppScope.read(context).setPlatformBrightness(WidgetsBinding.instance.platformDispatcher.platformBrightness);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = AppScope.read(context);
    if (state == AppLifecycleState.resumed) {
      s.resume();
      Ads.onResumed();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      s.pause();
      Ads.onPaused();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final cfg = s.settings;
    if (cfg.maintenance) {
      return BlockScreen(icon: Icons.construction_rounded, title: 'Back soon', body: cfg.maintenanceMessage);
    }
    if (AppConfig.buildNumber > 0 && AppConfig.buildNumber < cfg.minVersionCode) {
      return BlockScreen(
        icon: Icons.system_update_rounded,
        title: 'Update required',
        body: cfg.updateMessage,
        action: 'Update',
        onAction: () => launchUrl(Uri.parse(AppConfig.playStoreUrl), mode: LaunchMode.externalApplication),
      );
    }
    return const _Tabs();
  }
}

class BlockScreen extends StatelessWidget {
  const BlockScreen({super.key, required this.icon, required this.title, required this.body, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: MessageView(icon: icon, title: title, body: body, action: action, onAction: onAction),
          ),
        ),
      ),
    );
  }
}

/// Tabs with the floating bottom bar from the design. News can be switched off
/// by the admin.
class _Tabs extends StatelessWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final news = s.settings.newsEnabled;
    final tabs = [
      (Icons.sports_soccer_rounded, 'Matches', const MatchesScreen()),
      (Icons.emoji_events_rounded, 'Leagues', const LeaguesScreen()),
      if (news) (Icons.newspaper_rounded, 'News', const NewsScreen()),
      (Icons.star_rounded, 'Following', const FollowingScreen()),
      (Icons.more_horiz_rounded, 'More', const MoreScreen()),
    ];
    final index = s.tab.clamp(0, tabs.length - 1);
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) s.setTab(0);
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: index,
          children: [for (final t in tabs) t.$3],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Container(
            height: 70,
            decoration: BoxDecoration(
              color: C.card2,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: C.border.withValues(alpha: 0.7)),
              boxShadow: [BoxShadow(color: C.shadow, blurRadius: 30, offset: const Offset(0, 10))],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Row(children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        if (i == index) return;
                        s.setTab(i);
                        Ads.onNavigate(context);
                      },
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: index == i ? C.lime : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(tabs[i].$1, size: 22, color: index == i ? C.onLime : C.navIdle),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tabs[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: index == i ? FontWeight.w800 : FontWeight.w600,
                            color: index == i ? C.text : C.navIdle,
                            letterSpacing: -0.1,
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
