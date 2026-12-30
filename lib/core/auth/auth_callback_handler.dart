/// Recognises only the Watchtower auth deep link.
///
/// `supabase_flutter` owns the actual code exchange; this predicate keeps the
/// observer from treating unrelated `watchtower://` links (add-repo,
/// add-button, tracker callbacks) as auth callbacks.
class AuthCallbackHandler {
  const AuthCallbackHandler._();

  static const String scheme = 'watchtower';
  static const String host = 'login-callback';

  static bool isAuthCallback(Uri uri) {
    final isMobileCallback = uri.scheme == scheme && uri.host == host;
    final isWebCallback =
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.path == '/auth/callback';
    if (!isMobileCallback && !isWebCallback) return false;

    final params = <String, String>{
      ...uri.queryParameters,
      ..._fragmentParameters(uri),
    };
    return params.containsKey('code') ||
        params.containsKey('access_token') ||
        params.containsKey('error') ||
        params.containsKey('error_code') ||
        params.containsKey('error_description');
  }

  static Map<String, String> _fragmentParameters(Uri uri) {
    final fragment = uri.fragment;
    if (fragment.isEmpty) return const {};
    try {
      return Uri.splitQueryString(fragment);
    } on FormatException {
      return const {};
    }
  }
}
