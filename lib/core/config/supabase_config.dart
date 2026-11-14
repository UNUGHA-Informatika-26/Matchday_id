import 'package:flutter/foundation.dart';

class SupabaseConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  static const _configuredAuthRedirectUrl = String.fromEnvironment(
    'SUPABASE_AUTH_REDIRECT_URL',
  );

  static Uri? parseProjectUri(String value) {
    final parsed = Uri.tryParse(value.trim());
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      return null;
    }
    // Supabase.initialize needs the project base URL. Accept the REST URL
    // copied from the dashboard, then normalize it before initialization.
    if (parsed.path.isNotEmpty &&
        parsed.path != '/' &&
        parsed.path != '/rest/v1' &&
        parsed.path != '/rest/v1/') {
      return null;
    }
    if (parsed.hasQuery || parsed.hasFragment || parsed.userInfo.isNotEmpty) {
      return null;
    }
    // Do not use Uri.replace(path: '', query: '', fragment: '') here. Dart
    // retains empty query/fragment delimiters (`?#`), and GoTrue appends its
    // Auth path to the resulting string, moving /auth/v1/signup into a fragment.
    return Uri(
      scheme: parsed.scheme,
      host: parsed.host,
      port: parsed.hasPort ? parsed.port : null,
    );
  }

  static Uri? get projectUri => parseProjectUri(url);

  /// On web, Supabase's configured Site URL is used unless an allow-listed
  /// HTTPS callback is explicitly supplied. Native builds use their app link.
  static String? get authRedirectUrl {
    final configured = _configuredAuthRedirectUrl.trim();
    if (configured.isEmpty) {
      return kIsWeb ? null : 'io.supabase.matchdayid://login-callback/';
    }

    final callback = Uri.tryParse(configured);
    if (callback == null ||
        callback.host.isEmpty ||
        callback.toString().toLowerCase().contains('/auth/v1/')) {
      return null;
    }
    if (kIsWeb &&
        (callback.scheme != 'https' || callback.userInfo.isNotEmpty)) {
      return null;
    }
    if (!kIsWeb && callback.scheme.isEmpty) return null;
    return callback.toString();
  }

  static bool get isConfigured =>
      projectUri != null && publishableKey.trim().isNotEmpty;

  static String get configurationError {
    if (projectUri == null) {
      return 'SUPABASE_URL belum valid. Gunakan URL dasar proyek, misalnya https://<project-ref>.supabase.co tanpa /rest/v1/.';
    }
    if (publishableKey.trim().isEmpty) {
      return 'SUPABASE_PUBLISHABLE_KEY belum diatur.';
    }
    return '';
  }
}
