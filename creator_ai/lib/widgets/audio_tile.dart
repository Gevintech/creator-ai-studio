import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'media_card.dart';

/// Plays an AI song or voice-over from its web address.
class AudioPlayerBar extends StatefulWidget {
  const AudioPlayerBar({super.key, required this.url, this.autoplay = false});
  final String url;
  final bool autoplay;

  @override
  State<AudioPlayerBar> createState() => _AudioPlayerBarState();
}

class _AudioPlayerBarState extends State<AudioPlayerBar> {
  VideoPlayerController? _c;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoplay) _toggle();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_c == null) {
      setState(() => _loading = true);
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      try {
        await c.initialize();
        c.addListener(() {
          if (mounted) setState(() {});
        });
        _c = c;
        await c.play();
      } catch (_) {
        c.dispose();
        _failed = true;
      }
      if (mounted) setState(() => _loading = false);
      return;
    }
    final c = _c!;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      if (c.value.position >= c.value.duration) await c.seekTo(Duration.zero);
      await c.play();
    }
  }

  static String _fmt(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final playing = c?.value.isPlaying ?? false;
    final pos = c?.value.position ?? Duration.zero;
    final dur = c?.value.duration ?? Duration.zero;
    return Row(children: [
      _loading
          ? const SizedBox(width: 44, height: 44, child: Padding(padding: EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.amber)))
          : Material(
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              color: Colors.transparent,
              child: Ink(
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
                child: InkWell(
                  onTap: _failed ? null : _toggle,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(_failed ? Icons.error_outline_rounded : (playing ? Icons.pause_rounded : Icons.play_arrow_rounded), color: Colors.white),
                  ),
                ),
              ),
            ),
      const SizedBox(width: 10),
      Expanded(
        child: _failed
            ? const Text('Could not play this audio', style: TextStyle(color: AppColors.muted, fontSize: 12))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6), overlayShape: SliderComponentShape.noOverlay),
                  child: Slider(
                    value: dur.inMilliseconds == 0 ? 0 : (pos.inMilliseconds / dur.inMilliseconds).clamp(0, 1).toDouble(),
                    activeColor: AppColors.amber,
                    inactiveColor: AppColors.stroke,
                    onChanged: c == null ? null : (v) => c.seekTo(dur * v),
                  ),
                ),
                const SizedBox(height: 4),
                Text(c == null ? 'Tap play' : '${_fmt(pos)} / ${_fmt(dur)}', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
              ]),
      ),
    ]);
  }
}

/// A song / voice-over in a list, with play, open and share.
class AudioCreationTile extends StatelessWidget {
  const AudioCreationTile({super.key, required this.creation, this.autoplay = false});
  final Creation creation;
  final bool autoplay;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    return GlassPanel(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.music_note_rounded, size: 16, color: AppColors.amberLight),
          const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: () => openDetail(context, creation.toRef()),
              child: Text(creation.prompt, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
          IconButton(
            tooltip: 'Share or save',
            icon: const Icon(Icons.ios_share_rounded, size: 19, color: AppColors.amberLight),
            onPressed: () async {
              final ok = await state.shareMedia(creation.mediaUrl!, MediaType.audio);
              if (!ok && context.mounted) showToast(context, 'Could not download. Check your connection.');
            },
          ),
        ]),
        if (creation.mediaUrl != null) AudioPlayerBar(url: creation.mediaUrl!, autoplay: autoplay),
      ]),
    );
  }
}
