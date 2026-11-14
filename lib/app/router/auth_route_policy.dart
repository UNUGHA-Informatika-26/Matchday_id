import '../../features/auth/domain/account_type.dart';

enum AuthRoutePhase {
  resolvingSession,
  signedOut,
  resolvingAccountType,
  accountTypeRequired,
  accountTypeError,
  organizer,
  teamManager,
  passwordRecovery,
}

class AuthRouteState {
  const AuthRouteState(this.phase);
  final AuthRoutePhase phase;
}

String? authRouteRedirect(String location, AuthRouteState state) {
  const publicRoutes = {
    '/login',
    '/register',
    '/forgot-password',
    '/reset-password',
    '/verify-email',
  };
  switch (state.phase) {
    case AuthRoutePhase.resolvingSession:
      return location == '/boot' || location == '/' ? null : '/boot';
    case AuthRoutePhase.signedOut:
      if (location == '/' || location == '/boot') return '/login';
      return publicRoutes.contains(location) ? null : '/login';
    case AuthRoutePhase.resolvingAccountType:
      return location == '/account-loading' ? null : '/account-loading';
    case AuthRoutePhase.accountTypeRequired:
    case AuthRoutePhase.accountTypeError:
      return location == '/account-type-required'
          ? null
          : '/account-type-required';
    case AuthRoutePhase.passwordRecovery:
      return location == '/reset-password' ? null : '/reset-password';
    case AuthRoutePhase.organizer:
    case AuthRoutePhase.teamManager:
      if (location == '/account-type-required' ||
          location == '/account-loading' ||
          location == '/' ||
          location == '/boot' ||
          location == '/login' ||
          location == '/register' ||
          location == '/verify-email') {
        return '/home';
      }
      if (publicRoutes.contains(location)) return null;
      final role = state.phase == AuthRoutePhase.organizer
          ? AccountType.organizer
          : AccountType.teamManager;
      return role.canOpen(location) ? null : '/home';
  }
}

bool isPublicAuthRoute(String location) => const {
  '/login',
  '/register',
  '/forgot-password',
  '/reset-password',
  '/verify-email',
}.contains(location);

bool isPublicSessionRoute(String location) =>
    isPublicAuthRoute(location) || location == '/' || location == '/boot';
