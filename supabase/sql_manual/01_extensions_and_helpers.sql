-- MATCHDAY_ID manual SQL stage: 01_extensions_and_helpers.sql
-- Run only after all preceding numbered stages succeeded.

-- MATCHDAY_ID initial relational schema and row-level security.
-- Apply to a project whose public schema does not already contain these tables.

do $$
declare
  existing_objects text;
  existing_types text;
begin
  select string_agg(format('%I', c.relname), ', ' order by c.relname)
    into existing_objects
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relkind in ('r', 'p', 'v', 'm', 'f')
     and c.relname = any(array[
       'profiles', 'teams', 'team_members', 'players', 'tournaments', 'registrations',
       'tournament_groups', 'group_teams', 'matches', 'match_events', 'announcements',
       'notifications', 'result_disputes', 'audit_logs', 'tournament_standings'
     ]);
  if existing_objects is not null then
    raise exception 'MATCHDAY_ID database objects already exist in public schema: %. Inspect the existing schema and adapt this setup before applying it.', existing_objects;
  end if;
  select string_agg(t.typname, ', ' order by t.typname)
    into existing_types
    from pg_catalog.pg_type t
    join pg_catalog.pg_namespace n on n.oid = t.typnamespace
   where n.nspname = 'public'
     and t.typname = any(array[
       'team_member_role','competition_format','tournament_status','registration_status',
       'match_status','match_event_type','dispute_status'
     ]);
  if existing_types is not null then
    raise exception 'MATCHDAY_ID enum types already exist in public schema: %. Inspect the existing schema and adapt this migration before applying it.', existing_types;
  end if;
end;
$$;

do $$
begin
  if exists (select 1 from storage.buckets where id in (
    'tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence'
  ) and public) then
    raise exception 'MATCHDAY_ID media buckets must remain private; review existing bucket settings before applying policies';
  end if;
end;
$$;

create extension if not exists pgcrypto with schema extensions;

do $$ begin
  create type public.team_member_role as enum ('manager', 'coach', 'player', 'staff');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.competition_format as enum ('league', 'knockout', 'group_knockout');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.tournament_status as enum (
    'draft', 'published', 'registration_open', 'registration_closed',
    'ongoing', 'completed', 'cancelled'
  );
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.registration_status as enum ('pending', 'approved', 'rejected', 'cancelled');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.match_status as enum ('scheduled', 'live', 'completed', 'postponed', 'cancelled');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.match_event_type as enum ('goal', 'own_goal', 'yellow_card', 'red_card', 'substitution', 'penalty_goal', 'penalty_miss');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.dispute_status as enum ('pending', 'reviewed', 'accepted', 'rejected');
exception when duplicate_object then null; end $$;

create or replace function public.set_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
