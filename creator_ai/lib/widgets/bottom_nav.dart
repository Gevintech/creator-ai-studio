import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Floating amber pill navigation from the reference design.
class CreatorBottomNav extends StatelessWidget {
  const CreatorBottomNav({super.key, required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = [
    (Icons.home_outlined, 'Home'),
    (Icons.videocam_outlined, 'Video'),
    (Icons.local_fire_department_rounded, 'Chat'),
    (Icons.image_outlined, 'Image'),
    (Icons.star_border_rounded, 'Library'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 0, 28, bottom + 14),
      child: Container(
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          gradient: AppColors.navGradient,
          borderRadius: BorderRadius.circular(36),
          boxShadow: [
            BoxShadow(color: AppColors.amber.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 10)),
            BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 20),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < _items.length; i++)
              _NavItem(
                icon: _items[i].$1,
                label: _items[i].$2,
                selected: i == index,
                onTap: () => onChanged(i),
              ),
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
          width: selected ? 54 : 46,
          height: selected ? 54 : 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
            border: Border.all(color: Colors.white.withValues(alpha: selected ? 0 : 0.25)),
          ),
          child: Icon(icon, size: 22, color: selected ? AppColors.burnt : Colors.white),
        ),
      ),
    );
  }
}
