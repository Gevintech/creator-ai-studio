import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Floating amber pill navigation from the reference design.
class CreatorBottomNav extends StatelessWidget {
  const CreatorBottomNav({super.key, required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = [
    (Icons.home_outlined, 'Home'),
    (Icons.image_outlined, 'Images'),
    (Icons.videocam_outlined, 'Videos'),
    (Icons.forum_outlined, 'Chat'),
    (Icons.person_outline_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 10),
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          gradient: AppColors.navGradient,
          borderRadius: BorderRadius.circular(36),
          boxShadow: [
            BoxShadow(color: AppColors.amber.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 10)),
            BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 20),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(child: _NavItem(icon: _items[i].$1, label: _items[i].$2, selected: i == index, onTap: () => onChanged(i))),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutBack,
          height: 60,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            color: selected ? Colors.white : Colors.transparent,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 21, color: selected ? AppColors.burnt : Colors.white),
              const SizedBox(height: 3),
              Text(label, maxLines: 1, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: selected ? AppColors.burnt : Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}
