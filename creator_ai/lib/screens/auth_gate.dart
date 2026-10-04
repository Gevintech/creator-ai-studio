import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'auth_screen.dart';
import 'onboarding_screen.dart';
import 'shell_screen.dart';

/// Decides what to show: intro, sign in, email check, or the app.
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
        if (!user.emailVerified) return VerifyEmailScreen(email: user.email ?? '');
        WidgetsBinding.instance.addPostFrameCallback((_) => state.ensureAccountLoaded(user.uid));
        return const ShellScreen();
      },
    );
  }
}

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});
  final String email;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  bool _busy = false;

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      await AuthService.reload();
      if (mounted && !(AuthService.user?.emailVerified ?? false)) {
        showToast(context, 'Not verified yet. Tap the link in your email.');
      }
    } on AuthFailure catch (e) {
      if (mounted) showToast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await AuthService.resendVerification();
      if (mounted) showToast(context, 'Verification email sent');
    } on AuthFailure catch (e) {
      if (mounted) showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.amberGradient),
                    child: const Icon(Icons.mark_email_unread_outlined, size: 44, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 28),
                const Text('Check your email', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Text(
                  'We sent a verification link to\n${widget.email}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, height: 1.5),
                ),
                const SizedBox(height: 32),
                _busy
                    ? const SizedBox(height: 56, child: Center(child: CircularProgressIndicator(color: AppColors.amber)))
                    : AmberButton(label: "I've verified my email", onTap: _check),
                const SizedBox(height: 12),
                TextButton(onPressed: _resend, child: const Text('Resend email', style: TextStyle(color: AppColors.amberLight))),
                TextButton(onPressed: AuthService.signOut, child: const Text('Use a different account', style: TextStyle(color: AppColors.muted))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
