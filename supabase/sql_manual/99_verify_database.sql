-- READ ONLY: run before setup to inspect existing objects, and after setup to verify them.

-- 1. Required public tables: expect 14 rows with exists = true.
with expected(table_name) as (
  values ('profiles'), ('teams'), ('team_members'), ('players'), ('tournaments'),
         ('registrations'), ('tournament_groups'), ('group_teams'), ('matches'),
         ('match_events'), ('announcements'), ('notifications'), ('result_disputes'), ('audit_logs')
)
select e.table_name, (t.table_name is not null) as exists
from expected e
left join information_schema.tables t
  on t.table_schema = 'public' and t.table_name = e.table_name and t.table_type = 'BASE TABLE'
order by e.table_name;

-- 2. Existing PK, FK, UNIQUE, and CHECK constraints.
select table_name, constraint_name, constraint_type
from information_schema.table_constraints
where constraint_schema = 'public'
  and table_name in (
    'profiles','teams','team_members','players','tournaments','registrations',
    'tournament_groups','group_teams','matches','match_events','announcements',
    'notifications','result_disputes','audit_logs'
  )
order by table_name, constraint_type, constraint_name;

-- 3. Foreign keys and their referenced tables/columns.
with expected(table_name, expected_fk_count) as (
  values ('profiles',1), ('teams',1), ('team_members',2), ('players',1), ('tournaments',1),
         ('registrations',3), ('tournament_groups',1), ('group_teams',3), ('matches',6),
         ('match_events',3), ('announcements',3), ('notifications',1), ('result_disputes',2), ('audit_logs',1)
), actual as (
  select source_class.relname as table_name, count(*) as actual_fk_count
  from pg_catalog.pg_constraint constraint_row
  join pg_catalog.pg_class source_class on source_class.oid = constraint_row.conrelid
  join pg_catalog.pg_namespace source_namespace on source_namespace.oid = source_class.relnamespace
  where constraint_row.contype = 'f' and source_namespace.nspname = 'public'
    and source_class.relname in (
      'profiles','teams','team_members','players','tournaments','registrations',
      'tournament_groups','group_teams','matches','match_events','announcements',
      'notifications','result_disputes','audit_logs'
    )
  group by source_class.relname
)
select e.table_name, e.expected_fk_count, coalesce(a.actual_fk_count, 0) as actual_fk_count,
       coalesce(a.actual_fk_count, 0) = e.expected_fk_count as count_matches
from expected e
left join actual a using (table_name)
order by e.table_name;

select source_class.relname as table_name,
       array_agg(source_column.attname order by source_key.ordinality) as columns,
       target_namespace.nspname as referenced_schema,
       target_class.relname as referenced_table,
       array_agg(target_column.attname order by source_key.ordinality) as referenced_columns,
       constraint_row.conname as constraint_name,
       bool_and(constraint_row.convalidated) as is_validated,
       bool_and(constraint_row.condeferrable) as is_deferrable
from pg_catalog.pg_constraint constraint_row
join pg_catalog.pg_class source_class on source_class.oid = constraint_row.conrelid
join pg_catalog.pg_namespace source_namespace on source_namespace.oid = source_class.relnamespace
join pg_catalog.pg_class target_class on target_class.oid = constraint_row.confrelid
join pg_catalog.pg_namespace target_namespace on target_namespace.oid = target_class.relnamespace
cross join lateral unnest(constraint_row.conkey) with ordinality as source_key(attnum, ordinality)
join pg_catalog.pg_attribute source_column
  on source_column.attrelid = source_class.oid and source_column.attnum = source_key.attnum
cross join lateral unnest(constraint_row.confkey) with ordinality as target_key(attnum, ordinality)
join pg_catalog.pg_attribute target_column
  on target_column.attrelid = target_class.oid and target_column.attnum = target_key.attnum
 and target_key.ordinality = source_key.ordinality
where constraint_row.contype = 'f'
  and source_namespace.nspname = 'public'
  and source_class.relname in (
    'profiles','teams','team_members','players','tournaments','registrations',
    'tournament_groups','group_teams','matches','match_events','announcements',
    'notifications','result_disputes','audit_logs'
  )
group by source_class.relname, target_namespace.nspname, target_class.relname,
         constraint_row.conname
