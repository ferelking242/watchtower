import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'supabase_config.dart';

/// Thin wrapper around GoTrue. No UI, no local persistence policy here.
class AuthRepository {
  AuthRepository(this._client);

  final sb.SupabaseClient _client;

  sb.GoTrueClient get auth => _client.auth;

  sb.Session? get currentSession => auth.currentSession;

  Stream<sb.AuthState> get authEvents => auth.onAuthStateChange;

  Future<sb.AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return auth.signInWithPassword(email: email, password: password);
  }

  Future<sb.AuthResponse> signUp({
    required String email,
    required String password,
    required String redirectTo,
    String? displayName,
  }) {
    return auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: redirectTo,
      data: displayName == null ? null : {'full_name': displayName},
    );
  }

  Future<bool> signInWithOAuth(
    sb.OAuthProvider provider, {
    required String redirectTo,
    sb.LaunchMode launchMode = sb.LaunchMode.externalApplication,
  }) {
    return auth.signInWithOAuth(
      provider,
      redirectTo: redirectTo,
      authScreenLaunchMode: launchMode,
    );
  }

  Future<void> sendMagicLink({
    required String email,
    required String redirectTo,
  }) {
    return auth.signInWithOtp(email: email, emailRedirectTo: redirectTo);
  }

  Future<void> resetPassword({
    required String email,
    required String redirectTo,
  }) {
    return auth.resetPasswordForEmail(email, redirectTo: redirectTo);
  }

  Future<void> updatePassword(String password) {
    return auth.updateUser(sb.UserAttributes(password: password));
  }

  Future<sb.AuthSessionUrlResponse> exchangeCodeForSession(String code) {
    return auth.exchangeCodeForSession(code);
  }

  /// Exchanges a PKCE code with a verifier captured by the app.
  ///
  /// This is the fallback for devices where the GoTrue async storage lookup
  /// loses the verifier between the browser launch and the callback.
  Future<sb.AuthResponse> exchangeCodeWithVerifier({
    required String code,
    required String verifier,
  }) async {
    final response = await http
        .post(
          Uri.parse('${SupabaseConfig.url}/auth/v1/token')
              .replace(queryParameters: {'grant_type': 'pkce'}),
          headers: {
            'apikey': SupabaseConfig.anonKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'auth_code': code, 'code_verifier': verifier}),
        )
        .timeout(const Duration(seconds: 25));

    Map<String, dynamic> body;
    try {
      body = (jsonDecode(response.body) as Map).cast<String, dynamic>();
    } on FormatException {
      body = const {};
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = body['msg'] ??
          body['error_description'] ??
          body['error'] ??
          'PKCE exchange failed (${response.statusCode})';
      throw sb.AuthException(
        message.toString(),
        code: body['error_code']?.toString(),
        statusCode: response.statusCode.toString(),
      );
    }

    final accessToken = body['access_token'] as String?;
    final refreshToken = body['refresh_token'] as String?;
    if (accessToken == null || refreshToken == null) {
      throw const sb.AuthException(
        'The PKCE response did not contain a session.',
      );
    }
    return auth.setSession(refreshToken, accessToken: accessToken);
  }

  Future<void> signOut() => auth.signOut();
}
