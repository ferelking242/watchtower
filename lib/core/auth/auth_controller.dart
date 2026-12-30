import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'auth_service.dart';
import 'user_profile.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService.instance);

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.profile,
    this.isLoading = false,
    this.error,
  });

  final AuthStatus status;
  final sb.User? user;
  final UserProfile? profile;
  final bool isLoading;
  final String? error;

  bool get isSignedIn => status == AuthStatus.authenticated;

  AuthState copyWith({
    AuthStatus? status,
    sb.User? user,
    UserProfile? profile,
    bool? isLoading,
    String? error,
    bool clearError = false,
    bool clearProfile = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      profile: clearProfile ? null : (profile ?? this.profile),
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  late final AuthService _service;
  StreamSubscription<sb.AuthState>? _subscription;

  @override
  AuthState build() {
    _service = ref.watch(authServiceProvider);
    _subscription = _service.authStateChanges.listen(_onAuthEvent);
    ref.onDispose(() => _subscription?.cancel());

    final session = _service.currentSession;
    if (session == null) {
      return const AuthState(status: AuthStatus.unauthenticated);
    }
    unawaited(_refreshProfile());
    return AuthState(
      status: AuthStatus.authenticated,
      user: session.user,
      isLoading: true,
    );
  }

  void _onAuthEvent(sb.AuthState event) {
    if (event.event == sb.AuthChangeEvent.signedOut) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    final session = event.session;
    if (session == null) return;
    state = state.copyWith(
      status: AuthStatus.authenticated,
      user: session.user,
      isLoading: true,
      clearError: true,
    );
    unawaited(_refreshProfile());
  }

  Future<void> _refreshProfile() async {
    final profile = await _service.fetchProfile();
    if (profile == null) {
      state = state.copyWith(isLoading: false);
      return;
    }
    state = state.copyWith(profile: profile, isLoading: false);
  }

  Future<void> refreshProfile() => _refreshProfile();

  Future<AuthOutcome> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final result = await _service.signInWithEmail(
      email: email,
      password: password,
    );
    if (!result.success) {
      state = state.copyWith(isLoading: false, error: result.message);
      return result;
    }
    if (result.user != null) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: result.user,
        isLoading: false,
        clearError: true,
      );
      await _refreshProfile();
    } else {
      state = state.copyWith(isLoading: false);
    }
    return result;
  }

  Future<AuthOutcome> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final result = await _service.signUpWithEmail(
      email: email,
      password: password,
      displayName: displayName,
    );
    if (!result.success) {
      state = state.copyWith(isLoading: false, error: result.message);
      return result;
    }
    if (result.user != null) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: result.user,
        isLoading: false,
        clearError: true,
      );
      await _refreshProfile();
    } else {
      state = state.copyWith(isLoading: false);
    }
    return result;
  }

  Future<AuthOutcome> signInWithOAuth(AuthProviderId provider) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final result = await _service.signInWithOAuth(provider);
    if (!result.success) {
      state = state.copyWith(isLoading: false, error: result.message);
      return result;
    }
    state = state.copyWith(
      status: AuthStatus.authenticated,
      user: result.user,
      isLoading: false,
      clearError: true,
    );
    await _refreshProfile();
    return result;
  }

  Future<AuthOutcome> sendMagicLink(String email) =>
      _service.sendMagicLink(email);

  Future<AuthOutcome> resetPassword(String email) =>
      _service.resetPassword(email);

  Future<void> signOut() async {
    await _service.signOut();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}
