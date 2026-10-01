import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.media});

  final MediaRef media;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  bool _playing = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final media = widget.media;
    final isVideo = media.type == MediaType.video;
    final isOwn = state.creations.any((c) => c.id == media.id);

    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              TopBar(
                title: isVideo ? 'Video' : 'Image',
                onBack: () => Navigator.of(context).pop(),
                trailing: HeartButton(
                  size: 46,
                  active: state.isFavorite(media.id),
                  onTap: () => state.toggleFavorite(media.id),
                ),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: isVideo ? () => setState(() => _playing = !_playing) : null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: AspectRatio(
                    aspectRatio: 0.8,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Hero(
                          tag: 'media-${media.id}',
                          child: AnimatedScale(
                            scale: _playing ? 1.08 : 1,
                            duration: const Duration(seconds: 6),
                            child: Image.asset(media.asset, fit: BoxFit.cover),
                          ),
                        ),
                        if (isVideo)
                          Center(
                            child: PlayBadge(
                              size: 64,
                              icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(media.title, style: const TextStyle(fontSize: 22, height: 1.25, fontWeight: FontWeight.w800)),
              if (media.subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(media.subtitle, style: const TextStyle(color: AppColors.muted)),
              ],
              const SizedBox(height: 18),
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Prompt', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: media.prompt));
                            showToast(context, 'Prompt copied');
                          },
                          child: const Icon(Icons.copy_rounded, size: 18, color: AppColors.amberLight),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(media.prompt, style: const TextStyle(height: 1.45)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              AmberButton(
                label: isVideo ? 'Remix this video' : 'Remix this image',
                icon: Icons.auto_awesome_rounded,
                onTap: () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  if (isVideo) {
                    state.openVideoStudio(prompt: media.prompt);
                  } else {
                    state.openImageStudio(prompt: media.prompt);
                  }
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Action(
                      icon: Icons.download_rounded,
                      label: 'Save',
                      onTap: () => showToast(context, state.hdExports ? 'Saved in HD' : 'Saved'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Action(
                      icon: Icons.ios_share_rounded,
                      label: 'Share',
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: '${media.title}\n\nMade with Creator Ai'));
                        showToast(context, 'Share text copied');
                      },
                    ),
                  ),
                  if (isOwn) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Action(
                        icon: Icons.delete_outline_rounded,
                        label: 'Delete',
                        onTap: () async {
                          final nav = Navigator.of(context);
                          await state.deleteCreation(media.id);
                          nav.pop();
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassPanel(
        radius: 20,
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: AppColors.amberLight),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
