import 'package:flutter/material.dart';

import 'paywall_screen.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();

  static const _suggestions = [
    'Give me 3 video ideas',
    'Write an image prompt for a fire flower',
    'Make a video of an astronaut on Mars',
    'Poster idea for my music album',
  ];

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final value = (text ?? _input.text).trim();
    if (value.isEmpty) return;
    final state = AppScope.read(context);
    _input.clear();
    state.sendChat(value).then((_) {
      if (mounted && state.chatNeedsCredits) {
        state.chatNeedsCredits = false;
        PaywallScreen.open(context, reason: 'You are out of credits. Get more to keep chatting.');
      }
    });
  }

  Future<void> _confirmClear() async {
    final state = AppScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('Clear conversation?'),
        content: const Text('This removes all messages stored on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) await state.clearChat();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reversed = state.messages.reversed.toList();

    return AppBackdrop(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
                    child: const Icon(Icons.local_fire_department_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Creator Chat', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        Text(
                          state.assistantTyping ? 'typing...' : 'Your creative assistant',
                          style: const TextStyle(color: AppColors.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  if (state.messages.isNotEmpty)
                    CircleIconButton(icon: Icons.delete_outline_rounded, tooltip: 'Clear chat', onTap: _confirmClear),
                ],
              ),
            ),
            Expanded(
              child: state.messages.isEmpty
                  ? _EmptyChat(suggestions: _suggestions, onPick: _send)
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: reversed.length + (state.assistantTyping ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (state.assistantTyping) {
                          if (i == 0) return const _TypingBubble();
                          return _Bubble(message: reversed[i - 1]);
                        }
                        return _Bubble(message: reversed[i]);
                      },
                    ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, keyboardOpen ? 12 : navClearance(context) - 10),
              child: GlassPanel(
                blur: true,
                radius: 30,
                padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Ask for an idea or a prompt...',
                          hintStyle: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                    AmberCircleButton(
                      icon: Icons.arrow_upward_rounded,
                      size: 46,
                      tooltip: 'Send',
                      onTap: state.assistantTyping ? null : _send,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.suggestions, required this.onPick});

  final List<String> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      children: [
        Center(
          child: Container(
            width: 86,
            height: 86,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.amberGradient,
              boxShadow: [BoxShadow(color: AppColors.amber.withValues(alpha: 0.4), blurRadius: 40)],
            ),
            child: const Icon(Icons.auto_awesome_rounded, size: 40, color: Colors.white),
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'What will you create today?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text(
          'Brainstorm ideas and get ready-made prompts\nfor the video and image studios.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.4),
        ),
        const SizedBox(height: 28),
        for (final s in suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GestureDetector(
              onTap: () => onPick(s),
              child: GlassPanel(
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: AppColors.amberLight, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s, style: const TextStyle(fontWeight: FontWeight.w600))),
                    const Icon(Icons.north_east_rounded, color: AppColors.muted, size: 16),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final user = message.fromUser;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.8;
    final prompt = message.suggestedPrompt;

    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: user ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: user ? AppColors.amberGradient : null,
                color: user ? null : Colors.white.withValues(alpha: 0.07),
                border: user ? null : Border.all(color: AppColors.stroke),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(22),
                  topRight: const Radius.circular(22),
                  bottomLeft: Radius.circular(user ? 22 : 6),
                  bottomRight: Radius.circular(user ? 6 : 22),
                ),
              ),
              child: SelectableText(
                message.text,
                style: TextStyle(height: 1.45, color: user ? Colors.white : AppColors.text),
              ),
            ),
            if (prompt != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ActionChip(
                    icon: Icons.videocam_rounded,
                    label: 'Make video',
                    onTap: () => AppScope.read(context).openVideoStudio(prompt: prompt),
                  ),
                  _ActionChip(
                    icon: Icons.image_rounded,
                    label: 'Make image',
                    onTap: () => AppScope.read(context).openImageStudio(prompt: prompt),
                  ),
                  _ActionChip(
                    icon: Icons.copy_rounded,
                    label: 'Copy',
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: prompt));
                      showToast(context, 'Prompt copied');
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: AppColors.amber.withValues(alpha: 0.14),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: AppColors.amberLight),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          border: Border.all(color: AppColors.stroke),
          borderRadius: BorderRadius.circular(22),
        ),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (i) {
              final t = ((_c.value * 3) - i).clamp(0.0, 1.0);
              final up = t < 0.5 ? t * 2 : (1 - t) * 2;
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: 8,
                height: 8,
                transform: Matrix4.translationValues(0, -4 * up, 0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.lerp(AppColors.muted, AppColors.amberLight, up),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
