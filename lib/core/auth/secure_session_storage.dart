import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persists the Supabase session in the platform keychain/keystore.
///
/// Web has no equivalent secure store, so it falls back to SharedPreferences.
/// The fallback is also used on desktop when libsecret/DPAPI is unavailable,
/// which keeps the app usable instead of losing the session on every launch.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage();

  static const String _sessionKey = 'watchtower.auth.session.v1';

  /// GoTrue's PKCE verifier key for gotrue 2.x. Keep it in sync with
  /// `Constants.defaultStorageKey` in the supabase_flutter package.
  static const String codeVerifierKey = 'supabase.auth.token-code-verifier';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  SharedPreferences? _preferences;

  @override
  Future<void> initialize() async {
    _preferences = await SharedPreferences.getInstance();
  }

  Future<String?> _read(String key) async {
    // The verifier is always mirrored to preferences, which stays readable
    // after the app is paused for the browser round trip on every platform.
    if (key == codeVerifierKey) {
      final mirrored = _preferences?.getString(key);
      if (mirrored != null) return mirrored;
    }
    if (!kIsWeb) {
      try {
        final value = await _secure.read(key: key);
        if (value != null) return value;
      } catch (_) {
        // Fall through to the preferences mirror.
      }
    }
    return _preferences?.getString(key);
  }

  Future<void> _write(String key, String value) async {
    var secureWriteSucceeded = false;
    if (!kIsWeb) {
      try {
        await _secure.write(key: key, value: value);
        secureWriteSucceeded = true;
      } catch (_) {
        // Fall back to preferences below.
      }
    }
    // The PKCE verifier is short-lived and must survive the browser round trip
    // even on devices whose keychain read is unavailable in a later isolate.
    if (key == codeVerifierKey || !secureWriteSucceeded) {
      await _preferences?.setString(key, value);
    }
  }

  Future<void> _delete(String key) async {
    if (!kIsWeb) {
      try {
        await _secure.delete(key: key);
      } catch (_) {
        // Keep going so the preferences mirror is cleared too.
      }
    }
    await _preferences?.remove(key);
  }

  @override
  Future<bool> hasAccessToken() async => (await _read(_sessionKey)) != null;

  @override
  Future<String?> accessToken() => _read(_sessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _write(_sessionKey, persistSessionString);

  @override
  Future<void> removePersistedSession() => _delete(_sessionKey);

  Future<String?> readCodeVerifier() => _read(codeVerifierKey);

  Future<void> removeCodeVerifier() => _delete(codeVerifierKey);
}

/// PKCE verifier storage, kept next to the session so both survive restarts.
class SecureGotrueAsyncStorage extends GotrueAsyncStorage {
  SecureGotrueAsyncStorage(this._storage);

  final SecureSessionStorage _storage;

  @override
  Future<String?> getItem({required String key}) => _storage._read(key);

  @override
  Future<void> setItem({required String key, required String value}) =>
      _storage._write(key, value);

  @override
  Future<void> removeItem({required String key}) => _storage._delete(key);
}
