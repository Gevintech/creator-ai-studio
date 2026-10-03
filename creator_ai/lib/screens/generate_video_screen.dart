import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'generate_image_screen.dart' show CreationStage, CompactChoice, PromptComposer, StudioHeader;
import 'paywall_screen.dart';
import 'shell_screen.dart';

const _videoCost = 10;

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
    if (text.isEmpty) {
      showToast(context, 'Describe the video you want');
      return;
    }
    if (!state.spendCredits(_videoCost)) {
      PaywallScreen.open(context, reason: 'You are out of credits. Get more to keep creating.');
      return;
    }
    setState(() => _generating = true);
    await Future<void>.delayed(const Duration(milliseconds: 2800));
    if (!mounted) return;
    final creation = Creation(
      id: 'vid-${DateTime.now().microsecondsSinceEpoch}',
      type: MediaType.video,
      prompt: text,
      style: 'AI video',
      asset: Assets.all[state.creations.length % Assets.all.length],
      aspect: '$_aspect · $_duration',
      createdAt: DateTime.now(),
    );
    await state.addCreations([creation]);
    if (!mounted) return;
    setState(() => _generating = false);
    showToast(context, 'Video created and added to Home');
    final short = text.length > 60 ? '${text.substring(0, 60)}…' : text;
    await state.notify('Your video is ready', '"$short" was added to your creations.', 'video');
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
                  Expanded(child: CompactChoice(value: _duration, options: const ['5s', '10s', '15s'], onChanged: (v) => setState(() => _duration = v))),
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
                cost: _videoCost,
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