import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_screens.dart';
import '../../features/auth/presentation/profile_screens.dart';
import '../../features/workspace/presentation/workspace_screen.dart';
import '../../features/competition/presentation/competition_screens.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/competition/presentation/formation_and_bracket_screens.dart';
import '../../features/competition/presentation/tournament_form_screen.dart';
import '../../core/config/supabase_config.dart';
import '../../features/auth/domain/account_type.dart';
import 'auth_route_policy.dart';
import '../../features/identity/presentation/identity_documents_screen.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

final _authRefresh = _AuthRefreshNotifier();
final appRouter = GoRouter(
  initialLocation: '/boot',
  refreshListenable: _authRefresh,
  redirect: (_, state) =>
      authRouteRedirect(state.matchedLocation, _authRefresh.state),
  routes: [
    GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
    GoRoute(
      path: '/boot',
      builder: (_, __) => const SplashScreen(loading: true),
    ),
    GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
    GoRoute(
      path: '/verify-email',
      builder: (_, __) => const EmailVerificationScreen(),
    ),
    GoRoute(
      path: '/forgot-password',
      builder: (_, __) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (_, __) => const UpdatePasswordScreen(),
    ),
    GoRoute(path: '/profile-setup', builder: (_, __) => const ProfileScreen()),
    GoRoute(
      path: '/account-settings',
      builder: (_, __) => const AccountSettingsScreen(),
    ),
    GoRoute(
      path: '/home',
      builder: (_, __) => WorkspaceScreen(
        accountType: _authRefresh.state.phase == AuthRoutePhase.organizer
            ? AccountType.organizer
            : AccountType.teamManager,
      ),
    ),
    GoRoute(
      path: '/registrations/:id/documents',
      builder: (_, state) => IdentityDocumentsScreen(
        registrationId: state.pathParameters['id']!,
        organizer: _authRefresh.state.phase == AuthRoutePhase.organizer,
      ),
    ),
    GoRoute(
      path: '/account-loading',
      builder: (_, __) => const AccountRoleStatusScreen(loading: true),
    ),
    GoRoute(
      path: '/account-type-required',
      builder: (_, __) => AccountRoleStatusScreen(
        accountTypeError:
            _authRefresh.state.phase == AuthRoutePhase.accountTypeError,
        onRetry: _authRefresh.retry,
        onRoleSaved: _authRefresh.refreshRole,
      ),
    ),
    GoRoute(
      path: '/tournaments/new',
      builder: (_, __) => const TournamentFormScreen(),
    ),
    GoRoute(
      path: '/tournaments/:id/edit',
      builder: (_, state) {
        final extra = state.extra;
        return TournamentFormScreen(
          initial: extra is Map ? Map<String, dynamic>.from(extra) : null,
        );
      },
    ),
    GoRoute(
      path: '/notifications',
      builder: (_, __) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/tournaments/:id',
      builder: (_, state) {
        final extra = state.extra;
        final details = extra is Map ? extra['tournament'] : null;
        final teams = extra is Map ? extra['teams'] : null;
        return TournamentOperationsScreen(
          tournamentId: state.pathParameters['id']!,
          organizer: _authRefresh.state.phase == AuthRoutePhase.organizer,
          currentUserId: SupabaseConfig.isConfigured
              ? Supabase.instance.client.auth.currentUser?.id
              : null,
          tournament: details is Map
              ? Map<String, dynamic>.from(details)
              : null,
          managerTeams: teams is List
              ? teams
                    .whereType<Map>()
                    .map((team) => Map<String, dynamic>.from(team))
                    .toList()
              : null,
          allowRegistration:
              _authRefresh.state.phase == AuthRoutePhase.teamManager &&
              extra is Map &&
              extra['allowRegistration'] == true,
        );
      },
    ),
    GoRoute(
      path: '/teams/:id/players',
      builder: (_, state) => PlayerRosterScreen(
        teamId: state.pathParameters['id']!,
        teamName: state.extra as String? ?? 'Roster tim',
      ),
    ),
    GoRoute(
      path: '/teams/:id/formations',
      builder: (_, state) => TeamFormationScreen(
        teamId: state.pathParameters['id']!,
        teamName: state.extra as String? ?? 'Tim',
      ),
    ),
    GoRoute(
      path: '/tournaments/:id/bracket',
      builder: (_, state) => TournamentBracketScreen(
        tournamentId: state.pathParameters['id']!,
        tournamentName: state.extra as String? ?? 'Turnamen',
      ),
    ),
    GoRoute(
      path: '/teams/:id/members',
      builder: (_, state) => TeamMembersScreen(
        teamId: state.pathParameters['id']!,
        teamName: state.extra as String? ?? 'Akses tim',
      ),
    ),
  ],
);

