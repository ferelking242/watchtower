import 'package:supabase_flutter/supabase_flutter.dart' as sb;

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

  Future<void> signOut() => auth.signOut();
}
