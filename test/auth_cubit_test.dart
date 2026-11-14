import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/auth/cubit/auth_cubit.dart';
import 'package:matchday_id/features/auth/data/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AuthCubit registration', () {
    test(
      'reports email verification when signup has no session/user',
      () async {
        final cubit = AuthCubit(_FakeAuthRepository(needsVerification: true));

        await cubit.signUp(
          'Test User',
          'test@example.invalid',
          'password123',
          null,
          'team_manager',
        );

        expect(cubit.state.status, AuthStatus.needsEmailVerification);
        expect(cubit.state.message, contains('Periksa email'));
        await cubit.close();
      },
    );

    test(
      'signup sends the selected account type to the auth repository',
      () async {
        final repository = _FakeAuthRepository(needsVerification: true);
        final cubit = AuthCubit(repository);
        await cubit.signUp(
          'Manager Tim',
          'manager@example.invalid',
          'password123',
          null,
          'team_manager',
        );
        expect(repository.accountType, 'team_manager');
        await cubit.close();
      },
    );

    test('shows HTTP status for a Supabase Auth API error', () async {
      final cubit = AuthCubit(
        _FakeAuthRepository(
          error: const AuthApiException('Invalid API key', statusCode: '401'),
        ),
      );

      await cubit.signUp(
        'Test User',
        'test@example.invalid',
        'password123',
        null,
        'organizer',
      );

      expect(cubit.state.status, AuthStatus.error);
      expect(cubit.state.message, contains('HTTP 401'));
      await cubit.close();
    });
  });
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({this.needsVerification = false, this.error})
    : super(null);

  final bool needsVerification;
  final Object? error;
  String? accountType;

  @override
  User? get currentUser => null;

  @override
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
    required String accountType,
    String? phone,
  }) async {
    this.accountType = accountType;
    if (error != null) throw error!;
    return needsVerification;
  }
}
