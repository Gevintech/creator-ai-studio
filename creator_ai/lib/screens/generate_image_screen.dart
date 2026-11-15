import 'dart:async';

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

const _imageCosts = {'Low': 5, 'Medium': 10, 'High': 20};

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
  String _quality = 'Low';
  bool _generating = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    final pending = state.pendingImagePrompt == null ? null : state.takeImagePrompt();
    if (pending != null) _prompt.text = pending;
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
      showToast(context, 'Describe the image you want');
      return;
    }
    final cost = _imageCosts[_quality]!;
    if (state.credits < cost) {
      PaywallScreen.open(context, reason: 'This image needs $cost credits. You have ${state.credits}.');
      return;
    }
    setState(() => _generating = true);
    final err = await state.generate(
      type: MediaType.image,
      prompt: _style == 'None' ? text : '$text, $_style style',
      options: {'quality': _quality.toLowerCase(), 'aspect': _aspect},
      style: '$_style · $_quality',
      aspect: _aspect,
    );
    if (!mounted) return;
    setState(() => _generating = false);
    if (err == 'insufficient_credits') {
      PaywallScreen.open(context, reason: 'You need more credits for this image.');
    } else if (err != null) {
      showToast(context, err);
    } else {
      showToast(context, 'Image ready · ${state.credits} credits left');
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
                    Expanded(child: CompactChoice(value: _style, options: imageStyles.take(4).toList(), onChanged: (v) => setState(() => _style = v))),
                    const SizedBox(width: 8),
                    Expanded(child: CompactChoice(value: _quality, options: _imageCosts.keys.toList(), onChanged: (v) => setState(() => _quality = v))),
                    const SizedBox(width: 8),
                    Expanded(child: CompactChoice(value: _aspect, options: const ['1:1', '4:5', '9:16'], onChanged: (v) => setState(() => _aspect = v))),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              PromptComposer(
                controller: _prompt,
                hint: 'Describe the image you want to create...',
                loading: _generating,
                buttonLabel: 'Create image',
                cost: _imageCosts[_quality]!,
                balance: state.credits,
                leadingIcon: Icons.casino_outlined,
                leadingTooltip: 'Surprise me',
                onLeading: _surprise,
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

class PromptComposer extends StatelessWidget {
  const PromptComposer({super.key, required this.controller, required this.hint, required this.loading, required this.buttonLabel, required this.cost, this.balance, required this.leadingIcon, required this.leadingTooltip, required this.onLeading, required this.onCreate});
  final TextEditingController controller;
  final String hint;
  final bool loading;
  final String buttonLabel;
  final int cost;
  final int? balance;
  final IconData leadingIcon;
  final String leadingTooltip;
  final VoidCallback onLeading;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Column(
        children: [
          TextField(controller: controller, minLines: 2, maxLines: 3, style: const TextStyle(fontSize: 14, height: 1.35), decoration: InputDecoration(border: InputBorder.none, hintText: hint, hintStyle: const TextStyle(color: AppColors.muted))),
          Row(children: [
            CircleIconButton(icon: leadingIcon, size: 40, tooltip: leadingTooltip, onTap: onLeading),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                balance == null ? '$cost credits' : '$cost credits · ${balance! - cost >= 0 ? '${balance! - cost} left after' : 'need ${cost - balance!} more'}',
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(width: 142, child: AmberButton(label: loading ? 'Creating...' : buttonLabel, height: 44, icon: Icons.auto_awesome_rounded, onTap: loading ? null : onCreate)),
          ]),
        ],
      ),
    );
  }
}