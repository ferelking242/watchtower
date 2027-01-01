import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:watchtower/utils/log/logger.dart';

import 'auth_callback_handler.dart';
import 'auth_error_mapper.dart';
import 'auth_repository.dart';
import 'loopback_auth_server_stub.dart'
    if (dart.library.io) 'loopback_auth_server.dart';
import 'profile_repository.dart';
import 'secure_session_storage.dart';
import 'supabase_config.dart';
import 'user_profile.dart';

enum AuthProviderId { google, discord, github, apple, microsoft, facebook }

extension AuthProviderIdX on AuthProviderId {
  String get slug => switch (this) {
    AuthProviderId.google => 'google',
    AuthProviderId.discord => 'discord',
    AuthProviderId.github => 'github',
    AuthProviderId.apple => 'apple',
    AuthProviderId.microsoft => 'azure',
    AuthProviderId.facebook => 'facebook',
  };

  String get label => switch (this) {
    AuthProviderId.google => 'Google',
    AuthProviderId.discord => 'Discord',
    AuthProviderId.github => 'GitHub',
    AuthProviderId.apple => 'Apple',
    AuthProviderId.microsoft => 'Microsoft',
    AuthProviderId.facebook => 'Facebook',
  };

  sb.OAuthProvider get provider => switch (this) {
    AuthProviderId.google => sb.OAuthProvider.google,
    AuthProviderId.discord => sb.OAuthProvider.discord,
    AuthProviderId.github => sb.OAuthProvider.github,
    AuthProviderId.apple => sb.OAuthProvider.apple,
    AuthProviderId.microsoft => sb.OAuthProvider.azure,
    AuthProviderId.facebook => sb.OAuthProvider.facebook,
  };
}

class AuthProviderAvailability {
  const AuthProviderAvailability({
    this.oauth = const {},
    this.email = false,
    this.emailConfirmation = true,
  });

  final Set<AuthProviderId> oauth;
  final bool email;
  final bool emailConfirmation;
}

class AuthOutcome {
  const AuthOutcome._({
    required this.success,
    this.user,
    this.message,
    this.diagnostic,
    this.needsEmailConfirmation = false,
  });

  factory AuthOutcome.success({
    sb.User? user,
    String? message,
    bool needsEmailConfirmation = false,
  }) {
    return AuthOutcome._(
      success: true,
      user: user,
      message: message,
      needsEmailConfirmation: needsEmailConfirmation,
    );
  }

  factory AuthOutcome.failure(String message, {String? diagnostic}) =>
      AuthOutcome._(
        success: false,
        message: message,
        diagnostic: diagnostic,
      );

  final bool success;
  final sb.User? user;
  final String? message;
  final String? diagnostic;
  final bool needsEmailConfirmation;
}

