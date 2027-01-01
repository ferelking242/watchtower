import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:watchtower/core/auth/auth_callback_handler.dart';
import 'package:watchtower/core/auth/auth_error_mapper.dart';
import 'package:watchtower/core/auth/loopback_auth_server.dart';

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

    test('reads the code from the localhost fallback URL', () {
      final payload = AuthCallbackHandler.parse(
        'http://localhost:3000/?code=af57e321-6530-437d-90e8-9c5674785276',
      );
      expect(payload.code, 'af57e321-6530-437d-90e8-9c5674785276');
      expect(payload.hasError, isFalse);
    });

    test('accepts the bare code a user can copy', () {
      final payload = AuthCallbackHandler.parse(
        'af57e321-6530-437d-90e8-9c5674785276',
      );
      expect(payload.code, 'af57e321-6530-437d-90e8-9c5674785276');
    });

    test('reads an OAuth error from the callback', () {
      final payload = AuthCallbackHandler.parse(
        'watchtower://login-callback?error=access_denied',
      );
      expect(payload.hasCode, isFalse);
      expect(payload.message, 'Connexion annulée.');
    });

    test('ignores unrelated text', () {
      expect(AuthCallbackHandler.parse('bonjour').code, isNull);
    });
  });

  group('LoopbackAuthServer', () {
    test('captures the code sent to localhost', () async {
      final server = await LoopbackAuthServer.start(port: 0);
      expect(server, isNotNull);
      final loopback = server!;
      addTearDown(loopback.close);

      final request = await HttpClient().getUrl(
        Uri.parse('${loopback.redirectUrl}?code=af57e321-6530-437d-90e8-9c5674785276'),
      );
      final response = await request.close();
      expect(response.statusCode, HttpStatus.ok);

      final callback = await loopback.callback;
      expect(
        callback.queryParameters['code'],
        'af57e321-6530-437d-90e8-9c5674785276',
      );
      final body = await response.transform(utf8.decoder).join();
      expect(body, contains('state-success'));
      expect(body, contains('Chibi Watchtower'));
    });

    test('shows the exchange failure on the browser page', () async {
      final server = await LoopbackAuthServer.start(
        port: 0,
        onCallback: (_) async =>
            const LoopbackAuthResult.failure('Le vérificateur a disparu.'),
      );
      expect(server, isNotNull);
      final loopback = server!;
      addTearDown(loopback.close);

      final request = await HttpClient().getUrl(
        Uri.parse('${loopback.redirectUrl}?code=abc123'),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      expect(body, contains('state-error'));
      expect(body, contains('Le vérificateur a disparu.'));
      expect((await loopback.result).success, isFalse);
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
