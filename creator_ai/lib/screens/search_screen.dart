import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final q = _query.toLowerCase().trim();
    final results = [
      ...state.creations.map((c) => c.toRef()),
      ...feedItems.map((f) => f.toRef()),
    ].where((m) => q.isEmpty || m.title.toLowerCase().contains(q) || m.prompt.toLowerCase().contains(q)).toList();

    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Row(
                  children: [
                    CircleIconButton(icon: Icons.chevron_left_rounded, onTap: () => Navigator.of(context).pop()),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GlassPanel(
                        radius: 26,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            icon: Icon(Icons.search_rounded, color: AppColors.muted),
                            hintText: 'Search creations and prompts',
                            hintStyle: TextStyle(color: AppColors.muted),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: results.isEmpty
                    ? const Center(child: Text('No results', style: TextStyle(color: AppColors.muted)))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.78,
                        ),
                        itemCount: results.length,
                        itemBuilder: (_, i) => MediaCard(media: results[i], aspectRatio: 0.78, radius: 22),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
