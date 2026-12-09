import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/audio_tile.dart';
import '../widgets/common.dart';
import '../widgets/tool_runner.dart';
import '../widgets/video_view.dart';
import 'music_screen.dart';
import 'profile_screen.dart';
import 'voice_screen.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.media});

  final MediaRef media;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  bool _busy = false;

  Future<void> _save(AppState state, MediaRef media) async {
    if (media.mediaUrl == null) {
      showToast(context, 'Only your own creations can be saved');
      return;
    }
    setState(() => _busy = true);
    final ok = await state.saveToDevice(media.mediaUrl!, media.type);
    if (!mounted) return;
    setState(() => _busy = false);
    if (media.type != MediaType.audio) {
      showToast(context, ok ? 'Saved to your gallery (Creator Ai album)' : 'Could not save. Allow photo access and try again.');
    } else if (!ok) {
      showToast(context, 'Could not download. Check your connection.');
    }
  }

  Future<void> _share(AppState state, MediaRef media) async {
    if (media.mediaUrl == null) {
      await Clipboard.setData(ClipboardData(text: '${media.prompt}\n\nMade with Creator Ai'));
      if (mounted) showToast(context, 'Prompt copied to share');
      return;
    }
    setState(() => _busy = true);
    final ok = await state.shareMedia(media.mediaUrl!, media.type);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) showToast(context, 'Could not download. Check your connection.');
  }

  /// Google Play requires a way to report offensive AI content.
  Future<void> _report(AppState state, MediaRef media) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surfaceHigh,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text('Report this creation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          for (final r in const ['Sexual or nude content', 'Violence or gore', 'Hate or harassment', 'Shows a real person without consent', 'Other problem'])
            ListTile(title: Text(r), onTap: () => Navigator.pop(c, r)),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (reason == null || !mounted) return;
    final uri = Uri(
      scheme: 'mailto',
      path: ProfileScreen.supportEmail,
      query: 'subject=${Uri.encodeComponent('Content report: $reason')}'
          '&body=${Uri.encodeComponent('Reason: $reason\nCreation: ${media.id}\nPrompt: ${media.prompt}\nFile: ${media.mediaUrl ?? '-'}\n\nDetails:\n')}',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (state.creations.any((c) => c.id == media.id)) await state.reportCreation(media.id);
    if (!mounted) return;
    showToast(context, 'Thanks for reporting. We review every report.');
    Navigator.of(context).pop();
  }

  void _remix(AppState state, MediaRef media) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    switch (media.type) {
      case MediaType.video:
        state.openVideoStudio(prompt: media.prompt);
      case MediaType.image:
        state.openImageStudio(prompt: media.prompt);
      case MediaType.audio:
        if (media.subtitle.startsWith('Voice')) {
          VoiceScreen.open(context);
        } else {
          MusicScreen.open(context);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final media = widget.media;
    final isOwn = state.creations.any((c) => c.id == media.id);
    final title = switch (media.type) {
      MediaType.video => 'Video',
      MediaType.image => 'Image',
      MediaType.audio => 'Audio',
    };

    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              TopBar(
                title: title,
                onBack: () => Navigator.of(context).pop(),
                trailing: CircleIconButton(icon: Icons.flag_outlined, size: 42, tooltip: 'Report', onTap: () => _report(state, media)),
              ),
              const SizedBox(height: 16),
              if (media.type == MediaType.video && media.mediaUrl != null)
                ClipRRect(borderRadius: BorderRadius.circular(32), child: VideoView(url: media.mediaUrl!))
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: AspectRatio(
                    aspectRatio: media.type == MediaType.audio ? 1.4 : 0.8,
                    child: Stack(fit: StackFit.expand, children: [
                      // Transparent PNGs (removed backgrounds) show on a checker-like dark tile.
                      const ColoredBox(color: AppColors.surfaceHigh),
                      MediaImage(media.asset),
                      if (media.type == MediaType.audio) ...[
                        const ColoredBox(color: Color(0x99000000)),
                        const Center(child: Icon(Icons.graphic_eq_rounded, size: 72, color: AppColors.amberLight)),
                      ],
                      if (media.type == MediaType.video) const Center(child: PlayBadge(size: 64)),
                    ]),
                  ),
                ),
              if (media.type == MediaType.audio && media.mediaUrl != null) ...[
                const SizedBox(height: 14),
                GlassPanel(radius: 20, padding: const EdgeInsets.all(12), child: AudioPlayerBar(url: media.mediaUrl!, autoplay: true)),
              ],
              const SizedBox(height: 20),
              Text(media.title, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w800)),
              if (media.subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(media.subtitle, style: const TextStyle(color: AppColors.muted)),
              ],
              const SizedBox(height: 18),
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Text('Prompt', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: media.prompt));
                          showToast(context, 'Prompt copied');
                        },
                        child: const Icon(Icons.copy_rounded, size: 18, color: AppColors.amberLight),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Text(media.prompt, style: const TextStyle(height: 1.45)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              AmberButton(
                label: media.type == MediaType.audio ? 'Make another' : 'Remix this ${title.toLowerCase()}',
                icon: Icons.auto_awesome_rounded,
                onTap: () => _remix(state, media),
              ),
              if (media.type == MediaType.image && media.mediaUrl != null) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: _Action(
                      icon: Icons.hd_rounded,
                      label: 'HD upscale · ${toolCosts['upscale']}',
                      onTap: () => runImageTool(context, 'upscale', sourceUrl: media.mediaUrl),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Action(
                      icon: Icons.content_cut_rounded,
                      label: 'Remove BG · ${toolCosts['removebg']}',
                      onTap: () => runImageTool(context, 'removebg', sourceUrl: media.mediaUrl),
                    ),
                  ),
                ]),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _Action(
                      icon: Icons.download_rounded,
                      label: media.type == MediaType.audio ? 'Save' : 'Save',
                      onTap: _busy ? null : () => _save(state, media),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Action(icon: Icons.ios_share_rounded, label: 'Share', onTap: _busy ? null : () => _share(state, media)),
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
              if (_busy) const Padding(padding: EdgeInsets.only(top: 14), child: LinearProgressIndicator(color: AppColors.amber)),
              if (state.watermark && media.type == MediaType.image && media.mediaUrl != null)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Free plan: saved and shared images include a small Creator Ai mark. Any purchase removes it.',
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 11)),
                ),
              const SizedBox(height: 10),
              const Text('AI-generated content. It can be inaccurate or unexpected.',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 11)),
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
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: GlassPanel(
          radius: 20,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(
            children: [
              Icon(icon, color: AppColors.amberLight),
              const SizedBox(height: 6),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
