import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../backend.dart';
import '../theme.dart';
import 'home.dart';

/// Sign-in, then an admin check, then the panel.
class Gate extends StatefulWidget {
  const Gate({super.key, required this.backend});
  final AdminBackend backend;
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  Future<bool>? _admin;
  String? _uid;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: widget.backend.userChanges,
      initialData: widget.backend.uid,
      builder: (context, snap) {
        final uid = snap.data;
        if (uid == null) {
          _admin = null;
          _uid = null;
          return SignInScreen(backend: widget.backend);
        }
        if (_uid != uid || _admin == null) {
          _uid = uid;
          _admin = widget.backend.isAdmin();
        }
        return FutureBuilder<bool>(
          future: _admin,
          builder: (context, a) {
            if (a.connectionState != ConnectionState.done) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (a.hasError) {
              return _NotAdmin(
                backend: widget.backend,
                message: '${a.error}',
                onRetry: () => setState(() => _admin = widget.backend.isAdmin()),
              );
            }
            if (a.data != true) {
              return _NotAdmin(backend: widget.backend, onRetry: () => setState(() => _admin = widget.backend.isAdmin()));
            }
            return HomeScreen(backend: widget.backend);
          },
        );
      },
    );
  }
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.backend});
  final AdminBackend backend;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  Future<void> _go() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.backend.signIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _reset() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Type your email first, then tap Forgot password.');
      return;
    }
    try {
      await widget.backend.sendPasswordReset(_email.text);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password reset email sent.')));
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not send the reset email.');
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label, IconData icon, {Widget? suffix}) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: C.muted),
          suffixIcon: suffix,
          filled: true,
          fillColor: C.card,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Icon(Icons.admin_panel_settings_rounded, size: 56, color: C.lime),
              const SizedBox(height: 12),
              const Text('ScoreMate Admin', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Sign in with your Firebase admin account', textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
              const SizedBox(height: 28),
              TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: deco('Email', Icons.mail_rounded)),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: _hide,
                onSubmitted: (_) => _go(),
                decoration: deco('Password', Icons.lock_rounded,
                    suffix: IconButton(
                      onPressed: () => setState(() => _hide = !_hide),
                      icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: C.muted),
                    )),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: C.live)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _go,
                style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.bg, padding: const EdgeInsets.symmetric(vertical: 16), shape: const StadiumBorder()),
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.bg))
                    : const Text('Sign in', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              TextButton(onPressed: _reset, child: const Text('Forgot password', style: TextStyle(color: C.muted2))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NotAdmin extends StatelessWidget {
  const _NotAdmin({required this.backend, required this.onRetry, this.message});
  final AdminBackend backend;
  final VoidCallback onRetry;
  final String? message;
  @override
  Widget build(BuildContext context) {
    final uid = backend.uid ?? '';
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const Icon(Icons.lock_person_rounded, size: 52, color: C.amber),
          const SizedBox(height: 12),
          const Text('Not an admin yet', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            message ??
                'Signed in as ${backend.email ?? ''}, but this account is not on the admin list. '
                    'For the first admin, open Firebase console > Realtime Database and add:\n\n'
                    'admins / <your user id>  =  true\n\n'
                    'After that, other admins can be added from this app.',
            style: const TextStyle(color: C.muted2, height: 1.5),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(child: SelectableText(uid, style: const TextStyle(fontFamily: 'monospace', fontSize: 13))),
              IconButton(
                tooltip: 'Copy user id',
                icon: const Icon(Icons.copy_rounded, color: C.lime),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: uid));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User id copied')));
                },
              ),
            ]),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onRetry,
            style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.bg, shape: const StadiumBorder()),
            child: const Text('Check again', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(onPressed: backend.signOut, child: const Text('Sign out', style: TextStyle(color: C.muted2))),
        ]),
      ),
    );
  }
}
