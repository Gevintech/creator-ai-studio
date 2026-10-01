import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Slide {
  const _Slide(this.asset, this.title, this.body);
  final String asset;
  final String title;
  final String body;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  bool _paused = false;

  static const _slides = [
    _Slide(
      Assets.fireFlower,
      'Fast & Easy Ai\nVideo Generation.',
      "Don't just dream, bring your boldest\nideas to life right now.",
    ),
    _Slide(
      Assets.amberEclipse,
      'Stunning Ai\nImage Creation.',
      'Turn a single sentence into cinematic\nartwork in seconds.',
    ),
    _Slide(
      Assets.moltenRibbons,
      'Chat Your Ideas\nInto Reality.',
      'Your creative assistant writes the perfect\nprompt for every idea.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final state = AppScope.read(context);
    await state.completeOnboarding();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => const ShellScreen(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  void _next() {
    if (_page == _slides.length - 1) {
      _finish();
    } else {
      _controller.nextPage(duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final slide = _slides[_page];
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Artwork carousel
          Positioned.fill(
            bottom: size.height * 0.30,
            child: PageView.builder(
              controller: _controller,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(_slides[i].asset, fit: BoxFit.cover),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x66000000), Colors.transparent, Color(0xFF0A0806)],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Brand
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Row(
                children: [
                  const Icon(Icons.local_fire_department_rounded, color: AppColors.amberLight, size: 26),
                  const SizedBox(width: 6),
                  const Text('Creator Ai', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  TextButton(
                    onPressed: _finish,
                    child: const Text('Skip', style: TextStyle(color: AppColors.text)),
                  ),
                ],
              ),
            ),
          ),
          // Pause badge
          Positioned(
            top: size.height * 0.30,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: () => setState(() => _paused = !_paused),
                child: PlayBadge(size: 60, icon: _paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
              ),
            ),
          ),
          // Bottom sheet
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SafeArea(
                top: false,
                child: GlassPanel(
                  blur: true,
                  radius: 36,
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Column(
                          key: ValueKey(_page),
                          children: [
                            Text(
                              slide.title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 32, height: 1.1, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              slide.body,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < _slides.length; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: i == _page ? 22 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: i == _page ? AppColors.amber : Colors.white.withValues(alpha: 0.25),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      AmberButton(
                        label: _page == _slides.length - 1 ? 'Get Started' : 'Next',
                        onTap: _next,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
