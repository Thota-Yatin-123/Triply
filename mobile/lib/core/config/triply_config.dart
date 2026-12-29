/// Build-time configuration for Triply.
///
/// Values come from `--dart-define` so nothing environment-specific is
/// hard-coded in screens, and nothing secret ever lives here (the Supabase
/// service-role key must never be shipped in the app).
///
/// Example:
///   flutter run \
///     --dart-define=TRIPLY_API_BASE_URL=https://api.example.com \
///     --dart-define=TRIPLY_PRIVACY_URL=https://example.com/privacy
///
/// Any link left empty is shown in the app as "Not configured yet".
abstract final class TriplyConfig {
  static const String appName = 'Triply';

  /// Public Supabase client configuration supplied at build time.
  /// These values are not secrets; never place a service-role key in the app.
  static const String supabaseUrl = String.fromEnvironment(
    'TRIPLY_SUPABASE_URL',
  );
  static const String supabasePublishableKey = String.fromEnvironment(
    'TRIPLY_SUPABASE_PUBLISHABLE_KEY',
  );

  /// Mirrors `version:` in pubspec.yaml (`1.0.0+1`). Keep in sync when the
  /// pubspec version changes, or override at build time.
  static const String appVersion = String.fromEnvironment(
    'TRIPLY_APP_VERSION',
    defaultValue: '1.0.0',
  );
  static const String buildNumber = String.fromEnvironment(
    'TRIPLY_BUILD_NUMBER',
    defaultValue: '1',
  );

  /// Backend that serves `DELETE /account/me`. The default is the address the
  /// app used before this was configurable.
  static const String apiBaseUrl = String.fromEnvironment(
    'TRIPLY_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8001',
  );

  // Not provided yet -> intentionally empty.
  static const String privacyPolicyUrl = String.fromEnvironment(
    'TRIPLY_PRIVACY_URL',
  );
  static const String termsOfServiceUrl = String.fromEnvironment(
    'TRIPLY_TERMS_URL',
  );
  static const String supportUrl = String.fromEnvironment('TRIPLY_SUPPORT_URL');
  static const String supportEmail = String.fromEnvironment(
    'TRIPLY_SUPPORT_EMAIL',
  );

  static String get versionLabel => 'Version $appVersion ($buildNumber)';

  /// A usable http(s) link, or null when [raw] is empty or malformed.
  static Uri? webLink(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    return uri;
  }

  static Uri? get privacyPolicyUri => webLink(privacyPolicyUrl);
  static Uri? get termsOfServiceUri => webLink(termsOfServiceUrl);

  /// Support page if configured, otherwise a mailto: link, otherwise null.
  static Uri? get supportUri {
    final page = webLink(supportUrl);
    if (page != null) return page;
    final email = supportEmail.trim();
    if (email.contains('@') && !email.contains(' ')) {
      return Uri(scheme: 'mailto', path: email);
    }
    return null;
  }
}
