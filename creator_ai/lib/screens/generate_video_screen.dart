import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'generate_image_screen.dart' show CreationStage, CompactChoice, PromptComposer, StudioHeader;
import 'paywall_screen.dart';
import 'shell_screen.dart';

const _videoCosts = {'5s_480p': 40, '10s_480p': 80, '5s_720p': 80, '10s_720p': 170};

class GenerateVideoScreen extends StatefulWidget {
  const GenerateVideoScreen({super.key, this.onBack});
  final VoidCallback? onBack;

  @override
  State<GenerateVideoScreen> createState() => _GenerateVideoScreenState();
}

class _GenerateVideoScreenState extends State<GenerateVideoScreen> {
  final _prompt = TextEditingController();
  String _duration = '5s';
  String _aspect = '16:9';
  String _resolution = '480p';
  int get _cost => _videoCosts['${_duration}_$_resolution']!;
  bool _generating = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    final pending = state.pendingVideoPrompt == null ? null : state.takeVideoPrompt();
    if (pending != null) _prompt.text = pending;
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  void _enhance() {
    final base = _prompt.text.trim().isEmpty ? 'A cinematic scene' : _prompt.text.trim();
    if (!base.contains('smooth camera motion')) {
      setState(() => _prompt.text = '$base, smooth camera motion, cinematic lighting, rich detail');
    }
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    final text = _prompt.text.trim();
    if (text.length < 3) {
      showToast(context, 'Describe the video you want');
      return;
    }
    final cost = _cost;
    if (state.credits < cost) {
      PaywallScreen.open(context, reason: 'This video needs $cost credits. You have ${state.credits}.');
      return;
    }
    setState(() => _generating = true);
    final err = await state.generate(
      type: MediaType.video,
      prompt: text,
      options: {'duration': _duration == '10s' ? 10 : 5, 'resolution': _resolution, 'aspect': _aspect},
      style: 'AI video · $_resolution',
      aspect: '$_aspect · $_duration',
    );
    if (!mounted) return;
    setState(() => _generating = false);
    if (err == 'insufficient_credits') {
      PaywallScreen.open(context, reason: 'You need more credits for this video.');
    } else if (err != null) {
      showToast(context, err);
    } else {
      showToast(context, 'Video ready · ${state.credits} credits left');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final videos = state.creations.where((c) => c.type == MediaType.video).toList();

    return AppBackdrop(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, keyboardOpen ? 10 : navClearance(context)),
          child: Column(
            children: [
              StudioHeader(title: 'Create video', icon: Icons.videocam_rounded, credits: state.credits, onBack: widget.onBack),
              const SizedBox(height: 10),
              Expanded(child: CreationStage(items: videos, fallbackAsset: Assets.silkFigure, generating: _generating, emptyTitle: 'Your videos will appear here')),
              const SizedBox(height: 10),
              if (!keyboardOpen) ...[
                Row(children: [
                  Expanded(child: CompactChoice(value: _duration, options: const ['5s', '10s'], onChanged: (v) => setState(() => _duration = v))),
                  const SizedBox(width: 8),
                  Expanded(child: CompactChoice(value: _resolution, options: const ['480p', '720p'], onChanged: (v) => setState(() => _resolution = v))),
                  const SizedBox(width: 8),
                  Expanded(child: CompactChoice(value: _aspect, options: const ['16:9', '9:16', '1:1'], onChanged: (v) => setState(() => _aspect = v))),
                ]),
                const SizedBox(height: 10),
              ],
              PromptComposer(
                controller: _prompt,
                hint: 'Describe the video you want to create...',
                loading: _generating,
                buttonLabel: 'Create video',
                cost: _cost,
                balance: state.credits,
                leadingIcon: Icons.auto_fix_high_rounded,
                leadingTooltip: 'Enhance prompt',
                onLeading: _enhance,
                onCreate: _generate,
              ),
            ],
          ),
        ),
      ),
    );
  }
}