class _AuthRefreshNotifier extends ChangeNotifier {
  AuthRouteState state = const AuthRouteState(AuthRoutePhase.resolvingSession);
  bool _recoveringPassword = false;
  int _generation = 0;
  String? _loadingUserId;
  String? _loadedUserId;
  _AuthRefreshNotifier() {
    if (!SupabaseConfig.isConfigured) {
      state = const AuthRouteState(AuthRoutePhase.signedOut);
      return;
    }
    final client = Supabase.instance.client;
    _subscription = client.auth.onAuthStateChange.listen(_handleAuthChange);
    final session = client.auth.currentSession;
    if (session != null) _loadAccountType(session.user.id);
  }

  StreamSubscription<AuthState>? _subscription;

  void _handleAuthChange(AuthState authState) {
    final event = authState.event;
    final session = authState.session;
    if (event == AuthChangeEvent.passwordRecovery) {
      _recoveringPassword = true;
      state = const AuthRouteState(AuthRoutePhase.passwordRecovery);
      notifyListeners();
      return;
    }
    if (event == AuthChangeEvent.signedOut) {
      _generation++;
      _recoveringPassword = false;
      _loadingUserId = null;
      _loadedUserId = null;
      state = const AuthRouteState(AuthRoutePhase.signedOut);
      notifyListeners();
      return;
    }
    if (event == AuthChangeEvent.initialSession ||
        event == AuthChangeEvent.signedIn ||
        (event == AuthChangeEvent.userUpdated && _recoveringPassword)) {
      if (event == AuthChangeEvent.userUpdated) _recoveringPassword = false;
      if (session == null) {
        state = const AuthRouteState(AuthRoutePhase.signedOut);
        notifyListeners();
      } else {
        _loadAccountType(session.user.id);
      }
    }
  }

  Future<void> retry() async {
    final user = SupabaseConfig.isConfigured
        ? Supabase.instance.client.auth.currentUser
        : null;
    if (user == null) {
      state = const AuthRouteState(AuthRoutePhase.signedOut);
      notifyListeners();
      return;
    }
    await _loadAccountType(user.id, force: true);
  }

  Future<void> refreshRole() async {
    final user = SupabaseConfig.isConfigured
        ? Supabase.instance.client.auth.currentUser
        : null;
    if (user == null) return;
    await _loadAccountType(user.id, force: true);
  }

  Future<void> _loadAccountType(String userId, {bool force = false}) async {
    if (!force && _loadingUserId == userId) return;
    if (!force && _loadedUserId == userId) return;
    final generation = ++_generation;
    _loadingUserId = userId;
    state = const AuthRouteState(AuthRoutePhase.resolvingAccountType);
    notifyListeners();
    try {
      final client = Supabase.instance.client;
      final row = await client
          .from('profiles')
          .select('account_type')
          .eq('id', userId)
          .maybeSingle();
      if (generation != _generation || client.auth.currentUser?.id != userId) {
        return;
      }
      final profileValue = row?['account_type'];
      var type = AccountType.resolve(
        profileValue: profileValue,
        // Signup metadata is client supplied. Accept it only for the sole
        // public account type; organizer access must already exist in the
        // trusted profiles row provisioned for the designated organizer.
        signupMetadataValue:
            client.auth.currentUser?.userMetadata?['account_type'] ==
                AccountType.teamManager.databaseValue
            ? AccountType.teamManager.databaseValue
            : null,
      );
      // Signup already captured the account type in Auth metadata. Older
      // profile triggers may have run before the account_type column existed,
      // so repair only a NULL profile value from that saved signup choice.
      // A non-null database value remains the source of truth.
      if (type != null && profileValue == null) {
        await client.rpc(
          'set_my_account_type',
          params: {'p_account_type': type.databaseValue},
        );
      }
      if (generation != _generation || client.auth.currentUser?.id != userId) {
        return;
      }
      state = AuthRouteState(switch (type) {
        AccountType.organizer => AuthRoutePhase.organizer,
        AccountType.teamManager => AuthRoutePhase.teamManager,
        null => AuthRoutePhase.accountTypeRequired,
      });
      _loadedUserId = userId;
    } catch (_) {
      if (generation == _generation) {
        state = const AuthRouteState(AuthRoutePhase.accountTypeError);
      }
    } finally {
      if (generation == _generation) {
        _loadingUserId = null;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
