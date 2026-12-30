import 'package:supabase_flutter/supabase_flutter.dart';

import 'user_profile.dart';

/// Reads and writes the signed-in user's own rows.
///
/// Every query is scoped by `id`/`user_id`; RLS repeats that check server-side
/// so a modified client still cannot reach another account.
class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  Future<UserProfile> fetchOrCreate(User user) async {
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (row != null) return UserProfile.fromMap(row);
    } catch (_) {
      // The migration may not be applied yet; the auth session is still valid.
      return UserProfile.fromUser(user);
    }

    final fallback = UserProfile.fromUser(user);
    try {
      final row = await _client
          .from('profiles')
          .upsert({'id': user.id, ...fallback.toUpdateMap()})
          .select()
          .maybeSingle();
      if (row != null) return UserProfile.fromMap(row);
    } catch (_) {
      // Keep the local fallback so login is not blocked by a missing table.
    }
    return fallback;
  }

  Future<UserProfile> updateProfile(UserProfile profile) async {
    try {
      final row = await _client
          .from('profiles')
          .upsert({'id': profile.id, ...profile.toUpdateMap()})
          .select()
          .maybeSingle();
      if (row != null) return UserProfile.fromMap(row);
    } catch (_) {
      // Offline or migration missing: mirror the profile in auth metadata.
    }
    try {
      await _client.auth.updateUser(
        UserAttributes(data: profile.toUpdateMap()),
      );
    } catch (_) {
      // The caller keeps its local copy when even metadata cannot be written.
    }
    return profile;
  }

  Future<UserSettings> fetchSettings(String userId) async {
    try {
      final row = await _client
          .from('user_settings')
          .select()
          .eq('user_id', userId)
          .maybeSingle();
      if (row != null) return UserSettings.fromMap(row);
    } catch (_) {
      // Fall through to defaults.
    }
    return UserSettings(userId: userId);
  }

  Future<void> updateSettings({
    required String userId,
    String? language,
    String? theme,
    Map<String, dynamic>? notificationPreferences,
    Map<String, dynamic>? privacyPreferences,
  }) async {
    try {
      await _client.from('user_settings').upsert({
        'user_id': userId,
        if (language != null) 'language': language,
        if (theme != null) 'theme': theme,
        if (notificationPreferences != null)
          'notification_preferences': notificationPreferences,
        if (privacyPreferences != null)
          'privacy_preferences': privacyPreferences,
      });
    } catch (_) {
      // Settings stay local when the row cannot be written.
    }
  }

  Future<void> logActivity(
    String userId,
    String eventType, {
    Map<String, dynamic> metadata = const {},
  }) async {
    try {
      await _client.from('account_activity').insert({
        'user_id': userId,
        'event_type': eventType,
        'metadata': metadata,
      });
    } catch (_) {
      // Activity logging must never block the user action.
    }
  }
}
