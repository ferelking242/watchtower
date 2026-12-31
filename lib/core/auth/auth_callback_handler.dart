/// Parsed OAuth return URL or pasted code.
class AuthCallbackPayload {
  const AuthCallbackPayload({this.code, this.error, this.errorDescription});

  final String? code;
  final String? error;
  final String? errorDescription;

  bool get hasCode => code != null && code!.isNotEmpty;
  bool get hasError => error != null || errorDescription != null;

  String get message {
    final description = errorDescription?.trim();
    if (description != null && description.isNotEmpty) return description;
    return switch (error) {
      'access_denied' => 'Connexion annulée.',
      'server_error' => 'Le fournisseur a rencontré une erreur. Réessaie.',
      _ => 'La connexion a échoué. Réessaie.',
    };
  }
}

/// Recognises only the Watchtower auth deep link and the web callback.
///
/// `supabase_flutter` owns the actual code exchange for those links; this
/// predicate keeps the observer from treating unrelated `watchtower://` links
/// (add-repo, add-button, tracker callbacks) as auth callbacks.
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

    final payload = parse(uri.toString());
    return payload.hasCode || payload.hasError;
  }

  /// Accepts a full return URL, a `?code=…` fragment, or the bare UUID that
  /// Supabase puts in the URL. The bare form is what the user can copy from a
  /// dead `localhost:3000` page when the browser cannot hand the link back.
  static AuthCallbackPayload parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const AuthCallbackPayload();

    final uri = Uri.tryParse(text);
    if (uri != null) {
      final params = <String, String>{
        ...uri.queryParameters,
        if (uri.fragment.isNotEmpty) ..._safeQuery(uri.fragment),
      };
      final code = _clean(params['code']);
      final error = _clean(params['error'] ?? params['error_code']);
      final description = _clean(params['error_description']);
      if (code != null || error != null || description != null) {
        return AuthCallbackPayload(
          code: code,
          error: error,
          errorDescription: description,
        );
      }
    }

    final match = RegExp(r'[?&#]code=([^&#\s]+)').firstMatch(text);
    if (match != null) {
      final code = _clean(Uri.decodeComponent(match.group(1)!));
      if (code != null) return AuthCallbackPayload(code: code);
    }

    if (RegExp(r'^[0-9a-fA-F-]{20,}$').hasMatch(text)) {
      return AuthCallbackPayload(code: text);
    }
    return const AuthCallbackPayload();
  }

  static Map<String, String> _safeQuery(String value) {
    try {
      return Uri.splitQueryString(value);
    } on FormatException {
      return const {};
    }
  }

  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}
