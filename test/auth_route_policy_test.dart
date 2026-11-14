import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/app/router/auth_route_policy.dart';

void main() {
  group('auth router does not redirect until session is resolved', () {
    test('boot remains stable while session is loading', () {
      expect(
        authRouteRedirect(
          '/boot',
          const AuthRouteState(AuthRoutePhase.resolvingSession),
        ),
        isNull,
      );
      expect(
        authRouteRedirect(
          '/login',
          const AuthRouteState(AuthRoutePhase.resolvingSession),
        ),
        '/boot',
      );
    });

    test(
      'signed out users can open login and protected routes go to login',
      () {
        const state = AuthRouteState(AuthRoutePhase.signedOut);
        expect(authRouteRedirect('/login', state), isNull);
        expect(authRouteRedirect('/register', state), isNull);
        expect(authRouteRedirect('/forgot-password', state), isNull);
        expect(authRouteRedirect('/verify-email', state), isNull);
        expect(authRouteRedirect('/home', state), '/login');
        expect(authRouteRedirect('/boot', state), '/login');
      },
    );
  });

  group('account role redirects are stable and role-specific', () {
    test('Organizer is sent to home and cannot enter Manager routes', () {
      const state = AuthRouteState(AuthRoutePhase.organizer);
      expect(authRouteRedirect('/login', state), '/home');
      expect(authRouteRedirect('/tournaments/new', state), isNull);
      expect(authRouteRedirect('/teams/abc/players', state), '/home');
      expect(authRouteRedirect('/home', state), isNull);
    });

    test('Manager is sent to home and cannot enter Organizer routes', () {
      const state = AuthRouteState(AuthRoutePhase.teamManager);
      expect(authRouteRedirect('/login', state), '/home');
      expect(authRouteRedirect('/teams/abc/players', state), isNull);
      expect(authRouteRedirect('/teams/abc/formations', state), isNull);
      expect(authRouteRedirect('/tournaments/new', state), '/home');
      expect(authRouteRedirect('/home', state), isNull);
    });

    test('missing account type stays on setup until the role is saved', () {
      const missing = AuthRouteState(AuthRoutePhase.accountTypeRequired);
      expect(authRouteRedirect('/home', missing), '/account-type-required');
      expect(authRouteRedirect('/account-type-required', missing), isNull);
      expect(
        authRouteRedirect(
          '/account-type-required',
          const AuthRouteState(AuthRoutePhase.accountTypeError),
        ),
        isNull,
      );
      expect(
        authRouteRedirect(
          '/account-type-required',
          const AuthRouteState(AuthRoutePhase.organizer),
        ),
        '/home',
      );
    });

    test('account load waits on one stable loading route', () {
      const state = AuthRouteState(AuthRoutePhase.resolvingAccountType);
      expect(authRouteRedirect('/home', state), '/account-loading');
      expect(authRouteRedirect('/account-loading', state), isNull);
      expect(authRouteRedirect('/account-loading', state), isNull);
    });
  });

  test('password recovery is preserved until the reset page is open', () {
    const state = AuthRouteState(AuthRoutePhase.passwordRecovery);
    expect(authRouteRedirect('/home', state), '/reset-password');
    expect(authRouteRedirect('/login', state), '/reset-password');
    expect(authRouteRedirect('/reset-password', state), isNull);
  });

  test('logout refresh settles once on login without a redirect loop', () {
    const signedOut = AuthRouteState(AuthRoutePhase.signedOut);
    final firstTarget = authRouteRedirect('/home', signedOut);
    expect(firstTarget, '/login');
    expect(authRouteRedirect(firstTarget!, signedOut), isNull);
  });

  test(
    'role save and router refresh settle once on the matching dashboard',
    () {
      const unresolved = AuthRouteState(AuthRoutePhase.accountTypeRequired);
      final setupRoute = authRouteRedirect('/home', unresolved);
      expect(setupRoute, '/account-type-required');
      expect(authRouteRedirect(setupRoute!, unresolved), isNull);

      const assigned = AuthRouteState(AuthRoutePhase.teamManager);
      final homeRoute = authRouteRedirect(setupRoute, assigned);
      expect(homeRoute, '/home');
      expect(authRouteRedirect(homeRoute!, assigned), isNull);
    },
  );
}