order by source_class.relname, constraint_row.conname;

-- 4. Expected named secondary indexes: expect every row to have exists = true.
with expected(index_name) as (
  values
    ('profiles_username_lower_uidx'),
    ('teams_owner_id_idx'), ('teams_city_lower_idx'),
    ('team_members_user_id_idx'), ('players_team_id_idx'),
    ('tournaments_organizer_id_idx'), ('tournaments_status_start_date_idx'), ('tournaments_registration_deadline_idx'),
    ('registrations_tournament_status_idx'), ('registrations_team_id_idx'), ('registrations_registered_by_idx'),
    ('tournament_groups_tournament_idx'), ('group_teams_team_id_idx'),
    ('matches_tournament_date_idx'), ('matches_group_date_idx'), ('matches_home_team_idx'), ('matches_away_team_idx'),
    ('match_events_match_idx'), ('announcements_tournament_created_idx'),
    ('notifications_user_created_idx'), ('notifications_unread_idx'),
    ('result_disputes_match_status_idx'), ('result_disputes_submitted_by_idx'), ('one_open_dispute_per_user_match_idx'),
    ('audit_logs_record_created_idx'), ('audit_logs_user_created_idx')
)
select e.index_name, (i.indexname is not null) as exists
from expected e
left join pg_catalog.pg_indexes i
  on i.schemaname = 'public' and i.indexname = e.index_name
order by e.index_name;

-- 5. RLS state: expect row_security_enabled = true for every table.
with expected(table_name) as (
  values ('profiles'), ('teams'), ('team_members'), ('players'), ('tournaments'),
         ('registrations'), ('tournament_groups'), ('group_teams'), ('matches'),
         ('match_events'), ('announcements'), ('notifications'), ('result_disputes'), ('audit_logs')
)
select e.table_name, coalesce(c.relrowsecurity, false) as row_security_enabled
from expected e
left join pg_catalog.pg_namespace n on n.nspname = 'public'
left join pg_catalog.pg_class c on c.relname = e.table_name and c.relkind in ('r','p') and c.relnamespace = n.oid
order by e.table_name;

-- 6. Expected table policies: expect every row to have exists = true.
with expected(table_name, policy_name) as (
  values
    ('profiles','profiles_read_self'), ('profiles','profiles_update_self'),
    ('teams','teams_read_authenticated'), ('teams','teams_insert_owner'), ('teams','teams_update_manager'), ('teams','teams_delete_owner'),
    ('team_members','team_members_read_related'), ('team_members','team_members_owner_insert'), ('team_members','team_members_owner_update'), ('team_members','team_members_owner_delete'),
    ('players','players_read_related'), ('players','players_manager_insert'), ('players','players_manager_update'), ('players','players_manager_delete'),
    ('tournaments','tournaments_read_visible'), ('tournaments','tournaments_insert_organizer'), ('tournaments','tournaments_update_organizer'), ('tournaments','tournaments_delete_organizer'),
    ('registrations','registrations_read_related'), ('registrations','registrations_manager_insert'), ('registrations','registrations_organizer_update'), ('registrations','registrations_manager_cancel'),
    ('tournament_groups','tournament_groups_read_visible'), ('tournament_groups','tournament_groups_organizer_insert'), ('tournament_groups','tournament_groups_organizer_update'), ('tournament_groups','tournament_groups_organizer_delete'),
    ('group_teams','group_teams_read_visible'), ('group_teams','group_teams_organizer_insert'), ('group_teams','group_teams_organizer_update'), ('group_teams','group_teams_organizer_delete'),
    ('matches','matches_read_related'), ('matches','matches_organizer_insert'), ('matches','matches_organizer_update'), ('matches','matches_organizer_delete'),
    ('match_events','match_events_read_related'), ('match_events','match_events_organizer_insert'), ('match_events','match_events_organizer_update'), ('match_events','match_events_organizer_delete'),
    ('announcements','announcements_read_related'), ('announcements','announcements_organizer_insert'), ('announcements','announcements_organizer_update'), ('announcements','announcements_organizer_delete'),
    ('notifications','notifications_read_own'), ('notifications','notifications_update_own'),
    ('result_disputes','disputes_read_submitter_or_organizer'), ('result_disputes','disputes_submit_own'), ('result_disputes','disputes_organizer_update'), ('result_disputes','disputes_no_self_resolution_guard'),
    ('audit_logs','audit_logs_read_related')
)
select e.table_name, e.policy_name, (p.policyname is not null) as exists, p.cmd, p.roles
from expected e
left join pg_catalog.pg_policies p
  on p.schemaname = 'public' and p.tablename = e.table_name and p.policyname = e.policy_name
