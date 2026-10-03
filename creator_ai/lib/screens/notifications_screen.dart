import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppScope.read(context);
  }

  @override
  void dispose() {
    // Opening the inbox marks everything as read.
    final state = _state;
    if (state != null && state.unreadCount > 0) state.markAllRead();
    super.dispose();
  }

  static IconData _icon(String kind) => switch (kind) {
        'video' => Icons.videocam_rounded,
        'image' => Icons.image_rounded,
        'credits' => Icons.bolt_rounded,
        'pro' => Icons.workspace_premium_rounded,
        _ => Icons.auto_awesome_rounded,
      };

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m';
    if (d.inDays < 1) return '${d.inHours}h';
    return '${d.inDays}d';
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = state.inbox;
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              TopBar(
                title: 'Notifications',
                onBack: () => Navigator.of(context).pop(),
                trailing: items.isEmpty
                    ? null
                    : TextButton(
                        onPressed: state.clearInbox,
                        child: const Text('Clear', style: TextStyle(color: AppColors.amberLight)),
                      ),
              ),
              const SizedBox(height: 16),
              GlassPanel(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: SwitchListTile(
                  value: state.notifications,
                  onChanged: state.setNotifications,
                  secondary: const Icon(Icons.notifications_active_outlined, color: AppColors.amberLight),
                  title: const Text('Daily inspiration', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('One creative idea every day, plus alerts when creations are ready',
                      style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ),
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Column(children: [
                    Icon(Icons.notifications_none_rounded, size: 56, color: AppColors.muted),
                    SizedBox(height: 12),
                    Text('No notifications yet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                    SizedBox(height: 6),
                    Text('Create an image or video and we will let you know when it is ready.',
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                  ]),
                ),
              for (final InboxItem n in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassPanel(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
                          child: Icon(_icon(n.kind), color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(n.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(n.body, style: const TextStyle(color: AppColors.muted, height: 1.4)),
                            ],
                          ),
                        ),
                        Column(children: [
                          Text(_ago(n.time), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          if (!n.read) ...[
                            const SizedBox(height: 6),
                            Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.amber, shape: BoxShape.circle)),
                          ],
                        ]),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
