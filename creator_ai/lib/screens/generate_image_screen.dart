import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import 'credits_screen.dart';
import 'paywall_screen.dart';
import 'shell_screen.dart';
import 'studio_tools.dart';

/// Credits per image, by quality (keep in sync with the server's IMAGE_COST).
const imageCosts = {'Fast': 2, 'Standard': 4, 'HD': 10, 'Ultra': 25};
const _qualityKey = {'Fast': 'fast', 'Standard': 'low', 'HD': 'medium', 'Ultra': 'high'};

class GenerateImageScreen extends StatefulWidget {
  const GenerateImageScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<GenerateImageScreen> createState() => _GenerateImageScreenState();
}

class _GenerateImageScreenState extends State<GenerateImageScreen> with StudioTools {
  final _prompt = TextEditingController();
  String _style = 'Cinematic';
  String _aspect = '1:1';
  String _quality = 'Standard';
  int _count = 1;

  /// Photo edits can't use Fast (FLUX can't edit photos).
  String get _effectiveQuality => photo != null && _quality == 'Fast' ? 'Standard' : _quality;
  int get _cost => imageCosts[_effectiveQuality]! * _count;
  bool _generating = false;

  @override
  TextEditingController get promptController => _prompt;
  @override
  MediaType get studioType => MediaType.image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    final pendingPhoto = state.pendingImagePhoto == null ? null : state.takeImagePhoto();
    final pending = state.pendingImagePrompt == null ? null : state.takeImagePrompt();
    if (pending != null) _prompt.text = pending;
    if (pendingPhoto != null) photo = pendingPhoto;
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
    ];
    setState(() => _prompt.text = ideas[DateTime.now().second % ideas.length]);
  }

  Future<void> _generate() async {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    final text = _prompt.text.trim();
    if (text.length < 3) {
      showToast(context, photo == null ? 'Describe the image you want' : 'Describe how to change your photo');
      return;
    }
    final cost = _cost;
    if (state.credits < cost) {
      PaywallScreen.open(context, reason: 'This image needs $cost credits. You have ${state.credits}.');
      return;
    }
    setState(() => _generating = true);
    // A photo edit follows the user's words only; styles are for new images.
    final useStyle = photo == null && _style != 'None';
    final err = await state.generate(
      type: MediaType.image,
      prompt: useStyle ? '$text, $_style style' : text,
      options: {'quality': _qualityKey[_effectiveQuality], 'aspect': _aspect, 'count': _count},
      style: photo == null ? '$_style · $_effectiveQuality' : 'Photo edit · $_effectiveQuality',
      aspect: _aspect,
      photo: photo,
    );
    if (!mounted) return;
    setState(() => _generating = false);
    if (err == 'insufficient_credits') {
      PaywallScreen.open(context, reason: 'You need more credits for this image.');
    } else if (err != null) {
      showToast(context, err);
    } else {
      showToast(context, '${_count > 1 ? '$_count images' : 'Image'} ready · ${state.credits} credits left');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final images = state.creations.where((c) => c.type == MediaType.image).toList();

    return AppBackdrop(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, keyboardOpen ? 10 : navClearance(context)),
          child: Column(
            children: [
              StudioHeader(
                title: 'Create image',
                icon: Icons.image_rounded,
                credits: state.credits,
                onBack: widget.onBack,
              ),
              const SizedBox(height: 10),
              Expanded(
                child: CreationStage(
                  items: images,
                  fallbackAsset: Assets.fireFlower,
                  generating: _generating,
                  emptyTitle: 'Your images will appear here',
                ),
              ),
              const SizedBox(height: 10),
              if (!keyboardOpen) ...[
                Row(
                  children: [
                    if (photo == null) ...[
                      Expanded(child: CompactChoice(value: _style, options: imageStyles.take(4).toList(), onChanged: (v) => setState(() => _style = v))),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: CompactChoice(
                        value: _effectiveQuality,
                        options: [for (final q in imageCosts.keys) if (photo == null || q != 'Fast') q],
                        onChanged: (v) => setState(() => _quality = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: CompactChoice(value: _aspect, options: const ['1:1', '4:5', '9:16', '16:9'], onChanged: (v) => setState(() => _aspect = v))),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 64,
                      child: CompactChoice(value: '×$_count', options: const ['×1', '×2', '×4'], onChanged: (v) => setState(() => _count = int.parse(v.substring(1)))),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              PromptComposer(
                controller: _prompt,
                hint: photo == null ? 'Describe the image you want to create...' : 'How should your photo change? e.g. turn me into an anime hero',
                loading: _generating,
                buttonLabel: photo == null ? 'Create image' : 'Edit photo',
                cost: _cost,
                balance: state.credits,
                photo: photo?.bytes,
                photoLabel: 'Editing your photo',
                onRemovePhoto: removePhoto,
                actions: [
                  ComposerAction(icon: Icons.add_photo_alternate_outlined, tooltip: 'Use my photo', onTap: _generating ? null : pickPhoto, active: photo != null),
                  ComposerAction(icon: Icons.auto_fix_high_rounded, tooltip: 'AI enhance prompt', onTap: _generating ? null : enhancePrompt, busy: enhancing),
                  if (photo == null) ComposerAction(icon: Icons.casino_outlined, tooltip: 'Surprise me', onTap: _surprise),
                ],
                onCreate: _generate,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StudioHeader extends StatelessWidget {
  const StudioHeader({super.key, required this.title, required this.icon, required this.credits, this.onBack});
  final String title;
  final IconData icon;
  final int credits;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          if (onBack != null) CircleIconButton(icon: Icons.chevron_left_rounded, size: 42, onTap: onBack, tooltip: 'Home'),
          if (onBack != null) const SizedBox(width: 8),
          Container(width: 38, height: 38, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient), child: Icon(icon, color: Colors.white, size: 20)),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          GestureDetector(
            onTap: () => CreditsScreen.open(context),
            child: GlassPanel(
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.bolt_rounded, size: 17, color: AppColors.amberLight),
                Text('$credits', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 4),
                const Icon(Icons.add_circle_rounded, size: 16, color: AppColors.amberLight),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class CreationStage extends StatelessWidget {
  const CreationStage({super.key, required this.items, required this.fallbackAsset, required this.generating, required this.emptyTitle});
  final List<Creation> items;
  final String fallbackAsset;
  final bool generating;
  final String emptyTitle;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: DecoratedBox(
        decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.stroke), borderRadius: BorderRadius.circular(26)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (items.isEmpty)
              Image.asset(fallbackAsset, fit: BoxFit.cover)
            else
              PageView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final item = items[i];
                  return GestureDetector(
                    onTap: () => openDetail(context, item.toRef()),
                    child: Stack(fit: StackFit.expand, children: [
                      MediaImage(item.asset),
                      if (item.type == MediaType.video) const Center(child: PlayBadge()),
                    ]),
                  );
                },
              ),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC000000)], stops: [0.55, 1]))),
            if (!generating)
              Positioned(left: 16, right: 16, bottom: 14, child: Row(children: [
                Expanded(child: Text(items.isEmpty ? emptyTitle : '${items.length} recent ${items.first.type == MediaType.video ? 'video${items.length == 1 ? '' : 's'}' : 'image${items.length == 1 ? '' : 's'}'}', style: const TextStyle(fontWeight: FontWeight.w800))),
                if (items.length > 1) const Text('Swipe', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ])),
            if (generating)
              Container(
                color: Colors.black.withValues(alpha: 0.68),
                child: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(width: 46, height: 46, child: CircularProgressIndicator(color: AppColors.amber, strokeWidth: 4)),
                  SizedBox(height: 12),
                  Text('Creating...', style: TextStyle(fontWeight: FontWeight.w800)),
                ])),
              ),
          ],
        ),
      ),
    );
  }
}

