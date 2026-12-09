import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'notifications_screen.dart';
import 'onboarding_screen.dart';
import 'credits_screen.dart';
import 'paywall_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.embedded = false});

  final bool embedded;

  Future<void> _editName(BuildContext context, AppState state) async {
    final controller = TextEditingController(text: state.userName);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('Your name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Enter your name'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('Save')),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await state.setName(name);
      try {
        await AuthService.updateName(name);
      } catch (_) {}
    }
  }

  void _info(BuildContext context, String title, String body) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceHigh,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(body, style: const TextStyle(color: AppColors.muted, height: 1.5)),
          ],
        ),
      ),
    );
  }

  static const supportEmail = 'Gevintechsolutions@gmail.com';

  Future<void> _contactSupport(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: supportEmail,
      query: 'subject=${Uri.encodeComponent('Creator Ai support')}&body=${Uri.encodeComponent('Account: ${_email() ?? ''}\n\n')}',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened) {
      await Clipboard.setData(const ClipboardData(text: supportEmail));
      if (context.mounted) showToast(context, 'No email app found. Address copied: $supportEmail');
    }
  }

  void _helpCenter(BuildContext context) {
    const faq = [
      ('How do credits work?', 'Images cost 2-25 credits, videos 40-170, songs 10, voice-overs 5, talking photos 60-120 and each chat message 1. Credits never expire. See Buy credits for the full list.'),
      ('My creation failed', 'Failed creations are refunded automatically. Check Credits & history.'),
      ('I paid but have no credits', 'Open Buy credits and tap Retry on the status card. Your payment stays safe until the credits are confirmed.'),
      ('Where are my creations?', 'Recent work is on Home and in My creations. Turn on "Save to gallery" to keep copies on your phone.'),
      ('How do I delete my account?', 'Profile > Delete account removes your sign-in permanently.'),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceHigh,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
          children: [
            const Text('Help center', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final f in faq)
              Theme(
                data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(f.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                  children: [Align(alignment: Alignment.centerLeft, child: Text(f.$2, style: const TextStyle(color: AppColors.muted, height: 1.5)))],
                ),
              ),
            const SizedBox(height: 12),
            AmberButton(label: 'Email support', icon: Icons.mail_outline_rounded, onTap: () {
              Navigator.pop(c);
              _contactSupport(context);
            }),
          ],
        ),
      ),
    );
  }

  String? _email() {
    try {
      return AuthService.user?.email;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _askPassword(BuildContext context, String title, String action, {bool withNew = false}) async {
    final current = TextEditingController();
    final next = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: current, obscureText: true, decoration: const InputDecoration(hintText: 'Current password')),
          if (withNew) TextField(controller: next, obscureText: true, decoration: const InputDecoration(hintText: 'New password (6+ characters)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, withNew ? '${current.text}\u0000${next.text}' : current.text),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final r = await _askPassword(context, 'Change password', 'Update', withNew: true);
    if (r == null || !context.mounted) return;
    final parts = r.split('\u0000');
    if (parts[1].length < 6) return showToast(context, 'New password needs at least 6 characters');
    try {
      await AuthService.changePassword(parts[0], parts[1]);
      if (context.mounted) showToast(context, 'Password updated');
    } on AuthFailure catch (e) {
      if (context.mounted) showToast(context, e.message);
    }
  }

  Future<void> _redeemInvite(BuildContext context, AppState state) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('Enter invite code'),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: "Your friend's code"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('Apply')),
        ],
      ),
    );
    controller.dispose();
    if (code == null || code.trim().isEmpty || !context.mounted) return;
    final msg = await state.redeemInvite(code);
    if (context.mounted) showToast(context, msg);
  }

  Future<void> _deleteAccount(BuildContext context, AppState state) async {
    String? pw;
    if (AuthService.usesGoogle) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: AppColors.surfaceHigh,
          title: const Text('Delete account?'),
          content: const Text('Your account and credits are removed forever. Confirm with Google to continue.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete forever', style: TextStyle(color: AppColors.error))),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    } else {
      pw = await _askPassword(context, 'Delete account?', 'Delete forever');
      if (pw == null || !context.mounted) return;
    }
    try {
      await AuthService.deleteAccount(pw);
      await state.clearChat();
      if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthFailure catch (e) {
      if (context.mounted) showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final email = _email();
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, embedded ? 116 : 32),
            children: [
              TopBar(title: 'Profile', onBack: embedded ? null : () => Navigator.of(context).pop()),
              const SizedBox(height: 20),
              Center(child: UserAvatar(name: state.userName, size: 104)),
              const SizedBox(height: 14),
              Center(
                child: GestureDetector(
                  onTap: () => _editName(context, state),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(state.userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 6),
                      const Icon(Icons.edit_rounded, size: 18, color: AppColors.amberLight),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  '${email != null ? '$email  ·  ' : ''}${state.creations.length} creations',
                  style: const TextStyle(color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: AppColors.amberGradient,
                  boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.3), blurRadius: 30)],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Credits', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(
                            '${state.credits}',
                            style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800),
                          ),
                          const Text('Credits never expire', style: TextStyle(color: Colors.white70)),
                        ],
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.burnt,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      ),
                      onPressed: () => PaywallScreen.open(context),
                      child: Text('Buy Credits', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const _Group('Preferences'),
              GlassPanel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _SwitchRow(
                      icon: Icons.photo_library_outlined,
                      label: 'Save to gallery automatically',
                      value: state.saveToGallery,
                      onChanged: state.setSaveToGallery,
                    ),
                    _SwitchRow(
                      icon: Icons.notifications_none_rounded,
                      label: 'Notifications',
                      value: state.notifications,
                      onChanged: state.setNotifications,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const _Group('Account'),
              GlassPanel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  _LinkRow(icon: Icons.badge_outlined, label: 'Edit name', onTap: () => _editName(context, state)),
                  _LinkRow(icon: Icons.lock_reset_rounded, label: 'Change password', onTap: () => _changePassword(context)),
                  _LinkRow(
                    icon: Icons.logout_rounded,
                    label: 'Sign out',
                    onTap: () async {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      await AuthService.signOut();
                    },
                  ),
                  _LinkRow(icon: Icons.delete_outline_rounded, label: 'Delete account', onTap: () => _deleteAccount(context, state)),
                ]),
              ),
              const SizedBox(height: 20),
              const _Group('Share & updates'),
              GlassPanel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  _LinkRow(
                    icon: Icons.card_giftcard_rounded,
                    label: 'Invite friends · +15 credits each',
                    onTap: () => SharePlus.instance.share(ShareParams(
                      subject: 'Try Creator Ai',
                      text: 'I make AI images, videos and songs with Creator Ai. '
                          '${state.inviteCode != null ? 'Use my invite code ${state.inviteCode} after signing up and we both get 15 free credits! ' : ''}'
                          'https://play.google.com/store/apps/details?id=com.creatorai.pro',
                    )),
                  ),
                  _LinkRow(
                    icon: Icons.redeem_rounded,
                    label: 'Enter an invite code',
                    trailing: state.inviteCode == null ? null : 'Yours: ${state.inviteCode}',
                    onTap: () => _redeemInvite(context, state),
                  ),
                  _LinkRow(
                    icon: Icons.notifications_none_rounded,
                    label: 'Notifications',
                    trailing: state.unreadCount > 0 ? '${state.unreadCount} new' : null,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                  ),
                  _LinkRow(icon: Icons.receipt_long_outlined, label: 'Credits & history', trailing: '${state.credits}', onTap: () => CreditsScreen.open(context)),
                ]),
              ),
              const SizedBox(height: 20),
              const _Group('Your studio'),
              GlassPanel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  _LinkRow(icon: Icons.photo_library_outlined, label: 'My creations', trailing: '${state.creations.length}', onTap: () => _showCreations(context, state)),
                  _LinkRow(icon: Icons.image_outlined, label: 'Create an image', onTap: () => state.openImageStudio()),
                  _LinkRow(icon: Icons.videocam_outlined, label: 'Create a video', onTap: () => state.openVideoStudio()),
                ]),
              ),
              const SizedBox(height: 20),
              const _Group('Support'),
              GlassPanel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _LinkRow(
                      icon: Icons.help_outline_rounded,
                      label: 'Help center',
                      onTap: () => _helpCenter(context),
                    ),
                    _LinkRow(
                      icon: Icons.mail_outline_rounded,
                      label: 'Contact support',
                      trailing: 'Email',
                      onTap: () => _contactSupport(context),
                    ),
                    _LinkRow(
                      icon: Icons.privacy_tip_outlined,
                      label: 'Privacy policy',
                      onTap: () => _info(
                        context,
                        'Privacy policy',
                        'We store your account email, credit balance, purchases and creation history to run the app. '
                            'We also send your device\'s Android ID to our server to prevent free-trial abuse and fraud; it is never shared or used for ads. '
                            'If you sign in with Google we receive your name and email. Purchases and subscriptions are handled by Google Play. '
                            'Prompts, lyrics, chat messages, text for voice-overs and any photos you choose are sent to our AI provider (fal.ai) only to produce your results; we do not keep your photos. '
                            'Chats and settings stay on your device. We never sell your data. '
                            'Delete your account anytime in Profile. Questions: $supportEmail',
                      ),
                    ),
                    _LinkRow(
                      icon: Icons.description_outlined,
                      label: 'Terms of use',
                      onTap: () => _info(
                        context,
                        'Terms of use',
                        'Use Creator Ai responsibly. Do not create content that is illegal, hateful, sexual involving minors, '
                            'or that infringes on the rights of others. Credits are digital goods, never expire and are non-refundable '
                            'except where Google Play policy or law requires. AI results may be inaccurate.',
                      ),
                    ),
                    _LinkRow(
                      icon: Icons.forum_outlined,
                      label: 'Clear chat history',
                      onTap: () async {
                        await state.clearChat();
                        if (context.mounted) showToast(context, 'Chat history cleared');
                      },
                    ),
                    _LinkRow(
                      icon: Icons.replay_rounded,
                      label: 'Replay intro',
                      onTap: () async {
                        final nav = Navigator.of(context);
                        await state.resetOnboarding();
                        nav.pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const OnboardingScreen()),
                          (_) => false,
                        );
                      },
                    ),
                    _LinkRow(
                      icon: Icons.info_outline_rounded,
                      label: 'About Creator Ai',
                      trailing: 'v1.0.0',
                      onTap: () => _info(
                        context,
                        'Creator Ai',
                        'Create cinematic AI images and videos, and brainstorm with your creative assistant.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCreations(BuildContext context, AppState state) {
    _info(
      context,
      'My creations',
      state.creations.isEmpty
          ? 'Your generated images and videos will appear at the top of Home.'
          : 'You have ${state.creations.length} creation${state.creations.length == 1 ? '' : 's'}. They are shown first on Home and in each creation page.',
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 10),
      child: Text(text, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.icon, required this.label, required this.value, required this.onChanged});

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.amberLight),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: () => onChanged(!value),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.icon, required this.label, required this.onTap, this.trailing});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.amberLight),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: trailing != null
          ? Text(trailing!, style: const TextStyle(color: AppColors.muted))
          : const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
      onTap: onTap,
    );
  }
}