/// Central auth entry point used by both the legacy profile UI and Riverpod.
class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  AuthRepository? _repository;
  ProfileRepository? _profiles;
  AuthProviderAvailability? _availability;
  SecureSessionStorage? _storage;
  String? _pendingCodeVerifier;
  bool _initialized = false;
  bool _available = false;
  int _oauthAttempt = 0;
  Completer<void>? _oauthCancel;

  bool get isAvailable => _available;
  bool get isInitialized => _initialized;
  sb.Session? get currentSession => _repository?.currentSession;
  sb.User? get currentUser => currentSession?.user;
  ProfileRepository? get profiles => _profiles;

  Stream<sb.AuthState> get authStateChanges =>
      _repository?.authEvents ?? const Stream<sb.AuthState>.empty();

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    if (!SupabaseConfig.isConfigured) return;

    try {
      final storage = SecureSessionStorage();
      _storage = storage;
      await sb.Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
        authOptions: sb.FlutterAuthClientOptions(
          authFlowType: sb.AuthFlowType.pkce,
          localStorage: storage,
          pkceAsyncStorage: SecureGotrueAsyncStorage(storage),
          detectSessionInUriPredicate: AuthCallbackHandler.isAuthCallback,
        ),
        debug: false,
      );
      _repository = AuthRepository(sb.Supabase.instance.client);
      _profiles = ProfileRepository(sb.Supabase.instance.client);
      _available = true;
    } catch (error) {
      debugPrint('[auth] Supabase initialization failed: $error');
      _available = false;
    }
  }

  String get redirectUrl {
    if (kIsWeb) {
      if (SupabaseConfig.webRedirectUrl.isNotEmpty) {
        return SupabaseConfig.webRedirectUrl;
      }
      return '${Uri.base.origin}/auth/callback';
    }
    return SupabaseConfig.mobileRedirectUrl;
  }

  Future<AuthProviderAvailability> availability() async {
    final cached = _availability;
    if (cached != null) return cached;

    var result = const AuthProviderAvailability(
      oauth: {AuthProviderId.google, AuthProviderId.discord},
      email: true,
    );
    try {
      final response = await http
          .get(
            Uri.parse('${SupabaseConfig.url}/auth/v1/settings'),
            headers: {'apikey': SupabaseConfig.anonKey},
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final external =
            (body['external'] as Map?)?.cast<String, dynamic>() ?? const {};
        final enabled = <AuthProviderId>{
          for (final provider in AuthProviderId.values)
            if (external[provider.slug] == true) provider,
        };
        result = AuthProviderAvailability(
          oauth: enabled,
          email: external['email'] == true,
          emailConfirmation: body['mailer_autoconfirm'] != true,
        );
      }
    } catch (_) {
      // The conservative fallback keeps the two providers already verified.
    }
    _availability = result;
    return result;
  }

  Future<AuthOutcome> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }
    try {
      final response = await _repository!
          .signInWithPassword(
            email: email.trim(),
            password: password,
          )
          .timeout(const Duration(seconds: 25));
      return AuthOutcome.success(user: response.user);
    } catch (error) {
      return AuthOutcome.failure(authErrorMessage(error));
    }
  }

  Future<AuthOutcome> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }
    try {
      final response = await _repository!
          .signUp(
            email: email.trim(),
            password: password,
            redirectTo: redirectUrl,
            displayName: displayName,
          )
          .timeout(const Duration(seconds: 25));
      if (response.session == null) {
        return AuthOutcome.success(
          needsEmailConfirmation: true,
          message:
              'Compte créé. Vérifie ta boîte mail pour confirmer ton adresse.',
        );
      }
      return AuthOutcome.success(user: response.user);
    } catch (error) {
      return AuthOutcome.failure(authErrorMessage(error));
    }
  }

  Future<AuthOutcome> signInWithOAuth(AuthProviderId provider) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }

    _pendingCodeVerifier = null;
    final attempt = ++_oauthAttempt;
    final cancel = Completer<void>();
    _oauthCancel = cancel;
    final signedIn = Completer<sb.Session?>();
    final callbackOutcome = Completer<AuthOutcome>();
    final subscription = _repository!.authEvents.listen((state) {
      if (state.event == sb.AuthChangeEvent.signedIn &&
          state.session != null &&
          !signedIn.isCompleted) {
        signedIn.complete(state.session);
      }
    });

    LoopbackAuthServer? loopback;
    if (!kIsWeb) {
      try {
        loopback = await LoopbackAuthServer.start(
          port: SupabaseConfig.loopbackPort,
          onCallback: (uri) async {
            _logAuth('OAuth callback received');
            final outcome = await _completeCallback(uri);
            if (!callbackOutcome.isCompleted) callbackOutcome.complete(outcome);
            return outcome.success
                ? const LoopbackAuthResult.success()
                : LoopbackAuthResult.failure(
                    outcome.message ?? 'La session n’a pas pu être validée.',
                  );
          },
        );
        _logAuth(
          loopback == null
              ? 'OAuth loopback unavailable; using deep link'
              : 'OAuth loopback listening on ${loopback.redirectUrl}',
        );
      } catch (error, stack) {
        _logAuth(
          'OAuth loopback server failed',
          level: LogLevel.warning,
          error: error,
          stackTrace: stack,
        );
      }
    }

    try {
      final launched = await _repository!.signInWithOAuth(
        provider.provider,
        redirectTo: loopback?.redirectUrl ?? redirectUrl,
        launchMode: kIsWeb
            ? sb.LaunchMode.platformDefault
            : sb.LaunchMode.externalApplication,
      );
      if (!launched) {
        _logAuth('OAuth browser did not launch', level: LogLevel.warning);
        return AuthOutcome.failure('Impossible d’ouvrir la page de connexion.');
      }

      _pendingCodeVerifier = await _readCodeVerifier();
      _logAuth(
        'OAuth launched with ${provider.label}; '
        'verifier=${_pendingCodeVerifier == null ? 'missing' : 'captured'}',
      );

      final Object? result = await Future.any<Object?>([
        if (loopback != null) callbackOutcome.future else signedIn.future,
        cancel.future.then((_) => null),
      ]).timeout(const Duration(minutes: 2));

      if (attempt != _oauthAttempt) {
        return AuthOutcome.failure('Connexion annulée.');
      }
      if (result == null) {
        return AuthOutcome.failure('Connexion annulée.');
      }
      if (result is sb.Session) {
        _logAuth('OAuth session restored');
        return AuthOutcome.success(user: result.user);
      }
      if (result is AuthOutcome) {
        return result;
      }
      return AuthOutcome.failure('Connexion impossible. Réessaie.');
    } on TimeoutException {
      _logAuth('OAuth timed out', level: LogLevel.warning);
      return AuthOutcome.failure(
        'Délai dépassé. Colle le lien de retour ou réessaie la connexion.',
      );
    } catch (error, stack) {
      return _oauthFailure(error, stack);
    } finally {
      if (identical(_oauthCancel, cancel)) _oauthCancel = null;
      await subscription.cancel();
      await loopback?.close();
    }
  }

  Future<String?> _readCodeVerifier() async {
    try {
      final raw = await _storage?.readCodeVerifier();
      final verifier = raw?.split('/').first;
      return verifier == null || verifier.isEmpty ? null : verifier;
    } catch (error, stack) {
      _logAuth(
        'Could not read the PKCE verifier',
        level: LogLevel.warning,
        error: error,
        stackTrace: stack,
      );
      return null;
    }
  }

  void _logAuth(
    String message, {
    LogLevel level = LogLevel.info,
    Object? error,
    StackTrace? stackTrace,
  }) {
    AppLogger.log(
      message,
      logLevel: level,
      tag: LogTag.auth,
      error: error,
      stackTrace: stackTrace,
    );
  }

  String _diagnostic(Object error) {
    final raw = error is sb.AuthException
        ? 'AuthException code=${error.code ?? '-'} '
            'status=${error.statusCode ?? '-'} '
            'message=${error.message}'
        : '${error.runtimeType}: $error';
    return raw.length <= 600 ? raw : '${raw.substring(0, 600)}…';
  }

  AuthOutcome _oauthFailure(Object error, [StackTrace? stackTrace]) {
    _logAuth(
      'OAuth failed',
      level: LogLevel.error,
      error: error,
      stackTrace: stackTrace,
    );
    return AuthOutcome.failure(
      authErrorMessage(error),
      diagnostic: _diagnostic(error),
    );
  }

  /// Cancels the waiting OAuth flow without touching a session that has
  /// already been created by the provider.
  void cancelPendingOAuth() {
    _oauthAttempt++;
    final cancel = _oauthCancel;
    _oauthCancel = null;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  /// Exchanges a pasted return URL or bare `code` from the browser.
  Future<AuthOutcome> completeOAuthCode(String raw) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }
    final payload = AuthCallbackHandler.parse(raw);
    if (payload.hasError) return AuthOutcome.failure(payload.message);
    if (!payload.hasCode) {
      return AuthOutcome.failure(
        'Lien invalide. Copie l’adresse complète ou le code après « code= ».',
      );
    }
    _pendingCodeVerifier ??= await _readCodeVerifier();
    return _completeCallback(Uri.parse(raw));
  }

  Future<AuthOutcome> _completeCallback(Uri uri) async {
    final payload = AuthCallbackHandler.parse(uri.toString());
    if (payload.hasError) {
      _logAuth(
        'OAuth callback returned an error',
        level: LogLevel.warning,
        error: payload.message,
      );
      return AuthOutcome.failure(payload.message);
    }
    if (!payload.hasCode) {
      _logAuth('OAuth callback had no code', level: LogLevel.warning);
      return AuthOutcome.failure('La connexion a été interrompue.');
    }

    final code = payload.code!;
    final verifier = _pendingCodeVerifier ?? await _readCodeVerifier();
    _logAuth(
      'Exchanging PKCE code (${code.length} chars); '
      'verifier=${verifier == null ? 'missing' : '${verifier.length} chars'}',
    );

    try {
      final response = await _repository!
          .exchangeCodeForSession(code)
          .timeout(const Duration(seconds: 20));
      _logAuth('PKCE exchange succeeded');
      await _storage?.removeCodeVerifier();
      return AuthOutcome.success(user: response.session.user);
    } catch (error, stack) {
      _logAuth(
        'GoTrue PKCE exchange failed; trying the captured verifier',
        level: LogLevel.warning,
        error: error,
        stackTrace: stack,
      );
      if (verifier == null) {
        return _oauthFailure(error, stack);
      }

      try {
        final response = await _repository!.exchangeCodeWithVerifier(
          code: code,
          verifier: verifier,
        );
        _logAuth('PKCE fallback exchange succeeded');
        await _storage?.removeCodeVerifier();
        return AuthOutcome.success(user: response.session?.user);
      } catch (fallbackError, fallbackStack) {
        _logAuth(
          'PKCE fallback exchange failed',
          level: LogLevel.error,
          error: fallbackError,
          stackTrace: fallbackStack,
        );
        final detail = '${_diagnostic(error)} | fallback: '
            '${_diagnostic(fallbackError)}';
        return AuthOutcome.failure(
          authErrorMessage(fallbackError),
          diagnostic: detail.length <= 900
              ? detail
              : '${detail.substring(0, 900)}…',
        );
      }
    }
  }

  Future<AuthOutcome> sendMagicLink(String email) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }
    try {
      await _repository!
          .sendMagicLink(
            email: email.trim(),
            redirectTo: redirectUrl,
          )
          .timeout(const Duration(seconds: 25));
      return AuthOutcome.success(
        message: 'Lien envoyé. Ouvre ta boîte mail pour te connecter.',
      );
    } catch (error) {
      return AuthOutcome.failure(authErrorMessage(error));
    }
  }

  Future<AuthOutcome> resetPassword(String email) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }
    try {
      await _repository!
          .resetPassword(
            email: email.trim(),
            redirectTo: redirectUrl,
          )
          .timeout(const Duration(seconds: 25));
      return AuthOutcome.success(
        message: 'Email envoyé. Suis le lien pour choisir un nouveau mot de passe.',
      );
    } catch (error) {
      return AuthOutcome.failure(authErrorMessage(error));
    }
  }

  Future<AuthOutcome> updatePassword(String password) async {
    if (!_available || _repository == null) {
      return AuthOutcome.failure('L’authentification n’est pas configurée.');
    }
    try {
      await _repository!
          .updatePassword(password)
          .timeout(const Duration(seconds: 25));
      return AuthOutcome.success(message: 'Mot de passe mis à jour.');
    } catch (error) {
      return AuthOutcome.failure(authErrorMessage(error));
    }
  }

  Future<void> signOut() async {
    try {
      await _repository?.signOut();
    } catch (error) {
      debugPrint('[auth] signOut failed: $error');
    }
  }

  Future<UserProfile?> fetchProfile() async {
    final user = currentUser;
    if (user == null || _profiles == null) return null;
    return _profiles!.fetchOrCreate(user);
  }

  Future<void> logActivity(
    String eventType, {
    Map<String, dynamic> metadata = const {},
  }) async {
    final user = currentUser;
    if (user == null || _profiles == null) return;
    await _profiles!.logActivity(user.id, eventType, metadata: metadata);
  }
}
