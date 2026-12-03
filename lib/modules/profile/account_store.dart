import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local account and progression state for the re:otaku-style profile flow.
///
/// The app has no account backend, so this store keeps the signed-in profile
/// and its XP on the device. Passwords are only kept as a salted SHA-256 hash;
/// the OAuth buttons create a local placeholder profile that the onboarding
/// screen lets the user rename.
class AccountProfile {
  const AccountProfile({
    required this.name,
    required this.handle,
    this.email = '',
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
    this.passwordHash = '',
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
      passwordHash: json['passwordHash'] as String? ?? '',
      lastVisit: json['lastVisit'] as String? ?? '',
    );
  }

  final String name;
  final String handle;
  final String email;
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
  final String passwordHash;
  final String lastVisit;

  String get displayHandle => handle.isEmpty ? '' : '@$handle';

  AccountProfile copyWith({
    String? name,
    String? handle,
    String? email,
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
    String? passwordHash,
    String? lastVisit,
    bool clearAvatarBase64 = false,
  }) {
    return AccountProfile(
      name: name ?? this.name,
      handle: handle ?? this.handle,
      email: email ?? this.email,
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
      passwordHash: passwordHash ?? this.passwordHash,
      lastVisit: lastVisit ?? this.lastVisit,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'handle': handle,
    'email': email,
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
    'passwordHash': passwordHash,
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

  AccountProfile get profile => _profile;
  bool get loaded => _loaded;
  int? get lastLevelUp => _lastLevelUp;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        _profile = AccountProfile.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (error) {
      debugPrint('AccountStore.load failed: $error');
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_profile.toJson()));
    } catch (error) {
      debugPrint('AccountStore.persist failed: $error');
    }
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

  static String _hashPassword(String email, String password) {
    return sha256.convert(utf8.encode('$email::$password')).toString();
  }

  Future<bool> signInLocal({
    required String email,
    required String password,
    String? name,
    bool create = false,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.length < 6) return false;
    final hash = _hashPassword(normalizedEmail, password);

    if (!create) {
      if (_profile.email.toLowerCase() != normalizedEmail) return false;
      if (_profile.passwordHash != hash) return false;
      _profile = _profile.copyWith(signedIn: true);
      _lastLevelUp = null;
      notifyListeners();
      await _persist();
      return true;
    }

    final displayName = (name ?? normalizedEmail.split('@').first).trim();
    final safeName = displayName.isEmpty ? 'Membre' : displayName;
    _profile = AccountProfile(
      name: safeName,
      handle: _handleFromName(safeName),
      email: normalizedEmail,
      avatarEmoji: '🐰',
      signedIn: true,
      passwordHash: hash,
      lastVisit: _today(),
    );
    _lastLevelUp = null;
    notifyListeners();
    await _persist();
    return true;
  }

  Future<void> signInProvider(String provider) async {
    final label = provider.trim().isEmpty ? 'Membre' : 'Membre $provider';
    _profile = AccountProfile(
      name: label,
      handle: _handleFromName(label),
      avatarEmoji: provider == 'Discord' ? '🎮' : '🐰',
      signedIn: true,
      lastVisit: _today(),
    );
    _lastLevelUp = null;
    notifyListeners();
    await _persist();
  }

  Future<void> signOut() async {
    _profile = _profile.copyWith(signedIn: false);
    _lastLevelUp = null;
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
  }

  Future<void> skipOnboarding() async {
    _profile = _profile.copyWith(onboardingDone: true);
    notifyListeners();
    await _persist();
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
