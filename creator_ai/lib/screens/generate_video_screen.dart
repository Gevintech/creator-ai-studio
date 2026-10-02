import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import '../widgets/waveform.dart';
import 'profile_screen.dart';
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
  String? _preset;
  String _duration = '5s';
  String _aspect = '16:9';
  bool _listening = false;
  bool _playing = false;
  double _progress = 0;
  Timer? _timer;
  Creation? _result;

  bool get _generating => _timer != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    if (state.pendingVideoPrompt != null) {
      final p = state.takeVideoPrompt();
      if (p != null) _prompt.text = p;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _prompt.dispose();
    super.dispose();
  }

  void _toggleVoice() {
    setState(() => _listening = !_listening);
    if (_listening) {
      Future<void>.delayed(const Duration(seconds: 3), () {
        if (!mounted || !_listening) return;
        setState(() {
          _listening = false;
          _prompt.text = presetPrompts['Golden Hour']!;
        });
        showToast(context, 'Voice idea captured');
      });
    }
  }

  void _enhance() {
    final base = _prompt.text.trim().isEmpty ? (presetPrompts[_preset] ?? 'A cinematic scene') : _prompt.text.trim();
    if (base.contains('cinematic lighting')) return;
    setState(() => _prompt.text = '$base, cinematic lighting, smooth camera motion, rich amber tones, 4K detail');
    showToast(context, 'Prompt enhanced');
  }

  void _generate() {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    final text = _prompt.text.trim().isNotEmpty ? _prompt.text.trim() : (presetPrompts[_preset] ?? '');
    if (text.isEmpty) {
      showToast(context, 'Describe your video idea or pick a preset');
      return;
    }
    if (!state.spendCredits(_videoCost)) {
      showToast(context, 'Not enough credits');
      return;
    }
    setState(() {
      _progress = 0;
      _result = null;
      _playing = false;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 70), (t) {
      setState(() => _progress = (_progress + 0.015).clamp(0, 1));
      if (_progress >= 1) {
        t.cancel();
        final creation = Creation(
          id: 'vid-${DateTime.now().microsecondsSinceEpoch}',
          type: MediaType.video,
          prompt: text,
          style: _preset ?? 'Custom',
          asset: Assets.all[state.creations.length % Assets.all.length],
          aspect: '$_aspect · $_duration',
          createdAt: DateTime.now(),
        );
        state.addCreations([creation]);
        setState(() {
          _timer = null;
          _result = creation;
        });
        showToast(context, 'Video ready - saved to your Library');
      }
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AppBackdrop(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, navClearance(context)),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            TopBar(
              title: 'Generate Video',
              onBack: widget.onBack,
              trailing: UserAvatar(
                name: state.userName,
                size: 46,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
              ),
            ),
            const SizedBox(height: 18),
            _Preview(
              asset: _result?.asset ?? Assets.silkFigure,
              generating: _generating,
              progress: _progress,
              playing: _playing,
              onTap: () {
                if (_result != null && !_generating) {
                  openDetail(context, _result!.toRef());
                } else if (!_generating) {
                  setState(() => _playing = !_playing);
                }
              },
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Text('Generate Video', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const Spacer(),
                Icon(Icons.bolt_rounded, size: 18, color: AppColors.amberLight),
                Text('${state.credits}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: videoPresets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final p = videoPresets[i];
                  return PillChip(
                    label: p,
                    selected: _preset == p,
                    onTap: () => setState(() {
                      _preset = _preset == p ? null : p;
                      if (_preset != null) _prompt.text = presetPrompts[p] ?? _prompt.text;
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            GlassPanel(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(child: Waveform(active: _listening, height: 48)),
                  const SizedBox(width: 8),
                  CircleIconButton(
                    icon: _listening ? Icons.stop_rounded : Icons.mic_none_rounded,
                    size: 42,
                    tooltip: 'Voice prompt',
                    onTap: _toggleVoice,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: _prompt,
                minLines: 3,
                maxLines: 6,
                style: const TextStyle(fontSize: 15, height: 1.4),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Describe your video idea...',
                  hintStyle: TextStyle(color: AppColors.muted),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                SegmentSelector(
                  label: 'Duration',
                  options: const ['5s', '10s', '15s'],
                  value: _duration,
                  onChanged: (v) => setState(() => _duration = v),
                ),
                SegmentSelector(
                  label: 'Format',
                  options: const ['16:9', '9:16', '1:1'],
                  value: _aspect,
                  onChanged: (v) => setState(() => _aspect = v),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AmberCircleButton(icon: Icons.eco_rounded, tooltip: 'Enhance prompt', onTap: _enhance),
                const SizedBox(width: 14),
                Flexible(child: SparkleButton(label: 'Generate AI Video', loading: _generating, onTap: _generate)),
              ],
            ),
            const SizedBox(height: 8),
            const Center(
              child: Text('Uses $_videoCost credits', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.asset,
    required this.generating,
    required this.progress,
    required this.playing,
    required this.onTap,
  });

  final String asset;
  final bool generating;
  final double progress;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: AppColors.stroke),
          boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.15), blurRadius: 40)],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: AspectRatio(
            aspectRatio: 1.05,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedScale(
                  scale: playing ? 1.1 : 1,
                  duration: const Duration(seconds: 5),
                  child: Image.asset(asset, fit: BoxFit.cover),
                ),
                if (generating) ...[
                  Container(color: Colors.black.withValues(alpha: 0.55)),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 84,
                          height: 84,
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 5,
                            color: AppColors.amber,
                            backgroundColor: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text('${(progress * 100).round()}%',
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          progress < 0.4
                              ? 'Reading your idea...'
                              : progress < 0.8
                                  ? 'Rendering frames...'
                                  : 'Adding final touches...',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ] else
                  Center(child: PlayBadge(size: 60, icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
