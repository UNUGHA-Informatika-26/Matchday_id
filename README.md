# MATCHDAY_ID

Flutter client for football tournament organizers and team managers. Both activities can use one Supabase account; ownership and team membership determine access. Client requests use the publishable key and PostgreSQL RLS.

## Supabase configuration

Get the project URL and publishable key from the same Supabase project. Use the base URL (for example `https://<project-ref>.supabase.co`), without `/rest/v1/`. Never use a `service_role` key in this client.

This checkout has a local `supabase.local.json` file for the supplied project. The file is ignored by Git. Run from the repository root:

```powershell
flutter run --dart-define-from-file=supabase.local.json
```

VS Code can use **MATCHDAY_ID (Supabase lokal)** from `.vscode/launch.json`. For another IDE, add the same values as Dart defines or use the terminal command above. Keep `supabase.local.json` local and out of Git. The app normalizes the supplied `/rest/v1/` URL to the project base URL before calling `Supabase.initialize`.

In Supabase **Authentication > URL Configuration**, add `io.supabase.matchdayid://login-callback/` to the Redirect URLs allow list for native builds. Web builds omit the explicit `redirect_to` by default and use the Supabase Auth Site URL. If web must return to a different page, set `SUPABASE_AUTH_REDIRECT_URL` to that HTTPS URL and add it to the Redirect URLs allow list. Never put `/auth/v1/signup` or another API endpoint in a callback URL.

The project's Auth settings endpoint currently reports that new signups are disabled. To allow account registration, enable user signups in the Supabase Dashboard under **Authentication > Sign In / Providers > User Signups**. This is an Auth project setting, not a PostgreSQL migration. Existing accounts can still sign in. Verify email confirmation and rate-limit settings separately before public release.

## Database

The repository includes an initial schema, additive hardening migrations, and ordered SQL Editor scripts in `supabase/`. The workspace cannot inspect the live Supabase project. Review its current catalog first and apply SQL manually only after confirming which objects are already installed. Do not run the initial schema on a populated project. Migration `20261031000300_dispute_authority_guard.sql` is needed on an existing database that lacks the self-resolution guard. No migration is run automatically by the app.

The Flutter workspace currently uses existing policies/tables for organizer-owned tournaments, manager-owned/delegated teams, registration requests, organizer decisions, and team discovery. The database remains authoritative; failed RLS requests are surfaced to the user.

## Offline mobile data

Android and iOS keep a per-account SQLite cache for competition lists and previously loaded tournament, team, player, schedule, standings, announcement, and notification data. When a network request fails, the app can show the last cached result. Text drafts for tournament, team, and player create/update operations are kept in a local outbox and retried on the next successful data load/refresh while the same account is signed in. The app shows a status banner while offline or while changes are waiting to sync. Supabase RLS still validates every queued write when it reaches the server; a rejected change remains visible as pending instead of being treated as synced.

The local database is created by `lib/core/offline/local_database.dart` as `matchday_id.db`; it is not a replacement for Supabase and is not a SQL Server/PostgreSQL instance. Sign in once while online before relying on cached data. Tournament registration, organizer approval, match score/fixture decisions, account changes, identity/NIK documents, and all image/document uploads still require internet. Identity document contents and NIK are deliberately never cached locally. Web preview does not use SQLite and remains online-only.

## Current implementation boundary

Auth supports registration, email/password login, password recovery email, session restoration, logout, and profile updates. The signed-in workspace provides organizer and team-manager activity contexts, tournament creation/status changes, team creation, team registration, and approve/reject registration actions.

The app includes player roster CRUD, private poster/team/player/evidence uploads with signed image URLs, tournament CRUD with database-guarded deletion, team CRUD, group editing and placement, scheduled-match deletion and score correction, announcement CRUD, database-computed standings, result disputes, and user notifications. The database remains the authority for these operations. Email verification and password recovery callbacks require the matching redirect URL in the Supabase allow list; test them on a configured device/project. Live two-user RLS tests still require execution against the user's Supabase project.

## Android build

Build an installable release-mode APK with the local Supabase configuration:

```powershell
flutter build apk --release --no-pub --dart-define-from-file=supabase.local.json
```

The output is `build/app/outputs/flutter-apk/app-release.apk`. The current Android release build uses the debug signing config, suitable for local installation only. Configure a private upload keystore and release signing before publishing to Google Play; never commit keystore passwords or `supabase.local.json`.

To produce smaller device-specific APKs, use `flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols --dart-define-from-file=supabase.local.json`. Distribute only the APK matching the target device architecture; the universal APK includes all supported native runtimes and is substantially larger. Keep the generated symbol files private because they are needed to de-obfuscate crash reports.

The most recent measured split APK sizes are about 17.7 MB (armeabi-v7a), 19.9 MB (arm64-v8a), and 21.4 MB (x86_64). These are still above a strict 15 MB APK limit. Flutter's engine and compiled Dart runtime account for most of the package; splitting architectures and removing unused packages cannot meet 15 MB for this build without reducing app scope or changing the delivery/technology requirements. Do not claim the 15 MB limit is met based on the universal APK or split APK build.
