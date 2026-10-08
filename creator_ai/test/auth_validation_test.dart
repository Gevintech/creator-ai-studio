import 'package:creator_ai/services/auth_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('confirmation must match the password exactly', () {
    expect(AuthValidation.confirmPassword('Example123', 'Example123'), isNull);
    expect(AuthValidation.confirmPassword('example123', 'Example123'), isNotNull);
    expect(AuthValidation.confirmPassword('Example123 ', 'Example123'), isNotNull);
  });

  test('empty confirmation is rejected', () {
    expect(AuthValidation.confirmPassword('', 'Example123'), isNotNull);
    expect(AuthValidation.confirmPassword(null, 'Example123'), isNotNull);
  });
}