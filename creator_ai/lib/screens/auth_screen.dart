import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Sign in / create account, in the black and amber style.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.startWithSignUp = false});

  final bool startWithSignUp;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _signUp = widget.startWithSignUp;
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_signUp) {
        await AuthService.signUp(_name.text, _email.text, _password.text);
      } else {
        await AuthService.signIn(_email.text, _password.text);
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final controller = TextEditingController(text: _email.text);
    final email = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceHigh,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(c).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Reset password', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text("We'll email you a link to choose a new password.", style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 18),
            _Field(controller: controller, hint: 'Email address', icon: Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress),
            const SizedBox(height: 18),
            AmberButton(label: 'Send reset link', onTap: () => Navigator.pop(c, controller.text)),
          ],
        ),
      ),
    );
    if (email == null || email.trim().isEmpty || !mounted) return;
    try {
      await AuthService.resetPassword(email);
      if (mounted) showToast(context, 'Reset link sent to ${email.trim()}');
    } on AuthFailure catch (e) {
      if (mounted) showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(Assets.fireFlower, fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x330A0806), Color(0xCC0A0806), AppColors.background],
                stops: [0, 0.4, 0.62],
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 120),
                      Text(
                        _signUp ? 'Create your\nstudio.' : 'Welcome\nback.',
                        style: const TextStyle(fontSize: 36, height: 1.1, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _signUp ? 'Sign up to start creating AI images and videos.' : 'Sign in to continue creating.',
                        style: const TextStyle(color: AppColors.muted, fontSize: 15),
                      ),
                      const SizedBox(height: 26),
                      GlassPanel(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_signUp) ...[
                              _Field(
                                controller: _name,
                                hint: 'Your name',
                                icon: Icons.person_outline_rounded,
                                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name' : null,
                              ),
                              const SizedBox(height: 12),
                            ],
                            _Field(
                              controller: _email,
                              hint: 'Email address',
                              icon: Icons.mail_outline_rounded,
                              keyboard: TextInputType.emailAddress,
                              validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
                            ),
                            const SizedBox(height: 12),
                            _Field(
                              controller: _password,
                              hint: 'Password',
                              icon: Icons.lock_outline_rounded,
                              obscure: _hide,
                              onSubmit: (_) => _submit(),
                              suffix: IconButton(
                                icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AppColors.muted),
                                onPressed: () => setState(() => _hide = !_hide),
                              ),
                              validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
                            ),
                            if (!_signUp)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _busy ? null : _forgot,
                                  child: const Text('Forgot password?', style: TextStyle(color: AppColors.amberLight)),
                                ),
                              )
                            else
                              const SizedBox(height: 14),
                            if (_error != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0x33E0482E),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(children: [
                                  const Icon(Icons.error_outline_rounded, color: Color(0xFFFF8A70), size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(_error!, style: const TextStyle(color: Color(0xFFFFC2B3)))),
                                ]),
                              ),
                              const SizedBox(height: 14),
                            ],
                            _busy
                                ? const SizedBox(height: 56, child: Center(child: CircularProgressIndicator(color: AppColors.amber)))
                                : AmberButton(label: _signUp ? 'Create account' : 'Sign in', onTap: _submit),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_signUp ? 'Already have an account?' : 'New to Creator Ai?', style: const TextStyle(color: AppColors.muted)),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                      _signUp = !_signUp;
                                      _error = null;
                                    }),
                            child: Text(
                              _signUp ? 'Sign in' : 'Create account',
                              style: const TextStyle(color: AppColors.amberLight, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboard,
    this.obscure = false,
    this.suffix,
    this.validator,
    this.onSubmit,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmit;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: c),
        );
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: obscure,
      validator: validator,
      onFieldSubmitted: onSubmit,
      autocorrect: false,
      style: const TextStyle(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.muted),
        prefixIcon: Icon(icon, color: AppColors.amberLight),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0x0FFFFFFF),
        enabledBorder: border(AppColors.stroke),
        focusedBorder: border(AppColors.amber),
        errorBorder: border(const Color(0xFFE0482E)),
        focusedErrorBorder: border(const Color(0xFFE0482E)),
      ),
    );
  }
}
