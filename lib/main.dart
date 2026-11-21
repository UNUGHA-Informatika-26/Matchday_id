import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/supabase_config.dart';
import 'core/offline/local_database.dart';
import 'core/utils/app_localization.dart';
import 'features/auth/cubit/auth_cubit.dart';
import 'features/auth/cubit/account_type_cubit.dart';
import 'features/auth/cubit/profile_cubit.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/workspace/data/workspace_repository.dart';
import 'features/workspace/cubit/workspace_cubit.dart';
import 'features/competition/data/competition_repository.dart';
import 'features/competition/cubit/competition_cubits.dart';
import 'features/identity/data/identity_document_repository.dart';
import 'features/identity/cubit/identity_document_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeAppLocalization();

  LocalDatabase? localDatabase;
  if (!kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform)) {
    try {
      localDatabase = await LocalDatabase.open();
    } catch (error) {
      debugPrint('MATCHDAY_ID local SQLite unavailable: $error');
    }
  }

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.projectUri!.toString(),
      publishableKey: SupabaseConfig.publishableKey.trim(),
    );
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId != null) await localDatabase?.refreshStatus(userId);
  }

  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>(
          create: (_) => AuthRepository(
            SupabaseConfig.isConfigured ? Supabase.instance.client : null,
          ),
        ),
        RepositoryProvider<WorkspaceRepository>(
          create: (_) => WorkspaceRepository(
            SupabaseConfig.isConfigured ? Supabase.instance.client : null,
            localDatabase: localDatabase,
          ),
        ),
        RepositoryProvider<CompetitionRepository>(
          create: (_) => CompetitionRepository(
            SupabaseConfig.isConfigured ? Supabase.instance.client : null,
            localDatabase: localDatabase,
          ),
        ),
        RepositoryProvider<IdentityDocumentRepository>(
          create: (_) => IdentityDocumentRepository(
            SupabaseConfig.isConfigured ? Supabase.instance.client : null,
          ),
        ),
      ],
      child: Builder(
        builder: (context) {
          final authRepository = context.read<AuthRepository>();
          final workspaceRepository = context.read<WorkspaceRepository>();
          final competitionRepository = context.read<CompetitionRepository>();
          final identityDocumentRepository = context
              .read<IdentityDocumentRepository>();
          return MultiBlocProvider(
            providers: [
              BlocProvider<AuthCubit>(create: (_) => AuthCubit(authRepository)),
              BlocProvider<AccountTypeCubit>(
                create: (_) => AccountTypeCubit(authRepository),
              ),
              BlocProvider<ProfileCubit>(
                create: (_) => ProfileCubit(authRepository),
              ),
              BlocProvider<WorkspaceCubit>(
                create: (_) => WorkspaceCubit(workspaceRepository),
              ),
              BlocProvider<TournamentCubit>(
                create: (_) => TournamentCubit(competitionRepository),
              ),
              BlocProvider<TeamCubit>(
                create: (_) => TeamCubit(competitionRepository),
              ),
              BlocProvider<PlayerCubit>(
                create: (_) => PlayerCubit(competitionRepository),
              ),
              BlocProvider<TeamMemberCubit>(
                create: (_) => TeamMemberCubit(competitionRepository),
              ),
              BlocProvider<RegistrationCubit>(
                create: (_) => RegistrationCubit(competitionRepository),
              ),
              BlocProvider<RegistrationRosterCubit>(
                create: (_) => RegistrationRosterCubit(competitionRepository),
              ),
              BlocProvider<GroupCubit>(
                create: (_) => GroupCubit(competitionRepository),
              ),
              BlocProvider<MatchCubit>(
                create: (_) => MatchCubit(competitionRepository),
              ),
              BlocProvider<StandingsCubit>(
                create: (_) => StandingsCubit(competitionRepository),
              ),
              BlocProvider<FormationCubit>(
                create: (_) => FormationCubit(competitionRepository),
              ),
              BlocProvider<AnnouncementCubit>(
                create: (_) => AnnouncementCubit(competitionRepository),
              ),
              BlocProvider<ResultDisputeCubit>(
                create: (_) => ResultDisputeCubit(competitionRepository),
              ),
              BlocProvider<NotificationCubit>(
                create: (_) => NotificationCubit(competitionRepository),
              ),
              BlocProvider<StorageCubit>(
                create: (_) => StorageCubit(competitionRepository),
              ),
              BlocProvider<IdentityDocumentCubit>(
                create: (_) =>
                    IdentityDocumentCubit(identityDocumentRepository),
              ),
            ],
            child: MatchdayApp(offlineDatabase: localDatabase),
          );
        },
      ),
    ),
  );
}
