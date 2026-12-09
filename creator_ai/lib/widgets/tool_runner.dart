import 'package:flutter/material.dart';

import '../services/photo.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../screens/paywall_screen.dart';
import 'common.dart';
import 'media_card.dart';

/// Credits (keep in sync with the server's UPSCALE_COST / REMOVE_BG_COST).
const toolCosts = {'upscale': 3, 'removebg': 2};
const toolNames = {'upscale': 'HD upscale', 'removebg': 'Remove background'};

/// Runs a quick image tool on a photo or an existing creation, with a progress dialog,
/// then opens the result.
Future<void> runImageTool(BuildContext context, String tool, {PickedPhoto? photo, String? sourceUrl}) async {
  final state = AppScope.read(context);
  final cost = toolCosts[tool]!;
  if (state.credits < cost) {
    PaywallScreen.open(context, reason: '${toolNames[tool]} needs $cost credits. You have ${state.credits}.');
    return;
  }
  final nav = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        content: Row(children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: AppColors.amber, strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(child: Text('${toolNames[tool]}…', style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      ),
    ),
  );
  final err = await state.create(
    kind: tool,
    prompt: toolNames[tool]!,
    style: toolNames[tool]!,
    aspect: tool == 'upscale' ? '2x' : 'PNG',
    photo: photo,
    sourceUrl: sourceUrl,
  );
  nav.pop();
  if (!context.mounted) return;
  if (err == 'insufficient_credits') {
    PaywallScreen.open(context, reason: 'You need more credits for this.');
  } else if (err != null) {
    showToast(context, err);
  } else if (state.lastResults.isNotEmpty) {
    openDetail(context, state.lastResults.first.toRef());
  }
}
