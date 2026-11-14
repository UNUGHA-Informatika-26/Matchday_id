# MATCHDAY_ID Supabase database

This folder contains the initial PostgreSQL schema, row-level security policies, standings function, and private Storage bucket policies for MATCHDAY_ID.

## Before applying

The repository had no earlier SQL migration or local table definitions when this schema was prepared. The live Supabase catalog was not accessible from this workspace, so confirm in **Database > Table Editor** that these names are not already present before running the migration. The migration has a preflight guard that stops if any of its 14 public table names already exist. It does not drop tables or delete data. If the guard stops, inspect the existing schema and prepare an incremental migration for that schema instead of removing the guard.

The Flutter project already contains Supabase initialization. No client credential is needed in this SQL file. Never use a `service_role` key in Flutter.

## Migration order

For a new, empty MATCHDAY_ID schema, run this migration once:

1. [`migrations/20261031000100_initial_schema.sql`](migrations/20261031000100_initial_schema.sql)

If the earlier initial schema has already been applied, do not rerun the initial file. First inspect the live schema and then run [`migrations/20261031000200_hardening_existing_schema.sql`](migrations/20261031000200_hardening_existing_schema.sql) once. It is an additive correction for existing installations: it backfills profiles for existing Auth users, replaces three function bodies, revokes direct execution of trigger-only functions, and adds restrictive Storage guards. It does not drop tables or data. Do not run this patch on a partially installed schema; resolve the partial state after inspecting the catalog.

For staged execution in Supabase SQL Editor, see [`sql_manual/README.md`](sql_manual/README.md). Choose either the single migration above or the numbered manual files; do not execute both paths.

It creates the tables and constraints, auth/profile and audit triggers, RLS, the standings function, and the five Storage buckets and policies. The SQL is written for Supabase PostgreSQL, where the `auth` and `storage` schemas exist.

## Tables and relationships

| Table | Purpose and main relationship |
| --- | --- |
| `profiles` | Public app profile for one `auth.users` account; created by an Auth trigger. Passwords stay in Supabase Auth. |
| `teams` | Team profile owned by one profile. |
| `team_members` | Additional users associated with a team; unique per team and user. The owner can grant or revoke delegated `manager` access. |
| `players` | Roster entries belonging to a team; jersey numbers are unique within a team. |
| `tournaments` | Competition owned by an organizer profile. |
| `registrations` | A team's request to enter a tournament; unique for each tournament/team pair. |
| `tournament_groups` | Groups within a tournament; group names are unique within that tournament. |
| `group_teams` | Team assignment to one group; foreign keys ensure the team is registered in that tournament, and a team can only be assigned once per tournament. |
| `matches` | Fixture belonging to a tournament, optionally a group, with home and away registered teams. Scores cannot be negative. |
| `match_events` | Goal/card/substitution event for a match and its participating team; an optional player must belong to that team. |
| `announcements` | Tournament announcement; organizer must match the tournament owner. |
| `notifications` | Private notification belonging to one profile. |
| `result_disputes` | Match result dispute submitted by a manager of an approved participating team. |
| `audit_logs` | Append-only history for team/member/player, tournament/registration, group, match/event, announcement, and dispute changes. `action` stores INSERT/UPDATE/DELETE and before/after values are JSON. |

Foreign keys use cascade only for dependent records such as a profile's team memberships or a tournament's groups. Tournament ownership and match participant references use restrictive deletion where removing the parent would compromise competition history. A team with registrations cannot be deleted. A tournament can be deleted by its organizer only while draft or cancelled; normal completion should retain its history.

## Access model

There is no global organizer/manager role. `tournaments.organizer_id` and `teams.owner_id` establish ownership per record. One authenticated user may own tournaments and teams at the same time.

RLS is enabled for all 14 public tables. Organizers can manage only their own tournament data. Team owners can manage their teams and membership list; an owner may delegate team management by adding a `team_members` row with `member_role = 'manager'`. Owners and delegated managers can manage team details and players, submit or cancel registrations, manage team assets, and dispute results for approved participating teams. Managers cannot write fixtures, scores, match events, announcements, or audit records. Users can read and update only their own notifications. Audit records are inserted by a trigger and direct client writes are revoked.

