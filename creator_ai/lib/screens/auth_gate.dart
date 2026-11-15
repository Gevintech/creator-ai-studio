import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../state/app_state.dart';
import 'auth_screen.dart';
import 'onboarding_screen.dart';
import 'shell_screen.dart';

/// Decides what to show: intro, sign in, or the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.onboarded) return const OnboardingScreen();
    return StreamBuilder<User?>(
      stream: AuthService.changes(),
      initialData: AuthService.user,
      builder: (context, snap) {
        final user = snap.data;
        if (user == null) return const AuthScreen();
        final name = user.displayName;
        if (name != null && name.isNotEmpty && name != state.userName) {
          WidgetsBinding.instance.addPostFrameCallback((_) => state.setName(name));
        }
        WidgetsBinding.instance.addPostFrameCallback((_) => state.ensureAccountLoaded(user.uid));
        return const ShellScreen();
      },
    );
  }
}