order by e.table_name, e.policy_name;

-- 7. Expected functions. Expect every name to be present.
with expected(function_name) as (
  values
    ('set_updated_at'), ('create_profile_for_auth_user'), ('prevent_team_owner_change'),
    ('can_manage_team'), ('check_registration_capacity'), ('check_group_team_approved_registration'),
    ('guard_group_team_fixture_history'), ('check_match_approved_teams'), ('check_match_event_participant'),
    ('check_dispute_submitter'), ('prevent_dispute_submission_change'), ('write_audit_log'),
    ('get_tournament_standings')
)
select e.function_name, (p.oid is not null) as exists
from expected e
left join pg_catalog.pg_namespace n on n.nspname = 'public'
left join pg_catalog.pg_proc p on p.proname = e.function_name and p.pronamespace = n.oid
order by e.function_name;

-- Function signatures, SECURITY DEFINER status, and function-level configuration.
select n.nspname as schema_name,
       p.oid::regprocedure as function_signature,
       p.prosecdef as is_security_definer,
       p.proconfig as function_settings
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'set_updated_at','create_profile_for_auth_user','prevent_team_owner_change','can_manage_team',
    'check_registration_capacity','check_group_team_approved_registration',
    'guard_group_team_fixture_history','check_match_approved_teams','check_match_event_participant',
    'check_dispute_submitter','prevent_dispute_submission_change','write_audit_log',
    'get_tournament_standings'
  )
order by p.proname, p.oid::regprocedure::text;

-- 8. Expected triggers: expect every row to have exists = true.
with expected(schema_name, table_name, trigger_name) as (
  values
    ('auth','users','on_auth_user_created_profile'),
    ('public','teams','teams_owner_immutable'),
    ('public','registrations','registrations_capacity_guard'),
    ('public','group_teams','group_teams_approved_guard'),
    ('public','group_teams','group_teams_fixture_history_guard'),
    ('public','matches','matches_approved_teams_guard'),
    ('public','match_events','match_events_participant_guard'),
    ('public','result_disputes','result_disputes_submitter_guard'),
    ('public','result_disputes','result_disputes_submission_immutable'),
    ('public','tournaments','audit_tournaments'),
    ('public','teams','audit_teams'),
    ('public','team_members','audit_team_members'),
    ('public','players','audit_players'),
    ('public','registrations','audit_registrations'),
    ('public','tournament_groups','audit_tournament_groups'),
    ('public','group_teams','audit_group_teams'),
    ('public','matches','audit_matches'),
    ('public','match_events','audit_match_events'),
    ('public','announcements','audit_announcements'),
    ('public','result_disputes','audit_result_disputes'),
    ('public','profiles','set_updated_at'),
    ('public','teams','set_updated_at'),
    ('public','players','set_updated_at'),
    ('public','tournaments','set_updated_at'),
    ('public','registrations','set_updated_at'),
    ('public','matches','set_updated_at'),
    ('public','announcements','set_updated_at'),
    ('public','result_disputes','set_updated_at')
)
select e.schema_name, e.table_name, e.trigger_name, (t.oid is not null) as exists,
       t.tgenabled as trigger_enabled_state
from expected e
left join pg_catalog.pg_namespace n on n.nspname = e.schema_name
left join pg_catalog.pg_class c on c.relnamespace = n.oid and c.relname = e.table_name
left join pg_catalog.pg_trigger t on t.tgrelid = c.oid and t.tgname = e.trigger_name and not t.tgisinternal
order by e.schema_name, e.table_name, e.trigger_name;

-- 9. Standings view and computation function.
select 'public.tournament_standings' as object_name,
       exists (select 1 from information_schema.views where table_schema = 'public' and table_name = 'tournament_standings') as exists
