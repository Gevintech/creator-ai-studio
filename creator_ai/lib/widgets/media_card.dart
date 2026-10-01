import 'package:flutter/material.dart';

import '../data/models.dart';
import '../screens/detail_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Large rounded artwork card with heart, play badge and caption.
class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.media,
    this.aspectRatio = 0.92,
    this.tag,
    this.showCaption = true,
    this.radius = 30,
  });

  final MediaRef media;
  final double aspectRatio;
  final String? tag;
  final bool showCaption;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return GestureDetector(
      onTap: () => openDetail(context, media),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: AppColors.stroke),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 24, offset: const Offset(0, 12))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Hero(tag: 'media-${media.id}', child: Image.asset(media.asset, fit: BoxFit.cover)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xCC000000)],
                      stops: [0.45, 1],
                    ),
                  ),
                ),
                if (tag != null)
                  Positioned(
                    top: 14,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.stroke),
                      ),
                      child: Text(tag!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: HeartButton(
                    active: state.isFavorite(media.id),
                    onTap: () => AppScope.read(context).toggleFavorite(media.id),
                  ),
                ),
                if (media.type == MediaType.video) const Center(child: PlayBadge()),
                if (showCaption)
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 18,
                    child: Text(
                      media.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void openDetail(BuildContext context, MediaRef media) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(media: media)));
}
