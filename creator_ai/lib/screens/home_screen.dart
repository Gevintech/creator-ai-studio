import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../services/photo.dart';
import '../widgets/media_card.dart';
import '../widgets/tool_runner.dart';
import 'music_screen.dart';
import 'templates_screen.dart';
import 'voice_screen.dart';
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
              if (state.dailyAvailable) SliverToBoxAdapter(child: _DailyCreditsCard(state: state)),
              const SliverToBoxAdapter(child: _SectionTitle('Create')),
              SliverToBoxAdapter(child: _QuickActions(state: state)),
              const SliverToBoxAdapter(child: _SectionTitle('AI effects · use your photo')),
              SliverToBoxAdapter(child: _EffectsRow(state: state)),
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
                          tag: recent[i].type.name.toUpperCase(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: _SectionTitle('Trending now')),
              SliverToBoxAdapter(child: _FeaturedDeck(back: feedItems[1], front: feedItems[0])),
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
      child: Column(children: [
        Row(children: [
          tile(Icons.image_rounded, 'Image', 'Create & edit', () => state.openImageStudio()),
          const SizedBox(width: 10),
          tile(Icons.videocam_rounded, 'Video', 'Text or photo', () => state.openVideoStudio()),
          const SizedBox(width: 10),
          tile(Icons.music_note_rounded, 'Music', 'Songs & beats', () => MusicScreen.open(context)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          tile(Icons.record_voice_over_rounded, 'Voice', 'Talking photo', () => VoiceScreen.open(context)),
          const SizedBox(width: 10),
          tile(Icons.dashboard_customize_rounded, 'Templates', 'Ready ideas', () => TemplatesScreen.open(context)),
          const SizedBox(width: 10),
          tile(Icons.forum_rounded, 'Chat', 'Get ideas', () => state.setTab(3)),
        ]),
      ]),
    );
  }
}

class _DailyCreditsCard extends StatefulWidget {
  const _DailyCreditsCard({required this.state});
  final AppState state;

  @override
  State<_DailyCreditsCard> createState() => _DailyCreditsCardState();
}

class _DailyCreditsCardState extends State<_DailyCreditsCard> {
  bool _busy = false;

  Future<void> _claim() async {
    setState(() => _busy = true);
    final msg = await widget.state.claimDailyCredits();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
            child: const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 21),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Free daily credits', style: TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(height: 2),
              Text('Claim daily · bonus every 7 days in a row', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          SizedBox(width: 92, child: AmberButton(label: _busy ? '...' : 'Claim', height: 40, onTap: _busy ? null : _claim)),
        ]),
      ),
    );
  }
}

class _EffectsRow extends StatelessWidget {
  const _EffectsRow({required this.state});
  final AppState state;

  Future<void> _use(BuildContext context, AiEffect effect) async {
    PickedPhoto? photo;
    try {
      photo = await PhotoService.pick();
    } on PhotoError catch (e) {
      if (context.mounted) showToast(context, e.message);
      return;
    } catch (_) {
      if (context.mounted) showToast(context, 'Could not open your photos.');
      return;
    }
    if (photo == null || !context.mounted) return;
    if (effect.tool == 'talk') {
      VoiceScreen.open(context, photo: photo);
    } else if (effect.tool != null) {
      runImageTool(context, effect.tool!, photo: photo);
    } else if (effect.type == MediaType.video) {
      state.openVideoStudio(prompt: effect.prompt, photo: photo);
    } else {
      state.openImageStudio(prompt: effect.prompt, photo: photo);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 118,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        scrollDirection: Axis.horizontal,
        itemCount: aiEffects.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final e = aiEffects[i];
          return Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              width: 96,
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: e.colors)),
              child: InkWell(
                onTap: () => _use(context, e),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(e.icon, color: Colors.white, size: 26),
                      const Spacer(),
                      if (e.tool != null)
                        Text('${toolCosts[e.tool] ?? ''}', style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800))
                      else if (e.type == MediaType.video)
                        const Icon(Icons.videocam_rounded, color: Colors.white70, size: 15),
                    ]),
                    const Spacer(),
                    Text(e.name, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white, height: 1.15)),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