union all
select 'public.get_tournament_standings(uuid)',
       exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'public' and p.proname = 'get_tournament_standings');

select c.relname as view_name,
       coalesce(c.reloptions @> array['security_invoker=true'], false) as security_invoker_enabled
from pg_catalog.pg_class c
join pg_catalog.pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relname = 'tournament_standings' and c.relkind = 'v';

-- 10. Storage buckets: expect all five and public = false.
with expected(bucket_id) as (
  values ('tournament-posters'), ('tournament-logos'), ('team-logos'), ('player-photos'), ('dispute-evidence')
)
select e.bucket_id, (b.id is not null) as exists, b.public
from expected e
left join storage.buckets b on b.id = e.bucket_id
order by e.bucket_id;

-- 11. Expected Storage policies: expect every row to have exists = true.
with expected(policy_name) as (
  values
    ('matchday_tournament_assets_read'), ('matchday_tournament_assets_insert'),
    ('matchday_tournament_assets_update'), ('matchday_tournament_assets_delete'),
    ('matchday_team_logos_read'), ('matchday_player_photos_read'),
    ('matchday_team_assets_insert'), ('matchday_team_assets_update'), ('matchday_team_assets_delete'),
    ('matchday_dispute_evidence_read'), ('matchday_dispute_evidence_insert'),
    ('matchday_dispute_evidence_update'), ('matchday_dispute_evidence_delete'),
    ('matchday_storage_select_guard'), ('matchday_storage_insert_guard'),
    ('matchday_storage_update_guard'), ('matchday_storage_delete_guard'),
    ('matchday_storage_anon_select_guard'), ('matchday_storage_anon_insert_guard'),
    ('matchday_storage_anon_update_guard'), ('matchday_storage_anon_delete_guard')
)
select e.policy_name, (p.policyname is not null) as exists, p.cmd, p.roles, p.permissive, p.qual, p.with_check
from expected e
left join pg_catalog.pg_policies p
  on p.schemaname = 'storage' and p.tablename = 'objects' and p.policyname = e.policy_name
order by e.policy_name;

-- 12. Privilege checks: expect audit SELECT/INSERT as true/false and standings EXECUTE as false/true.
select case when to_regclass('public.audit_logs') is null then false
            else has_table_privilege('authenticated', to_regclass('public.audit_logs'), 'SELECT') end
         as authenticated_can_read_audit_logs,
       case when to_regclass('public.audit_logs') is null then false
            else has_table_privilege('authenticated', to_regclass('public.audit_logs'), 'INSERT') end
         as authenticated_can_insert_audit_logs,
       case when to_regprocedure('public.get_tournament_standings(uuid)') is null then false
            else has_function_privilege('anon', to_regprocedure('public.get_tournament_standings(uuid)'), 'EXECUTE') end
         as anon_can_read_standings,
       case when to_regprocedure('public.get_tournament_standings(uuid)') is null then false
            else has_function_privilege('authenticated', to_regprocedure('public.get_tournament_standings(uuid)'), 'EXECUTE') end
         as authenticated_can_read_standings,
       case when to_regprocedure('public.write_audit_log()') is null then false
            else has_function_privilege('authenticated', to_regprocedure('public.write_audit_log()'), 'EXECUTE') end
         as authenticated_can_call_audit_trigger,
       case when to_regprocedure('public.check_registration_capacity()') is null then false
            else has_function_privilege('authenticated', to_regprocedure('public.check_registration_capacity()'), 'EXECUTE') end
         as authenticated_can_call_registration_trigger;

-- 13. PostgreSQL version used for the security_invoker view option.
select version() as postgres_version;

-- 14. Registration upgrade columns: expect all five rows with exists = true.
with expected(column_name) as (
  values ('manager_note'), ('reviewed_by'), ('reviewed_at'), ('cancelled_by'), ('cancelled_at')
)
select e.column_name, (c.column_name is not null) as exists, c.data_type, c.is_nullable
from expected e
left join information_schema.columns c
  on c.table_schema = 'public'
 and c.table_name = 'registrations'
 and c.column_name = e.column_name
order by e.column_name;

