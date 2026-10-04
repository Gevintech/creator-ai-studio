import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/bottom_nav.dart';
import '../widgets/upgrade_popup.dart';
import 'chat_screen.dart';
import 'generate_image_screen.dart';
import 'generate_video_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

/// Main app frame: five tabs behind the floating amber navigation.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (mounted) UpgradePopup.maybeShow(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope(
      canPop: state.tabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) state.setTab(0);
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: state.tabIndex,
          children: [
            const HomeScreen(),
            GenerateImageScreen(onBack: () => state.setTab(0)),
            GenerateVideoScreen(onBack: () => state.setTab(0)),
            const ChatScreen(),
            const ProfileScreen(embedded: true),
          ],
        ),
        bottomNavigationBar: keyboardOpen
            ? null
            : CreatorBottomNav(index: state.tabIndex, onChanged: state.setTab),
      ),
    );
  }
}

/// Space to leave at the bottom of scrolling content for the floating nav.
double navClearance(BuildContext context) => 104 + MediaQuery.paddingOf(context).bottom;
