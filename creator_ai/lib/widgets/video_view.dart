import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// Plays a generated video from its web address. Tap to play or pause.
class VideoView extends StatefulWidget {
  const VideoView({super.key, required this.url});
  final String url;

  @override
  State<VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<VideoView> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c.setLooping(true);
    _c.initialize().then((_) {
      if (mounted) {
        setState(() {});
        _c.play();
      }
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(color: AppColors.surface, child: Center(child: Text('Could not play this video'))),
      );
    }
    if (!_c.value.isInitialized) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: AppColors.surface,
          child: Center(child: CircularProgressIndicator(color: AppColors.amber)),
        ),
      );
    }
    return GestureDetector(
      onTap: () => setState(() => _c.value.isPlaying ? _c.pause() : _c.play()),
      child: AspectRatio(
        aspectRatio: _c.value.aspectRatio,
        child: Stack(fit: StackFit.expand, children: [
          VideoPlayer(_c),
          if (!_c.value.isPlaying) const Center(child: PlayBadge(size: 64)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VideoProgressIndicator(_c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: AppColors.amber)),
          ),
        ]),
      ),
    );
  }
}
