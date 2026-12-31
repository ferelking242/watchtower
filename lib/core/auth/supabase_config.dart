/// Public Supabase project configuration.
///
/// The anon/publishable key is safe to ship in a client app: RLS is what
/// protects the data. Override both values with `--dart-define` when building
/// another environment.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ggrfaufusmryedokgssu.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImdncmZhdWZ1c21yeWVkb2tnc3N1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY1ODAyNjAsImV4cCI6MjExMjE1NjI2MH0.mGM7dNu_1UErtn-L71_x9zZRC2rCCPLdmBROe6fadtU',
  );

  /// Mobile/desktop deep link. It is already registered by Android and iOS.
  static const String mobileRedirectUrl = String.fromEnvironment(
    'SUPABASE_AUTH_REDIRECT_URL',
    defaultValue: 'watchtower://login-callback',
  );

  /// Optional production web callback. When empty, the current web origin is
  /// used (`<origin>/auth/callback`).
  static const String webRedirectUrl = String.fromEnvironment(
    'SUPABASE_WEB_REDIRECT_URL',
  );

  /// Supabase's default Site URL. Native builds start a short-lived server on
  /// this loopback port so an OAuth redirect to the Site URL still returns to
  /// the app when the deep link is not allow-listed yet.
  static const int loopbackPort = int.fromEnvironment(
    'SUPABASE_LOOPBACK_PORT',
    defaultValue: 3000,
  );

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
