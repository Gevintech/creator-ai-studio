import 'dart:async';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import 'profile_screen.dart';
import 'shell_screen.dart';

const _imageCost = 2;

class GenerateImageScreen extends StatefulWidget {
  const GenerateImageScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<GenerateImageScreen> createState() => _GenerateImageScreenState();
}

class _GenerateImageScreenState extends State<GenerateImageScreen> {
  final _prompt = TextEditingController();
  String _style = 'Cinematic';
  String _aspect = '1:1';
  String _count = '2';
  bool _generating = false;
  List<Creation> _results = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    if (state.pendingImagePrompt != null) {
      final p = state.takeImagePrompt();
      if (p != null) _prompt.text = p;
    }
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  void _surprise() {
    const ideas = [
      'A glowing fire flower floating in a black void, macro photography',
      'Astronaut silhouette before a colossal amber sun, film still',
      'Molten glass ribbons wrapped around a marble statue, studio light',
      'Golden dust portrait of a dancer mid-spin, long exposure',
    ];
    setState(() => _prompt.text = ideas[DateTime.now().second % ideas.length]);
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    final text = _prompt.text.trim();
    if (text.isEmpty) {
      showToast(context, 'Describe the image you want');
      return;
    }
    final count = int.parse(_count);
    if (!state.spendCredits(_imageCost * count)) {
      showToast(context, 'Not enough credits');
      return;
    }
    setState(() => _generating = true);
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    if (!mounted) return;
    final now = DateTime.now();
    final items = List.generate(
      count,
      (i) => Creation(
        id: 'img-${now.microsecondsSinceEpoch}-$i',
        type: MediaType.image,
        prompt: text,
        style: _style,
        asset: Assets.all[(state.creations.length + i + 1) % Assets.all.length],
        aspect: _aspect,
        createdAt: now,
      ),
    );
    await state.addCreations(items);
    if (!mounted) return;
    setState(() {
      _generating = false;
      _results = items;
    });
    showToast(context, '$count image${count > 1 ? 's' : ''} saved to your Library');
  }

  double get _ratio {
    switch (_aspect) {
      case '4:5':
        return 0.8;
      case '9:16':
        return 9 / 16;
      case '16:9':
        return 16 / 9;
      default:
        return 1;
    }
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
              title: 'Generate Image',
              onBack: widget.onBack,
              trailing: UserAvatar(
                name: state.userName,
                size: 46,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
              ),
            ),
            const SizedBox(height: 18),
            _buildCanvas(),
            const SizedBox(height: 22),
            Row(
              children: [
                const Text('Style', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const Spacer(),
                const Icon(Icons.bolt_rounded, size: 18, color: AppColors.amberLight),
                Text('${state.credits}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: imageStyles.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => PillChip(
                  label: imageStyles[i],
                  selected: imageStyles[i] == _style,
                  onTap: () => setState(() => _style = imageStyles[i]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            GlassPanel(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _prompt,
                      minLines: 3,
                      maxLines: 6,
                      style: const TextStyle(fontSize: 15, height: 1.4),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Describe your image idea...',
                        hintStyle: TextStyle(color: AppColors.muted),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: CircleIconButton(
                      icon: Icons.casino_outlined,
                      size: 40,
                      tooltip: 'Surprise me',
                      onTap: _surprise,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                SegmentSelector(
                  label: 'Aspect ratio',
                  options: const ['1:1', '4:5', '9:16', '16:9'],
                  value: _aspect,
                  onChanged: (v) => setState(() => _aspect = v),
                ),
                SegmentSelector(
                  label: 'Images',
                  options: const ['1', '2', '4'],
                  value: _count,
                  onChanged: (v) => setState(() => _count = v),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AmberCircleButton(icon: Icons.auto_fix_high_rounded, tooltip: 'Surprise me', onTap: _surprise),
                const SizedBox(width: 14),
                Flexible(child: SparkleButton(label: 'Generate AI Image', loading: _generating, onTap: _generate)),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Uses ${_imageCost * int.parse(_count)} credits',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvas() {
    if (_generating) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: AspectRatio(
          aspectRatio: 1.05,
          child: GlassPanel(
            radius: 34,
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 64,
                    height: 64,
                    child: CircularProgressIndicator(color: AppColors.amber, strokeWidth: 4),
                  ),
                  SizedBox(height: 16),
                  Text('Painting your idea...', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (_results.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: AspectRatio(
          aspectRatio: 1.05,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(Assets.fireFlower, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xDD000000)],
                  ),
                ),
              ),
              const Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Text(
                  'Your next masterpiece\nstarts with one sentence.',
                  style: TextStyle(fontSize: 20, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_results.length == 1) {
      return MediaCard(media: _results.first.toRef(), aspectRatio: _ratio.clamp(0.7, 1.4), showCaption: false);
    }
    return GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: _ratio.clamp(0.6, 1.4),
      children: [
        for (final r in _results) MediaCard(media: r.toRef(), aspectRatio: _ratio.clamp(0.6, 1.4), showCaption: false, radius: 22),
      ],
    );
  }
}
