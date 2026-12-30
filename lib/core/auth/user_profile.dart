import 'package:supabase_flutter/supabase_flutter.dart';

/// Row shape of `public.profiles`.
class UserProfile {
  const UserProfile({
    required this.id,
    this.username,
    this.displayName,
    this.avatarUrl,
    this.bio,
    this.avatarEmoji = '🐰',
    this.avatarFrame = 'none',
    this.profileColor,
    this.totalXp = 0,
    this.genres = const [],
    this.rhythm = '',
    this.chaptersRead = 0,
    this.onboardingDone = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String? username;
  final String? displayName;
  final String? avatarUrl;
  final String? bio;
  final String avatarEmoji;
  final String avatarFrame;
  final int? profileColor;
  final int totalXp;
  final List<String> genres;
  final String rhythm;
  final int chaptersRead;
  final bool onboardingDone;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'] as String,
      username: map['username'] as String?,
      displayName: map['display_name'] as String?,
      avatarUrl: map['avatar_url'] as String?,
      bio: map['bio'] as String?,
      avatarEmoji: (map['avatar_emoji'] as String?) ?? '🐰',
      avatarFrame: (map['avatar_frame'] as String?) ?? 'none',
      profileColor: (map['profile_color'] as num?)?.toInt(),
      totalXp: (map['total_xp'] as num?)?.toInt() ?? 0,
      genres:
          (map['genres'] as List?)?.whereType<String>().toList() ?? const [],
      rhythm: (map['rhythm'] as String?) ?? '',
      chaptersRead: (map['chapters_read'] as num?)?.toInt() ?? 0,
      onboardingDone: (map['onboarding_done'] as bool?) ?? false,
      createdAt: _date(map['created_at']),
      updatedAt: _date(map['updated_at']),
    );
  }

  factory UserProfile.fromUser(User user) {
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final email = user.email ?? '';
    final rawName =
        _string(metadata['full_name']) ??
        _string(metadata['name']) ??
        _string(metadata['display_name']) ??
        email.split('@').first;
    return UserProfile(
      id: user.id,
      username: _username(
        _string(metadata['username']) ??
            _string(metadata['user_name']) ??
            _string(metadata['preferred_username']) ??
            rawName,
      ),
      displayName: rawName.isEmpty ? null : rawName,
      avatarUrl:
          _string(metadata['avatar_url']) ?? _string(metadata['picture']),
      bio: _string(metadata['bio']),
      avatarEmoji: _string(metadata['avatar_emoji']) ?? '🐰',
      avatarFrame: _string(metadata['avatar_frame']) ?? 'none',
      profileColor: _int(metadata['profile_color']),
      totalXp: _int(metadata['total_xp']) ?? 0,
      genres: _strings(metadata['genres']),
      rhythm: _string(metadata['rhythm']) ?? '',
      chaptersRead: _int(metadata['chapters_read']) ?? 0,
      onboardingDone: metadata['onboarding_done'] == true,
      createdAt: DateTime.tryParse(user.createdAt),
    );
  }

  Map<String, dynamic> toUpdateMap() => {
    'username': username,
    'display_name': displayName,
    'avatar_url': avatarUrl,
    'bio': bio,
    'avatar_emoji': avatarEmoji,
    'avatar_frame': avatarFrame,
    'profile_color': profileColor,
    'total_xp': totalXp,
    'genres': genres,
    'rhythm': rhythm,
    'chapters_read': chaptersRead,
    'onboarding_done': onboardingDone,
  };

  UserProfile copyWith({
    String? username,
    String? displayName,
    String? avatarUrl,
    String? bio,
    String? avatarEmoji,
    String? avatarFrame,
    int? profileColor,
    int? totalXp,
    List<String>? genres,
    String? rhythm,
    int? chaptersRead,
    bool? onboardingDone,
  }) {
    return UserProfile(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      avatarEmoji: avatarEmoji ?? this.avatarEmoji,
      avatarFrame: avatarFrame ?? this.avatarFrame,
      profileColor: profileColor ?? this.profileColor,
      totalXp: totalXp ?? this.totalXp,
      genres: genres ?? this.genres,
      rhythm: rhythm ?? this.rhythm,
      chaptersRead: chaptersRead ?? this.chaptersRead,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _username(String? value) {
    if (value == null) return null;
    final cleaned = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._]'), '')
        .replaceAll(RegExp(r'^[._]+'), '');
    return cleaned.isEmpty ? null : cleaned;
  }

  static DateTime? _date(Object? value) {
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  static int? _int(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static List<String> _strings(Object? value) {
    if (value is List) return value.whereType<String>().toList();
    return const [];
  }
}

/// Row shape of `public.user_settings`.
class UserSettings {
  const UserSettings({
    required this.userId,
    this.language = 'fr',
    this.theme = 'system',
    this.notificationPreferences = const {},
    this.privacyPreferences = const {},
  });

  final String userId;
  final String language;
  final String theme;
  final Map<String, dynamic> notificationPreferences;
  final Map<String, dynamic> privacyPreferences;

  factory UserSettings.fromMap(Map<String, dynamic> map) {
    return UserSettings(
      userId: map['user_id'] as String,
      language: (map['language'] as String?) ?? 'fr',
      theme: (map['theme'] as String?) ?? 'system',
      notificationPreferences:
          (map['notification_preferences'] as Map?)?.cast<String, dynamic>() ??
          const {},
      privacyPreferences:
          (map['privacy_preferences'] as Map?)?.cast<String, dynamic>() ??
          const {},
    );
  }
}
