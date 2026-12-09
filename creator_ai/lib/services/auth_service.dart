import 'package:firebase_auth/firebase_auth.dart';

/// Thin wrapper around Firebase Auth with friendly error messages.
class AuthService {
  static FirebaseAuth get _auth => FirebaseAuth.instance;

  static Stream<User?> changes() => _auth.userChanges();
  static User? get user => _auth.currentUser;

  static Future<void> signIn(String email, String password) async {
    await _guard(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));
  }

  static Future<void> signUp(String name, String email, String password) async {
    await _guard(() async {
      final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      await cred.user?.updateDisplayName(name.trim());
      await cred.user?.reload();
    });
  }

  /// One-tap Google sign-in through Firebase (needs Google enabled in the Firebase console).
  static Future<void> signInWithGoogle() async {
    await _guard(() async {
      final provider = GoogleAuthProvider()
        ..addScope('email')
        ..setCustomParameters({'prompt': 'select_account'});
      await _auth.signInWithProvider(provider);
    });
  }

  /// True when the account signs in with Google (it has no password).
  static bool get usesGoogle =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'google.com') == true &&
      _auth.currentUser?.providerData.every((p) => p.providerId != 'password') == true;

  static Future<void> resetPassword(String email) async {
    await _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));
  }

  static Future<void> updateName(String name) async {
    await _guard(() async => _auth.currentUser?.updateDisplayName(name.trim()));
  }

  static Future<void> changePassword(String current, String next) async {
    await _guard(() async {
      final u = _auth.currentUser;
      if (u == null || u.email == null) return;
      await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: current));
      await u.updatePassword(next);
    });
  }

  /// Deletes the account. Email users confirm with their password; Google users with Google.
  static Future<void> deleteAccount(String? password) async {
    await _guard(() async {
      final u = _auth.currentUser;
      if (u == null) return;
      if (password == null) {
        await u.reauthenticateWithProvider(GoogleAuthProvider());
      } else {
        if (u.email == null) return;
        await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: password));
      }
      await u.delete();
    });
  }

  static Future<void> signOut() => _auth.signOut();

  static Future<void> _guard(Future<void> Function() run) async {
    try {
      await run();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e.code));
    } catch (_) {
      throw const AuthFailure('Something went wrong. Check your connection and try again.');
    }
  }

  static String _message(String code) {
    switch (code) {
      case 'invalid-email':
        return 'That email address looks wrong.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is incorrect.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'Choose a stronger password (at least 6 characters).';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection.';
      case 'requires-recent-login':
        return 'Please sign in again to continue.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled for this app yet.';
      case 'web-context-canceled':
      case 'canceled':
        return 'Sign-in was canceled.';
      case 'account-exists-with-different-credential':
        return 'This email already has an account. Sign in with your email and password.';
      default:
        return 'Something went wrong ($code).';
    }
  }
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