Pendaftaran checks registration status, deadline, and quota in a database trigger. The trigger serializes new/activated registrations by locking the tournament row, so concurrent requests cannot exceed `max_teams`. Group and match triggers require approved participants.

The current profile policy intentionally exposes a user's profile row only to that user. A Flutter query joining another manager or organizer through `profiles` will not return that person's profile; use a future narrowly scoped directory view if the UI needs public identity fields, rather than granting access to phone numbers. Notifications are client-readable/updatable by their recipient but have no client INSERT policy; create them from trusted database triggers or a backend function.

`select * from public.get_tournament_standings('<tournament UUID>')` returns standings for league and group-knockout competitions from completed matches only. The `public.tournament_standings` security-invoker view exposes those results through tournament visibility and underlying RLS. It calculates points (3/1/0), goal difference, and ordering by points, goal difference, goals scored, then team name. The function checks the authenticated caller and only exposes standings for a tournament the caller organizes or one visible to authenticated users. It is read-only; clients cannot submit standings values.

## Apply through Supabase SQL Editor

1. Open the correct Supabase project and select **SQL Editor > New query**.
2. Open `migrations/20261031000100_initial_schema.sql` in this repository and copy the entire file into the query editor.
3. Run it once. The editor must report success for the whole script. If it stops at the preflight guard, do not remove the guard or rerun blindly; review the existing tables and write an incremental migration.
4. If successful, use **Database > Table Editor** to confirm all 14 public tables, their foreign keys, and RLS indicators.
5. Open **Storage** and confirm the five buckets are present and private.

The migration has not been applied by Codex. Creating this file does not create tables in the Supabase project until you run it.

## Verify profile trigger

Register a test user through Supabase Auth, then in **Table Editor > profiles** confirm a row exists with `profiles.id` equal to that user's Auth ID. The trigger copies `full_name` from Auth metadata, or uses the email prefix as a fallback. It does not copy or store a password.

## Test RLS

Test with two ordinary test accounts through the Flutter app or Supabase client, not with the service-role key. Create a team and tournament for account A, then sign in as account B and verify:

- B cannot update/delete A's team or tournament.
- B cannot approve registrations or change A's match schedule or scores.
- A manager can read and cancel their own registration, but cannot change its team or tournament.
- A user cannot read or update another user's notifications.
- A manager can submit a dispute only for a match involving their approved team.
- Neither account can insert, update, or delete audit rows directly.

The SQL Editor normally runs with elevated database privileges and bypasses RLS. Do not use a successful SQL Editor query as proof that client RLS works. Test through the authenticated client using each account's session. You can also inspect policies in **Database > Policies**.

## Storage paths and permissions

All buckets are private; use signed URLs when rendering files in Flutter. The migration creates each bucket with MIME and size limits. If a private bucket with one of these IDs already exists, its settings are left unchanged; inspect and adjust its MIME/size limits in Storage settings if needed. Store the object path in `poster_url`, `logo_url`, `photo_url`, or `evidence_url`, then request a signed URL when displaying it. Use these object paths:

- `tournament-posters/<tournament UUID>/<filename>`
- `tournament-logos/<tournament UUID>/<filename>`
- `team-logos/<team UUID>/<filename>`
- `player-photos/<team UUID>/<filename>`
- `dispute-evidence/<match UUID>/<uploader UUID>/<filename>`

Tournament owners can upload, replace, or delete files under their tournament path. Team owners and delegated team managers can do so under their team path. Dispute evidence can be uploaded by a manager of an approved team in a finalized match; the uploader and that tournament's organizer can read it. Authenticated users can read eligible tournament images and team images for visible tournament participants; only a team manager can change team files. Restrictive Storage policies prevent older permissive policies from widening access to these five buckets. MIME types and per-bucket file-size limits are set when the migration creates a new bucket.

## Future database changes

After this initial migration has been applied, do not edit it to change the live schema. Add a new timestamped file under `supabase/migrations/`, for example `20261101090000_add_team_social_links.sql`. Keep changes additive where possible, include a rollback/data-preservation plan for destructive changes, and review RLS policies alongside every new table or column. Apply each migration to a development project first, verify it, then apply it to production. Never add credentials or a `service_role` key to migration files or Flutter source.