-- 15. Registration upgrade objects: expect both indexes and both triggers.
with expected(object_name, object_type) as (
  values
    ('registrations_pending_queue_idx', 'index'),
    ('registrations_team_status_idx', 'index'),
    ('registrations_capacity_guard', 'trigger'),
    ('registrations_decision_metadata', 'trigger')
)
select e.object_name, e.object_type,
       case e.object_type
         when 'index' then to_regclass(format('public.%I', e.object_name)) is not null
         when 'trigger' then exists (
           select 1 from pg_catalog.pg_trigger tr
           join pg_catalog.pg_class rel on rel.oid = tr.tgrelid
           join pg_catalog.pg_namespace ns on ns.oid = rel.relnamespace
           where ns.nspname = 'public'
             and rel.relname = 'registrations'
             and tr.tgname = e.object_name
             and not tr.tgisinternal
         )
       end as exists
from expected e
order by e.object_type, e.object_name;

-- 16. Registration identity upgrade: expect identity_number and the review guard.
with expected(object_name, object_type) as (
  values
    ('identity_number', 'column'),
    ('player_identity_documents_identity_number_check', 'constraint'),
    ('registrations_identity_documents_guard', 'trigger')
)
select e.object_name, e.object_type,
       case e.object_type
         when 'column' then exists (
           select 1 from information_schema.columns c
           where c.table_schema = 'public'
             and c.table_name = 'player_identity_documents'
             and c.column_name = e.object_name
         )
         when 'constraint' then exists (
           select 1 from pg_catalog.pg_constraint con
           where con.conrelid = to_regclass('public.player_identity_documents')
             and con.conname = e.object_name
         )
         when 'trigger' then exists (
           select 1 from pg_catalog.pg_trigger tr
           join pg_catalog.pg_class rel on rel.oid = tr.tgrelid
           join pg_catalog.pg_namespace ns on ns.oid = rel.relnamespace
           where ns.nspname = 'public'
             and rel.relname = 'registrations'
             and tr.tgname = e.object_name
             and not tr.tgisinternal
         )
       end as exists
from expected e
order by e.object_type, e.object_name;

select count(*) as active_tournaments_missing_required_identity_card
from public.tournaments t
where t.status not in ('completed', 'cancelled')
  and not exists (
    select 1 from public.tournament_document_requirements q
    where q.tournament_id = t.id
      and q.document_type = 'identity_card'
      and q.required
  );

-- 17. Registration/image repair: function and roster guard should exist;
-- the four image buckets should remain private.
select
  to_regprocedure('public.reopen_team_registration(uuid)') is not null
    as manager_reopen_registration_function_exists,
  exists (
    select 1 from pg_catalog.pg_policies p
    where p.schemaname = 'public'
      and p.tablename = 'registrations'
      and p.policyname = 'registrations_require_roster_before_apply'
      and p.cmd = 'INSERT'
      and p.permissive = 'RESTRICTIVE'
  ) as registration_requires_roster_policy_exists;

select id as bucket_id, public as is_public
from storage.buckets
where id in ('tournament-posters','tournament-logos','team-logos','player-photos')
order by id;

select schemaname, tablename, policyname, permissive, cmd, roles
from pg_catalog.pg_policies
where schemaname = 'storage'
  and tablename = 'objects'
  and policyname like 'matchday%'
order by policyname, cmd;

-- 18. Pending identity-document review repair (manual stage 23).
select
  to_regprocedure(
    'public.can_access_registration_identity_documents(uuid,uuid)'
  ) is not null as identity_access_helper_exists,
  to_regprocedure(
    'public.can_access_identity_document_object(text)'
  ) is not null as storage_object_access_helper_exists,
  exists (
    select 1 from pg_catalog.pg_policies p
    where p.schemaname = 'public'
      and p.tablename = 'player_identity_documents'
      and p.policyname = 'identity_documents_read_related'
      and p.cmd = 'SELECT'
      and p.roles @> array['authenticated']::name[]
  ) as identity_document_read_policy_exists,
  exists (
    select 1 from pg_catalog.pg_policies p
    where p.schemaname = 'storage'
      and p.tablename = 'objects'
      and p.policyname = 'identity_documents_storage_guard_select'
      and p.cmd = 'SELECT'
      and p.permissive = 'RESTRICTIVE'
      and p.roles @> array['authenticated']::name[]
  ) as private_document_storage_guard_exists;
