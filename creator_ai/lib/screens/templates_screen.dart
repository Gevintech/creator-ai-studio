import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Ready-made prompts by category. Tapping one opens the image studio with it.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TemplatesScreen()));

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              TopBar(title: 'Templates', onBack: () => Navigator.of(context).pop()),
              const SizedBox(height: 6),
              const Text('Pick one, then change the words in [brackets].', style: TextStyle(color: AppColors.muted)),
              for (final group in promptTemplates.entries) ...[
                const SizedBox(height: 18),
                Text(group.key, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final t in group.value) ...[
                  Material(
                    color: AppColors.glass,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      title: Text(t.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(t.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.amberLight),
                      onTap: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        state.openImageStudio(prompt: t.$2);
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
