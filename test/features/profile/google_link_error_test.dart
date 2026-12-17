import 'package:bounce_ball/core/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('recognizes identity_already_exists from the OAuth callback', () {
    final error = AuthException(
      'Identity is already linked to another user',
      statusCode: 'identity_already_exists',
    );
    expect(AuthService.isIdentityAlreadyExists(error), isTrue);
  });

  test('ignores other auth errors and plain exceptions', () {
    expect(
      AuthService.isIdentityAlreadyExists(
        AuthException('Something else', statusCode: 'over_request_rate_limit'),
      ),
      isFalse,
    );
    expect(AuthService.isIdentityAlreadyExists(Exception('network')), isFalse);
  });
}
