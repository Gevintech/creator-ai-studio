import 'package:flutter/material.dart';

import '../services/auth_validation.dart';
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
  final _confirmation = TextEditingController();
  late bool _signUp = widget.startWithSignUp;
  bool _busy = false;
  bool _hide = true;
  bool _hideConfirmation = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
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

  Future<void> _google() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.signInWithGoogle();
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
    final error = _error;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(children: [
                        Icon(Icons.auto_awesome_rounded, color: AppColors.amberLight, size: 28),
                        SizedBox(width: 12),
                        Text('Creator Ai', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      ]),
                      const SizedBox(height: 32),
                      Text(
                        _signUp ? 'Create your account' : 'Welcome back',
                        style: const TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _signUp ? 'Your next creation starts here.' : 'Sign in to your creative studio.',
                        style: const TextStyle(color: AppColors.muted, fontSize: 15),
                      ),
                      const SizedBox(height: 28),
                      if (_signUp) ...[
                        _Field(
                          controller: _name,
                          hint: 'Full name',
                          icon: Icons.person_outline_rounded,
                          autofillHints: const [AutofillHints.name],
                          enabled: !_busy,
                          validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name' : null,
                        ),
                        const SizedBox(height: 18),
                      ],
                      _Field(
                        controller: _email,
                        hint: 'Email address',
                        icon: Icons.mail_outline_rounded,
                        keyboard: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        enabled: !_busy,
                        validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
                      ),
                      const SizedBox(height: 18),
                      _Field(
                        controller: _password,
                        hint: 'Password',
                        helper: _signUp ? 'At least 6 characters' : null,
                        icon: Icons.lock_outline_rounded,
                        obscure: _hide,
                        enabled: !_busy,
                        autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                        action: _signUp ? TextInputAction.next : TextInputAction.done,
                        onSubmit: _signUp ? null : (_) => _submit(),
                        suffix: IconButton(
                          tooltip: _hide ? 'Show password' : 'Hide password',
                          icon: Icon(_hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AppColors.muted),
                          onPressed: _busy ? null : () => setState(() => _hide = !_hide),
                        ),
                        validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
                      ),
                      if (_signUp) ...[
                        const SizedBox(height: 18),
                        _Field(
                          controller: _confirmation,
                          hint: 'Confirm password',
                          icon: Icons.lock_outline_rounded,
                          obscure: _hideConfirmation,
                          enabled: !_busy,
                          action: TextInputAction.done,
                          onSubmit: (_) => _submit(),
                          validator: (v) => AuthValidation.confirmPassword(v, _password.text),
                          suffix: IconButton(
                            tooltip: _hideConfirmation ? 'Show confirmation' : 'Hide confirmation',
                            icon: Icon(_hideConfirmation ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AppColors.muted),
                            onPressed: _busy ? null : () => setState(() => _hideConfirmation = !_hideConfirmation),
                          ),
                        ),
                      ] else
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _busy ? null : _forgot,
                            child: const Text('Forgot password?', style: TextStyle(color: AppColors.amberLight)),
                          ),
                        ),
                      const SizedBox(height: 24),
                      if (error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: AppColors.errorSurface, borderRadius: BorderRadius.circular(8)),
                          child: Row(children: [
                            const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 20),
                            const SizedBox(width: 8),
                            Expanded(child: Text(error, style: const TextStyle(color: AppColors.error))),
                          ]),
                        ),
                        const SizedBox(height: 16),
                      ],
                      _busy
                          ? const SizedBox(height: 56, child: Center(child: CircularProgressIndicator(color: AppColors.amber)))
                          : AmberButton(label: _signUp ? 'Create account' : 'Sign in', onTap: _submit),
                      const SizedBox(height: 14),
                      const Row(children: [
                        Expanded(child: Divider(color: AppColors.stroke)),
                        Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: TextStyle(color: AppColors.muted))),
                        Expanded(child: Divider(color: AppColors.stroke)),
                      ]),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 54,
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _google,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.text,
                            side: const BorderSide(color: AppColors.stroke),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                          ),
                          icon: const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.amberLight)),
                          label: const Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(_signUp ? 'Already have an account?' : 'New to Creator Ai?', style: const TextStyle(color: AppColors.muted)),
                          TextButton(
                            onPressed: _busy ? null : () {
                              _form.currentState?.reset();
                              _password.clear();
                              _confirmation.clear();
                              setState(() {
                                _signUp = !_signUp;
                                _error = null;
                                _hide = true;
                                _hideConfirmation = true;
                              });
                            },
                            child: Text(_signUp ? 'Sign in' : 'Create account', style: const TextStyle(color: AppColors.amberLight, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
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
    this.helper,
    this.autofillHints,
    this.enabled = true,
    this.action = TextInputAction.next,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmit;
  final String? helper;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final TextInputAction action;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: c),
        );
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      enabled: enabled,
      autofillHints: autofillHints,
      textInputAction: action,
      enableSuggestions: !obscure,
      obscureText: obscure,
      validator: validator,
      onFieldSubmitted: onSubmit,
      autocorrect: false,
      style: const TextStyle(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: hint,
        helperText: helper,
        helperStyle: const TextStyle(color: AppColors.muted),
        labelStyle: const TextStyle(color: AppColors.muted),
        hintStyle: const TextStyle(color: AppColors.muted),
        prefixIcon: Icon(icon, color: AppColors.amberLight),
        suffixIcon: suffix,
        filled: true,
        fillColor: AppColors.surface,
        enabledBorder: border(AppColors.stroke),
        focusedBorder: border(AppColors.amber),
        errorBorder: border(AppColors.error),
        focusedErrorBorder: border(AppColors.error),
      ),
    );
  }
}