class CompactChoice extends StatelessWidget {
  const CompactChoice({super.key, required this.value, required this.options, required this.onChanged});
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      initialValue: value,
      color: AppColors.surfaceHigh,
      onSelected: onChanged,
      itemBuilder: (_) => options.map((o) => PopupMenuItem(value: o, child: Text(o))).toList(),
      child: GlassPanel(
        radius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        child: Row(children: [Expanded(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))), const Icon(Icons.expand_more_rounded, size: 18, color: AppColors.amberLight)]),
      ),
    );
  }
}

/// A small round button in the prompt composer.
class ComposerAction {
  const ComposerAction({required this.icon, required this.tooltip, required this.onTap, this.busy = false, this.active = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool busy;
  final bool active;
}

class PromptComposer extends StatelessWidget {
  const PromptComposer({
    super.key,
    required this.controller,
    required this.hint,
    required this.loading,
    required this.buttonLabel,
    required this.cost,
    this.balance,
    required this.actions,
    required this.onCreate,
    this.photo,
    this.photoLabel = 'Your photo',
    this.onRemovePhoto,
  });
  final TextEditingController controller;
  final String hint;
  final bool loading;
  final String buttonLabel;
  final int cost;
  final int? balance;
  final List<ComposerAction> actions;
  final VoidCallback onCreate;
  final Uint8List? photo;
  final String photoLabel;
  final VoidCallback? onRemovePhoto;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Column(
        children: [
          if (photo != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 6),
              child: Row(children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(photo!, width: 44, height: 44, fit: BoxFit.cover)),
                const SizedBox(width: 10),
                Expanded(child: Text(photoLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                CircleIconButton(icon: Icons.close_rounded, size: 32, tooltip: 'Remove photo', onTap: onRemovePhoto),
              ]),
            ),
          TextField(controller: controller, minLines: 2, maxLines: 3, style: const TextStyle(fontSize: 14, height: 1.35), decoration: InputDecoration(border: InputBorder.none, hintText: hint, hintStyle: const TextStyle(color: AppColors.muted))),
          Row(children: [
            for (final a in actions) ...[
              a.busy
                  ? const SizedBox(width: 38, height: 38, child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.amber)))
                  : CircleIconButton(icon: a.icon, size: 38, tooltip: a.tooltip, showDot: a.active, onTap: a.onTap),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                balance == null ? '$cost credits' : '$cost credits · ${balance! - cost >= 0 ? '${balance! - cost} left' : 'need ${cost - balance!} more'}',
                maxLines: 2,
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(width: 132, child: AmberButton(label: loading ? 'Creating...' : buttonLabel, height: 44, icon: Icons.auto_awesome_rounded, onTap: loading ? null : onCreate)),
          ]),
        ],
      ),
    );
  }
}
