import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:watchtower/core/auth/auth_service.dart';
import 'package:watchtower/core/auth/user_profile.dart';

/// Local cache of the signed-in profile.
///
/// Authentication itself lives in [AuthService]; this class keeps the existing
/// profile UI reactive and caches the non-sensitive profile fields for offline
/// rendering. Tokens are never written here.
class AccountProfile {
  const AccountProfile({
    required this.name,
    required this.handle,
    this.email = '',
    this.avatarUrl,
    this.avatarEmoji = '🐰',
    this.avatarBase64,
    this.avatarFrame = 'none',
    this.profileColor,
    this.totalXp = 0,
    this.signedIn = false,
    this.onboardingDone = false,
    this.genres = const [],
    this.rhythm = '',
    this.chaptersRead = 0,
    this.lastVisit = '',
  });

  factory AccountProfile.guest() => const AccountProfile(
    name: 'Invité',
    handle: '',
    avatarEmoji: '🐰',
  );

  factory AccountProfile.fromJson(Map<String, dynamic> json) {
    return AccountProfile(
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? json['name'] as String
          : 'Invité',
      handle: json['handle'] as String? ?? '',
      email: json['email'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      avatarEmoji: json['avatarEmoji'] as String? ?? '🐰',
      avatarBase64: json['avatarBase64'] as String?,
      avatarFrame: json['avatarFrame'] as String? ?? 'none',
      profileColor: (json['profileColor'] as num?)?.toInt(),
      totalXp: (json['totalXp'] as num?)?.toInt() ?? 0,
      signedIn: json['signedIn'] as bool? ?? false,
      onboardingDone: json['onboardingDone'] as bool? ?? false,
      genres: (json['genres'] as List?)?.whereType<String>().toList() ?? const [],
      rhythm: json['rhythm'] as String? ?? '',
      chaptersRead: (json['chaptersRead'] as num?)?.toInt() ?? 0,
      lastVisit: json['lastVisit'] as String? ?? '',
    );
  }

  final String name;
  final String handle;
  final String email;
  final String? avatarUrl;
  final String avatarEmoji;
  final String? avatarBase64;
  final String avatarFrame;
  final int? profileColor;
  final int totalXp;
  final bool signedIn;
  final bool onboardingDone;
  final List<String> genres;
  final String rhythm;
  final int chaptersRead;
  final String lastVisit;

  String get displayHandle => handle.isEmpty ? '' : '@$handle';

  AccountProfile copyWith({
    String? name,
    String? handle,
    String? email,
    String? avatarUrl,
    String? avatarEmoji,
    String? avatarBase64,
    String? avatarFrame,
    int? profileColor,
    int? totalXp,
    bool? signedIn,
    bool? onboardingDone,
    List<String>? genres,
    String? rhythm,
    int? chaptersRead,
    String? lastVisit,
    bool clearAvatarBase64 = false,
  }) {
    return AccountProfile(
      name: name ?? this.name,
      handle: handle ?? this.handle,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      avatarEmoji: avatarEmoji ?? this.avatarEmoji,
      avatarBase64: clearAvatarBase64
          ? null
          : (avatarBase64 ?? this.avatarBase64),
      avatarFrame: avatarFrame ?? this.avatarFrame,
      profileColor: profileColor ?? this.profileColor,
      totalXp: totalXp ?? this.totalXp,
      signedIn: signedIn ?? this.signedIn,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      genres: genres ?? this.genres,
      rhythm: rhythm ?? this.rhythm,
      chaptersRead: chaptersRead ?? this.chaptersRead,
      lastVisit: lastVisit ?? this.lastVisit,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'handle': handle,
    'email': email,
    'avatarUrl': avatarUrl,
    'avatarEmoji': avatarEmoji,
    'avatarBase64': avatarBase64,
    'avatarFrame': avatarFrame,
    'profileColor': profileColor,
    'totalXp': totalXp,
    'signedIn': signedIn,
    'onboardingDone': onboardingDone,
    'genres': genres,
    'rhythm': rhythm,
    'chaptersRead': chaptersRead,
    'lastVisit': lastVisit,
  };
}

class AccountStore extends ChangeNotifier {
  AccountStore._();

  static final AccountStore instance = AccountStore._();

  static const _storageKey = 'watchtower.account.v1';

  AccountProfile _profile = AccountProfile.guest();
  bool _loaded = false;
  int? _lastLevelUp;
  String? _lastAuthError;
  String? _lastAuthDiagnostic;
  bool _lastAuthNeedsConfirmation = false;
  StreamSubscription<sb.AuthState>? _authSubscription;

  AccountProfile get profile => _profile;
  bool get loaded => _loaded;
  int? get lastLevelUp => _lastLevelUp;
  String? get lastAuthError => _lastAuthError;
  String? get lastAuthDiagnostic => _lastAuthDiagnostic;
  bool get lastAuthNeedsConfirmation => _lastAuthNeedsConfirmation;

  Future<void> load() async {
    try {
      await AuthService.instance.initialize();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        _profile = AccountProfile.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }

      final session = AuthService.instance.currentSession;
      if (session == null) {
        // Never trust a locally "signed in" profile from the old fake flow.
        if (_profile.signedIn) _profile = AccountProfile.guest();
      } else {
        await _loadCloudProfile(session.user);
      }
      _subscribeToAuth();
    } catch (error) {
      debugPrint('AccountStore.load failed: $error');
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  void _subscribeToAuth() {
    _authSubscription ??= AuthService.instance.authStateChanges.listen((
      event,
    ) async {
      if (event.event == sb.AuthChangeEvent.signedOut) {
        _profile = AccountProfile.guest();
        _lastLevelUp = null;
        notifyListeners();
        await _persist();
        return;
      }
      final user = event.session?.user;
      if (user != null) await _loadCloudProfile(user);
    });
  }

  Future<void> _loadCloudProfile(sb.User user) async {
    final cloud =
        await AuthService.instance.fetchProfile() ?? UserProfile.fromUser(user);
    final name =
        (cloud.displayName?.trim().isNotEmpty ?? false)
        ? cloud.displayName!.trim()
        : (user.email?.split('@').first ?? 'Membre');
    _profile = AccountProfile(
      name: name,
      handle: cloud.username ?? _handleFromName(name),
      email: user.email ?? '',
      avatarUrl: cloud.avatarUrl,
      avatarEmoji: cloud.avatarEmoji,
      avatarBase64: _profile.avatarBase64,
      avatarFrame: cloud.avatarFrame,
      profileColor: cloud.profileColor,
      totalXp: cloud.totalXp,
      signedIn: true,
      onboardingDone: cloud.onboardingDone,
      genres: cloud.genres,
      rhythm: cloud.rhythm,
      chaptersRead: cloud.chaptersRead,
      lastVisit: _profile.lastVisit,
    );
    _lastLevelUp = null;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_profile.toJson()));
    } catch (error) {
      debugPrint('AccountStore.persist failed: $error');
    }
  }

