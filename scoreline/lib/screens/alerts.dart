import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';

void _snack(BuildContext context, String text, {SnackBarAction? action}) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(text), action: action, duration: const Duration(seconds: 3)));
}

/// Follow or unfollow a team. The first follow asks for notification permission,
/// so goals for followed teams can arrive while the app is closed.
Future<void> toggleFollow(BuildContext context, String id, String name) async {
  final s = AppScope.read(context);
  final now = s.toggleTeam(id, name);
  if (!now) {
    _snack(context, 'Unfollowed $name');
    return;
  }
  if (id.isEmpty || !s.settings.alertsEnabled) {
    _snack(context, 'Following $name');
    return;
  }
  final ok = await s.ensurePushPermission();
  if (!context.mounted) return;
  _snack(context, ok ? 'Following $name · you will get match alerts' : 'Following $name · turn on notifications for alerts');
}

/// Bell on a match: alerts for this game only.
Future<void> toggleMatchAlert(BuildContext context, Game g) async {
  final s = AppScope.read(context);
  final on = s.toggleMatchAlert(g.id);
  if (!on) {
    _snack(context, 'Alerts off for ${g.home} v ${g.away}');
    return;
  }
  final ok = await s.ensurePushPermission(force: true);
  if (!context.mounted) return;
  _snack(context, ok ? 'Alerts on for ${g.home} v ${g.away}' : 'Allow notifications in your phone settings to get alerts');
}
