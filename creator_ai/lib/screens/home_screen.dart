import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'shell_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _category = 'All';

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = _category == 'All' ? feedItems : feedItems.where((f) => f.category == _category).toList();
    final recent = state.creations.take(8).toList();

    return AppBackdrop(
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    UserAvatar(
                      name: state.userName,
                      size: 52,
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Creator Ai',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(Icons.local_fire_department_rounded, size: 16, color: AppColors.amberLight),
                            ],
                          ),
                          Text(
                            _greeting,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    CircleIconButton(
                      icon: Icons.search_rounded,
                      tooltip: 'Search',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
                    ),
                    const SizedBox(width: 10),
                    CircleIconButton(
                      icon: Icons.notifications_none_rounded,
                      tooltip: 'Notifications',
                      showDot: state.unreadCount > 0,
                      onTap: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 68,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                  scrollDirection: Axis.horizontal,
                  itemCount: feedCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => PillChip(
                    label: feedCategories[i],
                    selected: feedCategories[i] == _category,
                    onTap: () => setState(() => _category = feedCategories[i]),
                  ),
                ),
              ),
            ),
            if (_category == 'All') ...[
              if (recent.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                    child: Row(children: [
                      const Expanded(child: Text('Recently created', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                      Text('${recent.length}', style: const TextStyle(color: AppColors.amberLight, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 184,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      scrollDirection: Axis.horizontal,
                      itemCount: recent.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => SizedBox(
                        width: 126,
                        child: MediaCard(
                          media: recent[i].toRef(),
                          aspectRatio: 0.82,
                          radius: 20,
                          showCaption: false,
                          tag: recent[i].type == MediaType.video ? 'VIDEO' : 'IMAGE',
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: _SectionTitle('Trending now')),
              SliverToBoxAdapter(child: _FeaturedDeck(back: feedItems[1], front: feedItems[0])),
              SliverToBoxAdapter(child: _QuickActions(state: state)),
              const SliverToBoxAdapter(child: _SectionTitle('Explore')),
            ],
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, navClearance(context)),
              sliver: items.isEmpty
                  ? const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: Center(child: Text('Nothing here yet', style: TextStyle(color: AppColors.muted))),
                      ),
                    )
                  : SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 18),
                      itemBuilder: (_, i) => MediaCard(
                        media: items[i].toRef(),
                        tag: items[i].type == MediaType.video ? 'VIDEO  ${items[i].duration}' : items[i].category,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
    );
  }
}

/// Two overlapping tilted cards, as in the reference home screen.
class _FeaturedDeck extends StatelessWidget {
  const _FeaturedDeck({required this.back, required this.front});

  final FeedItem back;
  final FeedItem front;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = width * 0.70;
    return SizedBox(
      height: cardWidth * 1.18 + 30,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 20,
            top: 0,
            width: cardWidth,
            child: Transform.rotate(
              angle: -0.06,
              child: MediaCard(media: back.toRef(), aspectRatio: 0.88, showCaption: false),
            ),
          ),
          Positioned(
            right: 20,
            top: 34,
            width: cardWidth,
            child: Transform.rotate(
              angle: 0.05,
              child: MediaCard(media: front.toRef(), aspectRatio: 0.88),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: GlassPanel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
                    child: Icon(icon, color: Colors.white, size: 20),
                  ),
                  const SizedBox(height: 12),
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Row(
        children: [
          tile(Icons.image_rounded, 'Image', 'Text to image', () => state.openImageStudio()),
          const SizedBox(width: 10),
          tile(Icons.videocam_rounded, 'Video', 'Text to video', () => state.openVideoStudio()),
          const SizedBox(width: 10),
          tile(Icons.forum_rounded, 'Chat', 'Get ideas', () => state.setTab(3)),
        ],
      ),
    );
  }
}