  Future<void> _syncCloud() async {
    final user = AuthService.instance.currentUser;
    final profiles = AuthService.instance.profiles;
    if (user == null || profiles == null || !_profile.signedIn) return;
    await profiles.updateProfile(
      UserProfile(
        id: user.id,
        username: _profile.handle.isEmpty ? null : _profile.handle,
        displayName: _profile.name,
        avatarUrl: _profile.avatarUrl,
        avatarEmoji: _profile.avatarEmoji,
        avatarFrame: _profile.avatarFrame,
        profileColor: _profile.profileColor,
        totalXp: _profile.totalXp,
        genres: _profile.genres,
        rhythm: _profile.rhythm,
        chaptersRead: _profile.chaptersRead,
        onboardingDone: _profile.onboardingDone,
      ),
    );
  }

  static String _normalizeHandle(String value) {
    final cleaned = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._]'), '')
        .replaceAll(RegExp(r'^[._]+'), '');
    return cleaned.isEmpty ? 'membre' : cleaned;
  }

  static String _handleFromName(String name) {
    final cleaned = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '')
        .trim();
    return _normalizeHandle(cleaned);
  }

  Future<bool> signInLocal({
    required String email,
    required String password,
    String? name,
    bool create = false,
  }) async {
    _lastAuthError = null;
    _lastAuthDiagnostic = null;
    _lastAuthNeedsConfirmation = false;

    final outcome = create
        ? await AuthService.instance.signUpWithEmail(
            email: email,
            password: password,
            displayName: name,
          )
        : await AuthService.instance.signInWithEmail(
            email: email,
            password: password,
          );

    if (!outcome.success) {
      _lastAuthError = outcome.message;
      return false;
    }
    if (outcome.needsEmailConfirmation) {
      _lastAuthError = outcome.message;
      _lastAuthNeedsConfirmation = true;
      return false;
    }

    final user = outcome.user ?? AuthService.instance.currentUser;
    if (user == null) {
      _lastAuthError = 'Connexion impossible. Réessaie dans un instant.';
      return false;
    }
    await _loadCloudProfile(user);
    return true;
  }

  Future<bool> signInProvider(String provider) async {
    _lastAuthError = null;
    _lastAuthDiagnostic = null;
    _lastAuthNeedsConfirmation = false;
    final id = switch (provider.toLowerCase()) {
      'google' => AuthProviderId.google,
      'discord' => AuthProviderId.discord,
      'github' => AuthProviderId.github,
      'apple' => AuthProviderId.apple,
      'microsoft' || 'azure' => AuthProviderId.microsoft,
      'facebook' => AuthProviderId.facebook,
      _ => null,
    };
    if (id == null) {
      _lastAuthError = 'Fournisseur de connexion inconnu.';
      return false;
    }

    final outcome = await AuthService.instance.signInWithOAuth(id);
    if (!outcome.success) {
      _lastAuthError = outcome.message;
      _lastAuthDiagnostic = outcome.diagnostic;
      return false;
    }
    final user = outcome.user ?? AuthService.instance.currentUser;
    if (user == null) {
      _lastAuthError = 'Connexion impossible. Réessaie dans un instant.';
      return false;
    }
    await _loadCloudProfile(user);
    return true;
  }

  Future<bool> completeOAuthCode(String input) async {
    _lastAuthError = null;
    _lastAuthDiagnostic = null;
    _lastAuthNeedsConfirmation = false;
    final outcome = await AuthService.instance.completeOAuthCode(input);
    if (!outcome.success) {
      _lastAuthError = outcome.message;
      _lastAuthDiagnostic = outcome.diagnostic;
      return false;
    }
    final user = outcome.user ?? AuthService.instance.currentUser;
    if (user == null) {
      _lastAuthError = 'Connexion impossible. Réessaie dans un instant.';
      return false;
    }
    await _loadCloudProfile(user);
    return true;
  }

  Future<void> signOut() async {
    await AuthService.instance.signOut();
    _profile = AccountProfile.guest();
    _lastLevelUp = null;
    _lastAuthError = null;
    notifyListeners();
    await _persist();
  }

  Future<void> updateProfile({
    String? name,
    String? handle,
    String? avatarEmoji,
    String? avatarBase64,
    String? avatarFrame,
    int? profileColor,
    bool clearAvatarBase64 = false,
  }) async {
    final nextName = (name ?? _profile.name).trim();
    final safeName = nextName.isEmpty ? 'Membre' : nextName;
    final nextHandle = (handle ?? _profile.handle).trim();
    _profile = _profile.copyWith(
      name: safeName,
      handle: nextHandle.isEmpty ? _handleFromName(safeName) : _normalizeHandle(nextHandle),
      avatarEmoji: avatarEmoji,
      avatarBase64: avatarBase64,
      avatarFrame: avatarFrame,
      profileColor: profileColor,
      clearAvatarBase64: clearAvatarBase64,
    );
    notifyListeners();
    await _persist();
    await _syncCloud();
  }

  Future<void> completeOnboarding({
    required List<String> genres,
    required String rhythm,
  }) async {
    final before = level;
    _profile = _profile.copyWith(
      onboardingDone: true,
      genres: genres,
      rhythm: rhythm,
      totalXp: _profile.totalXp + 45,
    );
    _lastLevelUp = level > before ? level : null;
    notifyListeners();
    await _persist();
    await _syncCloud();
  }

  Future<void> skipOnboarding() async {
    _profile = _profile.copyWith(onboardingDone: true);
    notifyListeners();
    await _persist();
    await _syncCloud();
  }

  Future<void> recordChapterOpened() async {
    _profile = _profile.copyWith(chaptersRead: _profile.chaptersRead + 1);
    await addXp(1);
  }

  Future<void> registerDailyVisit() async {
    final today = _today();
    if (_profile.lastVisit == today) return;
    _profile = _profile.copyWith(lastVisit: today);
    await addXp(5);
  }

  Future<void> addXp(int amount) async {
    if (amount <= 0) return;
    final before = level;
    _profile = _profile.copyWith(totalXp: _profile.totalXp + amount);
    _lastLevelUp = level > before ? level : null;
    notifyListeners();
    await _persist();
    await _syncCloud();
  }

  void clearLevelUp() {
    _lastLevelUp = null;
  }

  static String _today() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  static int _xpForLevel(int level) => 25 + (level - 1) * 25;

  int get level {
    var current = 1;
    var remaining = _profile.totalXp;
    while (remaining >= _xpForLevel(current)) {
      remaining -= _xpForLevel(current);
      current += 1;
    }
    return current;
  }

  int get xpInLevel {
    var current = 1;
    var remaining = _profile.totalXp;
    while (remaining >= _xpForLevel(current)) {
      remaining -= _xpForLevel(current);
      current += 1;
    }
    return remaining;
  }

  int get xpToNext => _xpForLevel(level);

  double get progress {
    final target = xpToNext;
    return target == 0 ? 0 : (xpInLevel / target).clamp(0, 1).toDouble();
  }

  bool get isSignedIn => _profile.signedIn;

  bool get achievementProfile => _profile.onboardingDone;
  bool get achievementLevel2 => level >= 2;
  bool get achievementReader => _profile.chaptersRead >= 5;
  bool get achievementCollector => _profile.genres.length >= 3;
}
