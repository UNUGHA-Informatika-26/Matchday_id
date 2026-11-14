import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matchday_id/core/config/supabase_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('Supabase request URLs', () {
    test('normalizes project REST URL to the project origin', () {
      final projectUri = SupabaseConfig.parseProjectUri(
        'https://mwcixekckhshxmgudedp.supabase.co/rest/v1/',
      );

      expect(
        projectUri?.toString(),
        'https://mwcixekckhshxmgudedp.supabase.co',
      );
    });

    test(
      'SDK sends signup to auth endpoint and callback stays in redirect_to',
      () async {
        Uri? sentUri;
        final callback = Uri.https(
          'matchday.example',
          'auth-callback',
        ).toString();
        final projectUri = SupabaseConfig.parseProjectUri(
          'https://mwcixekckhshxmgudedp.supabase.co/rest/v1/',
        )!;
        final httpClient = MockClient((request) async {
          sentUri = request.url;
          return http.Response(jsonEncode({}), 200);
        });
        final client = SupabaseClient(
          projectUri.toString(),
          'test-publishable-key',
          authOptions: const AuthClientOptions(
            authFlowType: AuthFlowType.implicit,
          ),
          httpClient: httpClient,
        );

        try {
          await client.auth.signUp(
            email: 'test@example.invalid',
            password: 'test-password-only',
            emailRedirectTo: callback,
          );
        } finally {
          await client.dispose();
        }

        expect(sentUri?.origin, 'https://mwcixekckhshxmgudedp.supabase.co');
        expect(sentUri?.path, '/auth/v1/signup');
        expect(sentUri?.queryParameters['redirect_to'], callback);
        expect(
          sentUri?.queryParameters['redirect_to'],
          isNot(contains('/auth/v1/signup')),
        );
      },
    );

    test(
      'rejects project URLs with endpoint fragments or query parameters',
      () {
        expect(
          SupabaseConfig.parseProjectUri(
            'https://example.supabase.co?redirect_to=io.app%23/auth/v1/signup',
          ),
          isNull,
        );
      },
    );
  });
}
