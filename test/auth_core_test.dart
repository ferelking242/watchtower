import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watchtower/core/auth/auth_callback_handler.dart';
import 'package:watchtower/core/auth/auth_error_mapper.dart';

void main() {
  group('AuthCallbackHandler', () {
    test('accepts the mobile login callback with a code', () {
      expect(
        AuthCallbackHandler.isAuthCallback(
          Uri.parse('watchtower://login-callback?code=abc123'),
        ),
        isTrue,
      );
    });

    test('accepts the web callback path', () {
      expect(
        AuthCallbackHandler.isAuthCallback(
          Uri.parse('https://watchtower.app/auth/callback?code=abc123'),
        ),
        isTrue,
      );
    });

    test('rejects other watchtower deep links', () {
      expect(
        AuthCallbackHandler.isAuthCallback(
          Uri.parse('watchtower://add-repo?url=https://example.com'),
        ),
        isFalse,
      );
    });

    test('rejects a callback without auth parameters', () {
      expect(
        AuthCallbackHandler.isAuthCallback(
          Uri.parse('watchtower://login-callback'),
        ),
        isFalse,
      );
    });
  });

  group('authErrorMessage', () {
    test('maps invalid credentials without leaking server details', () {
      expect(
        authErrorMessage(
          const AuthException('Invalid login credentials', code: 'invalid_credentials'),
        ),
        'Email ou mot de passe incorrect.',
      );
    });

    test('maps a disabled provider', () {
      expect(
        authErrorMessage(
          const AuthException('Provider is not enabled', code: 'provider_disabled'),
        ),
        'Ce fournisseur n’est pas encore activé sur Watchtower.',
      );
    });

    test('falls back for unknown errors', () {
      expect(
        authErrorMessage(StateError('boom')),
        'Une erreur est survenue. Réessaie dans un instant.',
      );
    });
  });
}
