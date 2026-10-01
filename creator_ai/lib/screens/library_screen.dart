import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import 'shell_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _filter = 'All';
  static const _filters = ['All', 'Videos', 'Images', 'Favorites'];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final own = state.creations.map((c) => c.toRef()).toList();

    List<MediaRef> items;
    switch (_filter) {
      case 'Videos':
        items = own.where((m) => m.type == MediaType.video).toList();
        break;
      case 'Images':
        items = own.where((m) => m.type == MediaType.image).toList();
        break;
      case 'Favorites':
        final favFeed = feedItems.where((f) => state.isFavorite(f.id)).map((f) => f.toRef());
        items = [...own.where((m) => state.isFavorite(m.id)), ...favFeed];
        break;
      default:
        items = own;
    }

    final videos = state.creations.where((c) => c.type == MediaType.video).length;
    final images = state.creations.length - videos;

    return AppBackdrop(
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: TopBar(title: 'Library')),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(
                  children: [
                    _Stat(value: '$videos', label: 'Videos'),
                    const SizedBox(width: 10),
                    _Stat(value: '$images', label: 'Images'),
                    const SizedBox(width: 10),
                    _Stat(value: '${state.favorites.length}', label: 'Favorites'),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 66,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => PillChip(
                    label: _filters[i],
                    selected: _filters[i] == _filter,
                    onTap: () => setState(() => _filter = _filters[i]),
                  ),
                ),
              ),
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(32, 24, 32, navClearance(context)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _filter == 'Favorites' ? Icons.favorite_border_rounded : Icons.auto_awesome_outlined,
                        size: 54,
                        color: AppColors.amberLight,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _filter == 'Favorites' ? 'No favorites yet' : 'Nothing created yet',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _filter == 'Favorites'
                            ? 'Tap the heart on any creation to keep it here.'
                            : 'Your generated videos and images will appear here.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.muted, height: 1.4),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: 220,
                        child: AmberButton(
                          label: 'Start creating',
                          height: 52,
                          onTap: () => state.openVideoStudio(),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, navClearance(context)),
                sliver: SliverGrid.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.78,
                  children: [
                    for (final m in items)
                      MediaCard(
                        media: m,
                        aspectRatio: 0.78,
                        radius: 22,
                        tag: m.type == MediaType.video ? 'VIDEO' : null,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GlassPanel(
        radius: 20,
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.amberLight)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
