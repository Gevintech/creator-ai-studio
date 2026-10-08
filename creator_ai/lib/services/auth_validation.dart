/// Shared sign-up validation, independent of Firebase and widgets.
class AuthValidation {
  static String? confirmPassword(String? confirmation, String password) {
    if (confirmation == null || confirmation.isEmpty) {
      return 'Confirm your password';
    }
    if (confirmation != password) return 'Passwords do not match';
    return null;
  }
}