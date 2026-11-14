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

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (length(btrim(full_name)) > 0),
  username text,
  phone text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists profiles_username_lower_uidx
  on public.profiles (lower(username)) where username is not null;

create or replace function public.create_profile_for_auth_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), nullif(split_part(new.email, '@', 1), ''), 'Pengguna')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;
create or replace trigger on_auth_user_created_profile
  after insert on auth.users for each row execute function public.create_profile_for_auth_user();

-- Backfill Auth users created before this schema was installed without replacing profiles.
insert into public.profiles (id, full_name)
select u.id,
       coalesce(nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
                nullif(split_part(u.email, '@', 1), ''), 'Pengguna')
from auth.users u
on conflict (id) do nothing;

create table if not exists public.teams (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) > 0),
  description text,
  logo_url text,
  owner_id uuid not null references public.profiles(id) on delete restrict,
  city text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id)
);
create index if not exists teams_owner_id_idx on public.teams(owner_id);
create index if not exists teams_city_lower_idx on public.teams(lower(city)) where city is not null;

create or replace function public.prevent_team_owner_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.owner_id <> old.owner_id then
    raise exception 'Team ownership cannot be transferred by a profile update';
  end if;
  return new;
end;
$$;
create or replace trigger teams_owner_immutable before update on public.teams
  for each row execute function public.prevent_team_owner_change();

create table if not exists public.team_members (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  member_role public.team_member_role not null default 'staff',
  created_at timestamptz not null default now(),
  unique (team_id, user_id)
);
create index if not exists team_members_user_id_idx on public.team_members(user_id);

create or replace function public.can_manage_team(p_team_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.teams t where t.id = p_team_id and t.owner_id = auth.uid()
    union all
    select 1 from public.team_members tm
      where tm.team_id = p_team_id and tm.user_id = auth.uid() and tm.member_role = 'manager'
  );
$$;

create table if not exists public.players (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  name text not null check (length(btrim(name)) > 0),
  jersey_number smallint check (jersey_number between 0 and 99),
  position text check (position in ('goalkeeper', 'defender', 'midfielder', 'forward')),
  photo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (team_id, jersey_number),
  unique (id, team_id)
);
create index if not exists players_team_id_idx on public.players(team_id);

create table if not exists public.tournaments (
  id uuid primary key default gen_random_uuid(),
  organizer_id uuid not null references public.profiles(id) on delete restrict,
  name text not null check (length(btrim(name)) > 0),
  description text,
  poster_url text,
  location text,
  start_date date,
  end_date date,
  registration_deadline timestamptz,
  registration_fee numeric(12,2) not null default 0 check (registration_fee >= 0),
  max_teams integer check (max_teams is null or max_teams > 1),
  competition_format public.competition_format not null default 'league',
  status public.tournament_status not null default 'draft',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organizer_id),
  check (start_date is null or end_date is null or end_date >= start_date)
);
create index if not exists tournaments_organizer_id_idx on public.tournaments(organizer_id);
create index if not exists tournaments_status_start_date_idx on public.tournaments(status, start_date);
create index if not exists tournaments_registration_deadline_idx on public.tournaments(registration_deadline)
  where status = 'registration_open';

create table if not exists public.registrations (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete restrict,
  registered_by uuid not null references public.profiles(id) on delete restrict,
  status public.registration_status not null default 'pending',
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tournament_id, team_id),
  unique (id, tournament_id, team_id),
  check (status <> 'rejected' or nullif(btrim(rejection_reason), '') is not null)
);
create index if not exists registrations_tournament_status_idx on public.registrations(tournament_id, status);
create index if not exists registrations_team_id_idx on public.registrations(team_id);
create index if not exists registrations_registered_by_idx on public.registrations(registered_by);

create table if not exists public.tournament_groups (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  name text not null check (length(btrim(name)) > 0),
  created_at timestamptz not null default now(),
  unique (tournament_id, name),
  unique (id, tournament_id)
);
create index if not exists tournament_groups_tournament_idx on public.tournament_groups(tournament_id);

create table if not exists public.group_teams (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null,
  tournament_id uuid not null,
  team_id uuid not null,
  created_at timestamptz not null default now(),
  foreign key (group_id, tournament_id) references public.tournament_groups(id, tournament_id) on delete cascade,
  foreign key (team_id) references public.teams(id) on delete restrict,
  foreign key (tournament_id, team_id) references public.registrations(tournament_id, team_id) on delete cascade,
  unique (group_id, team_id),
  unique (tournament_id, team_id)
);
create index if not exists group_teams_team_id_idx on public.group_teams(team_id);

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  group_id uuid,
  home_team_id uuid not null,
  away_team_id uuid not null,
  match_date timestamptz,
  location text,
  home_score smallint check (home_score is null or home_score >= 0),
  away_score smallint check (away_score is null or away_score >= 0),
  round_name text,
  status public.match_status not null default 'scheduled',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (group_id, tournament_id) references public.tournament_groups(id, tournament_id) on delete restrict,
  foreign key (home_team_id) references public.teams(id) on delete restrict,
  foreign key (away_team_id) references public.teams(id) on delete restrict,
  foreign key (tournament_id, home_team_id) references public.registrations(tournament_id, team_id) on delete restrict,
  foreign key (tournament_id, away_team_id) references public.registrations(tournament_id, team_id) on delete restrict,
  check (home_team_id <> away_team_id),
  check ((status = 'completed' and home_score is not null and away_score is not null) or status <> 'completed')
);
create index if not exists matches_tournament_date_idx on public.matches(tournament_id, match_date);
create index if not exists matches_group_date_idx on public.matches(group_id, match_date);
create index if not exists matches_home_team_idx on public.matches(home_team_id);
create index if not exists matches_away_team_idx on public.matches(away_team_id);

create table if not exists public.match_events (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete restrict,
  player_id uuid references public.players(id) on delete set null,
  event_type public.match_event_type not null,
  minute smallint check (minute is null or minute between 0 and 200),
  description text,
  created_at timestamptz not null default now()
);
create index if not exists match_events_match_idx on public.match_events(match_id, minute);

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  organizer_id uuid not null references public.profiles(id) on delete restrict,
  title text not null check (length(btrim(title)) > 0),
  content text not null check (length(btrim(content)) > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (tournament_id, organizer_id) references public.tournaments(id, organizer_id) on delete cascade
);
create index if not exists announcements_tournament_created_idx on public.announcements(tournament_id, created_at desc);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (length(btrim(title)) > 0),
  message text not null check (length(btrim(message)) > 0),
  notification_type text not null check (length(btrim(notification_type)) > 0),
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_created_idx on public.notifications(user_id, created_at desc);
create index if not exists notifications_unread_idx on public.notifications(user_id) where not is_read;

create table if not exists public.result_disputes (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  submitted_by uuid not null references public.profiles(id) on delete restrict,
  reason text not null check (length(btrim(reason)) > 0),
  evidence_url text,
  status public.dispute_status not null default 'pending',
  response text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists result_disputes_match_status_idx on public.result_disputes(match_id, status);
create index if not exists result_disputes_submitted_by_idx on public.result_disputes(submitted_by);
create unique index if not exists one_open_dispute_per_user_match_idx
  on public.result_disputes(match_id, submitted_by) where status in ('pending', 'reviewed');

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete set null,
  table_name text not null check (table_name in (
    'teams', 'team_members', 'players', 'tournaments', 'registrations', 'tournament_groups',
    'group_teams', 'matches', 'match_events', 'announcements', 'result_disputes'
  )),
  record_id uuid not null,
  action text not null check (action in ('INSERT', 'UPDATE', 'DELETE')),
  old_data jsonb,
  new_data jsonb,
  created_at timestamptz not null default now()
);
create index if not exists audit_logs_record_created_idx on public.audit_logs(table_name, record_id, created_at desc);
create index if not exists audit_logs_user_created_idx on public.audit_logs(user_id, created_at desc);

create or replace function public.check_registration_capacity()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_status public.tournament_status;
  v_deadline timestamptz;
  v_limit integer;
  v_count integer;
  v_entering_active boolean;
begin
  if tg_op = 'UPDATE' then
    if new.tournament_id <> old.tournament_id or new.team_id <> old.team_id or new.registered_by <> old.registered_by then
      raise exception 'Registration ownership and tournament cannot be changed';
    end if;
    if new.status = old.status then return new; end if;
    v_entering_active := new.status in ('pending', 'approved') and old.status not in ('pending', 'approved');
  else
    v_entering_active := new.status in ('pending', 'approved');
  end if;
  select t.status, t.registration_deadline, t.max_teams
    into v_status, v_deadline, v_limit
    from public.tournaments t where t.id = new.tournament_id for update;
  if not found then raise exception 'Tournament does not exist'; end if;
  if tg_op = 'UPDATE' and old.status = 'approved' and new.status <> 'approved'
     and exists (select 1 from public.matches m where m.tournament_id = new.tournament_id
       and (m.home_team_id = new.team_id or m.away_team_id = new.team_id)) then
    raise exception 'A team with scheduled matches cannot be withdrawn or unapproved';
  end if;
  if v_entering_active then
    if v_status <> 'registration_open' then raise exception 'Registration is not open'; end if;
    if v_deadline is not null and v_deadline < now() then raise exception 'Registration deadline has passed'; end if;
  end if;
  if new.status in ('pending', 'approved') and v_limit is not null then
    select count(*) into v_count from public.registrations r
      where r.tournament_id = new.tournament_id and r.status in ('pending', 'approved')
        and (tg_op = 'INSERT' or r.id <> new.id);
    if v_count >= v_limit then raise exception 'Tournament team capacity has been reached'; end if;
  end if;
  return new;
end;
$$;
create or replace trigger registrations_capacity_guard before insert or update on public.registrations
  for each row execute function public.check_registration_capacity();

create or replace function public.check_group_team_approved_registration()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.tournaments t where t.id = new.tournament_id for update;
  if not found then raise exception 'Tournament does not exist'; end if;
  if not exists (
    select 1 from public.registrations r
    where r.tournament_id = new.tournament_id and r.team_id = new.team_id and r.status = 'approved'
  ) then
    raise exception 'Only approved teams can be assigned to a group';
  end if;
  return new;
end;
$$;
create or replace trigger group_teams_approved_guard before insert or update on public.group_teams
  for each row execute function public.check_group_team_approved_registration();

create or replace function public.guard_group_team_fixture_history()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.tournaments t where t.id = old.tournament_id for update;
  if exists (select 1 from public.matches m where m.group_id = old.group_id
    and old.team_id in (m.home_team_id, m.away_team_id)) then
    raise exception 'A team assigned to a group with scheduled matches cannot be removed or moved';
  end if;
  if tg_op = 'UPDATE'
     and (new.group_id is distinct from old.group_id
       or new.team_id is distinct from old.team_id
       or new.tournament_id is distinct from old.tournament_id)
     and exists (select 1 from public.matches m where m.group_id = new.group_id
       and new.team_id in (m.home_team_id, m.away_team_id)) then
    raise exception 'A team cannot be moved into a group where it already has scheduled matches';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
create or replace trigger group_teams_fixture_history_guard before update or delete on public.group_teams
  for each row execute function public.guard_group_team_fixture_history();

create or replace function public.check_match_approved_teams()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.tournaments t where t.id = new.tournament_id for update;
  if not found then raise exception 'Tournament does not exist'; end if;
  if not exists (
    select 1 from public.registrations r
    where r.tournament_id = new.tournament_id and r.team_id = new.home_team_id and r.status = 'approved'
  ) or not exists (
    select 1 from public.registrations r
    where r.tournament_id = new.tournament_id and r.team_id = new.away_team_id and r.status = 'approved'
  ) then
    raise exception 'Both match teams must be approved tournament participants';
  end if;
  if new.group_id is not null and not exists (
    select 1 from public.group_teams gt where gt.group_id = new.group_id
      and gt.tournament_id = new.tournament_id
      and gt.team_id in (new.home_team_id, new.away_team_id)
    group by gt.group_id having count(distinct gt.team_id) = 2
  ) then
    raise exception 'Both teams must belong to the selected group';
  end if;
  return new;
end;
$$;
create or replace trigger matches_approved_teams_guard before insert or update on public.matches
  for each row execute function public.check_match_approved_teams();

create or replace function public.check_match_event_participant()
returns trigger language plpgsql set search_path = '' as $$
declare v_match public.matches%rowtype;
begin
  select * into v_match from public.matches where id = new.match_id;
  if not found or new.team_id not in (v_match.home_team_id, v_match.away_team_id) then
    raise exception 'Event team must be one of the teams in the match';
  end if;
  if new.player_id is not null and not exists (
    select 1 from public.players p where p.id = new.player_id and p.team_id = new.team_id
  ) then
    raise exception 'Event player must belong to the selected team';
  end if;
  return new;
end;
$$;
create or replace trigger match_events_participant_guard before insert or update on public.match_events
  for each row execute function public.check_match_event_participant();

create or replace function public.check_dispute_submitter()
returns trigger language plpgsql set search_path = '' as $$
declare v_tournament uuid; v_home uuid; v_away uuid;
begin
  select tournament_id, home_team_id, away_team_id into v_tournament, v_home, v_away
    from public.matches where id = new.match_id and status = 'completed'
      and home_score is not null and away_score is not null;
  if not found or not exists (
    select 1 from public.teams tm
    where public.can_manage_team(tm.id) and tm.id in (v_home, v_away)
      and exists (select 1 from public.registrations r where r.team_id = tm.id and r.tournament_id = v_tournament and r.status = 'approved')
  ) then raise exception 'Only a manager of a participating team may dispute a finalized match result'; end if;
  return new;
end;
$$;
create or replace trigger result_disputes_submitter_guard before insert on public.result_disputes
  for each row execute function public.check_dispute_submitter();

create or replace function public.prevent_dispute_submission_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.match_id <> old.match_id or new.submitted_by <> old.submitted_by
     or new.reason <> old.reason or new.evidence_url is distinct from old.evidence_url
     or new.created_at <> old.created_at then
    raise exception 'Dispute submission details cannot be changed after submission';
  end if;
  return new;
end;
$$;
create or replace trigger result_disputes_submission_immutable before update on public.result_disputes
  for each row execute function public.prevent_dispute_submission_change();

create or replace function public.write_audit_log()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_old jsonb; v_new jsonb; v_row jsonb;
begin
  if tg_op <> 'INSERT' then v_old := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then v_new := to_jsonb(new); end if;
  v_row := coalesce(v_new, v_old);
  insert into public.audit_logs(user_id, table_name, record_id, action, old_data, new_data)
  values (auth.uid(), tg_table_name, (v_row ->> 'id')::uuid, tg_op, v_old, v_new);
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
create or replace trigger audit_tournaments after insert or update or delete on public.tournaments for each row execute function public.write_audit_log();
create or replace trigger audit_teams after insert or update or delete on public.teams for each row execute function public.write_audit_log();
create or replace trigger audit_team_members after insert or update or delete on public.team_members for each row execute function public.write_audit_log();
create or replace trigger audit_players after insert or update or delete on public.players for each row execute function public.write_audit_log();
create or replace trigger audit_registrations after insert or update or delete on public.registrations for each row execute function public.write_audit_log();
create or replace trigger audit_tournament_groups after insert or update or delete on public.tournament_groups for each row execute function public.write_audit_log();
create or replace trigger audit_group_teams after insert or update or delete on public.group_teams for each row execute function public.write_audit_log();
create or replace trigger audit_matches after insert or update or delete on public.matches for each row execute function public.write_audit_log();
create or replace trigger audit_match_events after insert or update or delete on public.match_events for each row execute function public.write_audit_log();
create or replace trigger audit_announcements after insert or update or delete on public.announcements for each row execute function public.write_audit_log();
create or replace trigger audit_result_disputes after insert or update or delete on public.result_disputes for each row execute function public.write_audit_log();

create or replace function public.get_tournament_standings(p_tournament_id uuid)
returns table (
  "position" bigint,
  tournament_id uuid,
  group_id uuid,
  group_name text,
  team_id uuid,
  team_name text,
  played bigint,
  won bigint,
  drawn bigint,
  lost bigint,
  goals_for bigint,
  goals_against bigint,
  goal_difference bigint,
  points bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null or not exists (
    select 1 from public.tournaments t
    where t.id = p_tournament_id
      and (t.organizer_id = v_user_id or t.status in ('published','registration_open','registration_closed','ongoing','completed'))
  ) then
    raise exception 'Tournament standings are not available to this user' using errcode = '42501';
  end if;

  return query
  with team_scope as (
    select t.id as tournament_key, gt.group_id, tg.name as group_label,
           tm.id as team_key, tm.name as team_label
    from public.tournaments t
    join public.registrations r on r.tournament_id = t.id and r.status = 'approved'
    join public.teams tm on tm.id = r.team_id
    left join public.group_teams gt on gt.tournament_id = t.id and gt.team_id = r.team_id
    left join public.tournament_groups tg on tg.id = gt.group_id
    where t.id = p_tournament_id and t.competition_format in ('league','group_knockout')
      and (t.competition_format = 'league' or gt.group_id is not null)
  ), team_results as (
    select m.tournament_id as tournament_key, m.group_id, m.home_team_id as team_key,
           m.home_score::bigint as gf, m.away_score::bigint as ga
    from public.matches m
    join public.tournaments t on t.id = m.tournament_id
    where m.tournament_id = p_tournament_id and m.status = 'completed'
      and m.home_score is not null and m.away_score is not null
      and (t.competition_format = 'league' or m.group_id is not null)
    union all
    select m.tournament_id, m.group_id, m.away_team_id,
           m.away_score::bigint, m.home_score::bigint
    from public.matches m
    join public.tournaments t on t.id = m.tournament_id
    where m.tournament_id = p_tournament_id and m.status = 'completed'
      and m.home_score is not null and m.away_score is not null
      and (t.competition_format = 'league' or m.group_id is not null)
  ), aggregate_rows as (
    select s.tournament_key, s.group_id, s.group_label, s.team_key, s.team_label,
      count(r.team_key)::bigint as played,
      count(r.team_key) filter (where r.gf > r.ga)::bigint as won,
      count(r.team_key) filter (where r.gf = r.ga)::bigint as drawn,
      count(r.team_key) filter (where r.gf < r.ga)::bigint as lost,
      coalesce(sum(r.gf), 0)::bigint as goals_for,
      coalesce(sum(r.ga), 0)::bigint as goals_against,
      (coalesce(sum(r.gf), 0) - coalesce(sum(r.ga), 0))::bigint as goal_difference,
      (count(r.team_key) filter (where r.gf > r.ga))::bigint * 3
        + (count(r.team_key) filter (where r.gf = r.ga))::bigint as points
    from team_scope s
    left join team_results r on r.tournament_key = s.tournament_key
      and r.team_key = s.team_key and r.group_id is not distinct from s.group_id
    group by s.tournament_key, s.group_id, s.group_label, s.team_key, s.team_label
  )
  select row_number() over (
           partition by a.tournament_key, a.group_id
           order by a.points desc, a.goal_difference desc, a.goals_for desc, a.team_label asc
         ) as "position",
         a.tournament_key, a.group_id, a.group_label, a.team_key, a.team_label,
         a.played, a.won, a.drawn, a.lost, a.goals_for, a.goals_against,
         a.goal_difference, a.points
  from aggregate_rows a
  order by a.group_label nulls first, "position";
end;
$$;

create or replace view public.tournament_standings
with (security_invoker = true)
as
select s."position", s.tournament_id, s.group_id, s.group_name, s.team_id, s.team_name,
       s.played, s.won, s.drawn, s.lost, s.goals_for, s.goals_against,
       s.goal_difference, s.points
from public.tournaments t
cross join lateral public.get_tournament_standings(t.id) as s;

-- Buckets remain private. Store objects as:
-- tournament-posters|tournament-logos/<tournament UUID>/<file>
-- team-logos|player-photos/<team UUID>/<file>
-- dispute-evidence/<match UUID>/<uploader UUID>/<file>
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('tournament-posters', 'tournament-posters', false, 15728640, array['image/jpeg','image/png','image/webp']),
  ('tournament-logos', 'tournament-logos', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('team-logos', 'team-logos', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('player-photos', 'player-photos', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('dispute-evidence', 'dispute-evidence', false, 20971520, array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do nothing;

create policy matchday_tournament_assets_read on storage.objects for select to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (select 1 from public.tournaments t
    where t.id::text = (storage.foldername(name))[1]
      and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy matchday_tournament_assets_insert on storage.objects for insert to authenticated with check (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
);
create policy matchday_tournament_assets_update on storage.objects for update to authenticated
  using (bucket_id in ('tournament-posters','tournament-logos') and exists (
    select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
  ))
  with check (bucket_id in ('tournament-posters','tournament-logos') and exists (
    select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
  ));
create policy matchday_tournament_assets_delete on storage.objects for delete to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
);

create policy matchday_team_logos_read on storage.objects for select to authenticated using (bucket_id = 'team-logos');
create policy matchday_player_photos_read on storage.objects for select to authenticated using (
  bucket_id = 'player-photos'
  and exists (select 1 from public.teams tm where tm.id::text = (storage.foldername(name))[1]
    and (public.can_manage_team(tm.id) or exists (
      select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id
      where r.team_id = tm.id and r.status = 'approved' and t.organizer_id = (select auth.uid())
    )))
);
create policy matchday_team_assets_insert on storage.objects for insert to authenticated with check (
  bucket_id in ('team-logos','player-photos')
  and exists (select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id))
);
create policy matchday_team_assets_update on storage.objects for update to authenticated
  using (bucket_id in ('team-logos','player-photos') and exists (
    select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
  ))
  with check (bucket_id in ('team-logos','player-photos') and exists (
    select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
  ));
create policy matchday_team_assets_delete on storage.objects for delete to authenticated using (
  bucket_id in ('team-logos','player-photos')
  and exists (select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id))
);

create policy matchday_dispute_evidence_read on storage.objects for select to authenticated using (
  bucket_id = 'dispute-evidence' and (
    (storage.foldername(name))[2] = (select auth.uid())::text
    or exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
      where m.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
  )
);
create policy matchday_dispute_evidence_insert on storage.objects for insert to authenticated with check (
  bucket_id = 'dispute-evidence'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (select 1 from public.matches m
    join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
    join public.teams tm on tm.id = r.team_id and public.can_manage_team(tm.id)
    where m.id::text = (storage.foldername(name))[1] and r.team_id in (m.home_team_id, m.away_team_id))
);
create policy matchday_dispute_evidence_update on storage.objects for update to authenticated
  using (bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text
    and exists (select 1 from public.matches m
      join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
      where m.id::text = (storage.foldername(name))[1]
        and r.team_id in (m.home_team_id, m.away_team_id) and public.can_manage_team(r.team_id)))
  with check (bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text
    and exists (select 1 from public.matches m
      join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
      where m.id::text = (storage.foldername(name))[1]
        and r.team_id in (m.home_team_id, m.away_team_id) and public.can_manage_team(r.team_id)));
create policy matchday_dispute_evidence_delete on storage.objects for delete to authenticated using (
  bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text
);

-- Restrictive guards keep pre-existing permissive storage policies from widening
-- access to these private buckets. The standard policies above still grant access.
create policy matchday_storage_select_guard on storage.objects as restrictive for select to authenticated using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1]
          and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed'))
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams tm where tm.id::text = (storage.foldername(name))[1]
          and (public.can_manage_team(tm.id) or exists (
            select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id
            where r.team_id = tm.id and r.status = 'approved'
              and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed'))
          ))
      ))
      or (bucket_id = 'dispute-evidence' and (
        (storage.foldername(name))[2] = (select auth.uid())::text
        or exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
          where m.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
      ))
    )
  )
);
create policy matchday_storage_insert_guard on storage.objects as restrictive for insert to authenticated with check (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
      ))
      or (bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text and exists (
        select 1 from public.matches m join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
        join public.teams tm on tm.id = r.team_id and public.can_manage_team(tm.id)
        where m.id::text = (storage.foldername(name))[1] and r.team_id in (m.home_team_id,m.away_team_id)
      ))
    )
  )
);
create policy matchday_storage_update_guard on storage.objects as restrictive for update to authenticated
using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
      ))
      or (bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text and exists (
        select 1 from public.matches m join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
        where m.id::text = (storage.foldername(name))[1]
          and r.team_id in (m.home_team_id,m.away_team_id) and public.can_manage_team(r.team_id)
      ))
    )
  )
)
with check (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
      ))
      or (bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text and exists (
        select 1 from public.matches m join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
        where m.id::text = (storage.foldername(name))[1]
          and r.team_id in (m.home_team_id,m.away_team_id) and public.can_manage_team(r.team_id)
      ))
    )
  )
);
create policy matchday_storage_delete_guard on storage.objects as restrictive for delete to authenticated using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
      ))
      or (bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text)
    )
  )
);
-- Anonymous clients must never access the private MATCHDAY_ID buckets, even if
-- another PUBLIC policy exists on storage.objects. Unrelated buckets are untouched.
create policy matchday_storage_anon_select_guard on storage.objects as restrictive for select to anon using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
);
create policy matchday_storage_anon_insert_guard on storage.objects as restrictive for insert to anon with check (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
);
create policy matchday_storage_anon_update_guard on storage.objects as restrictive for update to anon
using (bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence'))
with check (bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence'));
create policy matchday_storage_anon_delete_guard on storage.objects as restrictive for delete to anon using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
);

do $$ declare v_table text; begin
  foreach v_table in array array['profiles','teams','players','tournaments','registrations','matches','announcements','result_disputes'] loop
    execute format('create or replace trigger set_updated_at before update on public.%I for each row execute function public.set_updated_at()', v_table);
  end loop;
end $$;

alter table public.profiles enable row level security;
alter table public.teams enable row level security;
alter table public.team_members enable row level security;
alter table public.players enable row level security;
alter table public.tournaments enable row level security;
alter table public.registrations enable row level security;
alter table public.tournament_groups enable row level security;
alter table public.group_teams enable row level security;
alter table public.matches enable row level security;
alter table public.match_events enable row level security;
alter table public.announcements enable row level security;
alter table public.notifications enable row level security;
alter table public.result_disputes enable row level security;
alter table public.audit_logs enable row level security;

create policy profiles_read_self on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_update_self on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy teams_read_authenticated on public.teams for select to authenticated using (true);
create policy teams_insert_owner on public.teams for insert to authenticated with check (owner_id = (select auth.uid()));
create policy teams_update_manager on public.teams for update to authenticated using (public.can_manage_team(id)) with check (public.can_manage_team(id));
create policy teams_delete_owner on public.teams for delete to authenticated using (
  owner_id = (select auth.uid()) and not exists (select 1 from public.registrations r where r.team_id = teams.id)
);

create policy team_members_read_related on public.team_members for select to authenticated using (
  user_id = (select auth.uid()) or exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid()))
);
create policy team_members_owner_insert on public.team_members for insert to authenticated
  with check (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())));
create policy team_members_owner_update on public.team_members for update to authenticated
  using (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())))
  with check (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())));
create policy team_members_owner_delete on public.team_members for delete to authenticated
  using (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())));

create policy players_read_related on public.players for select to authenticated using (
  public.can_manage_team(team_id)
  or exists (select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id
    where r.team_id = players.team_id and r.status = 'approved' and t.organizer_id = (select auth.uid()))
);
create policy players_manager_insert on public.players for insert to authenticated
  with check (public.can_manage_team(team_id));
create policy players_manager_update on public.players for update to authenticated
  using (public.can_manage_team(team_id))
  with check (public.can_manage_team(team_id));
create policy players_manager_delete on public.players for delete to authenticated
  using (public.can_manage_team(team_id));

create policy tournaments_read_visible on public.tournaments for select to authenticated using (
  organizer_id = (select auth.uid()) or status in ('published','registration_open','registration_closed','ongoing','completed')
);
create policy tournaments_insert_organizer on public.tournaments for insert to authenticated with check (organizer_id = (select auth.uid()));
create policy tournaments_update_organizer on public.tournaments for update to authenticated using (organizer_id = (select auth.uid())) with check (organizer_id = (select auth.uid()));
create policy tournaments_delete_organizer on public.tournaments for delete to authenticated using (
  organizer_id = (select auth.uid()) and status in ('draft','cancelled')
  and not exists (select 1 from public.registrations r where r.tournament_id = tournaments.id)
  and not exists (select 1 from public.matches m where m.tournament_id = tournaments.id)
);

create policy registrations_read_related on public.registrations for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
  or public.can_manage_team(team_id)
);
create policy registrations_manager_insert on public.registrations for insert to authenticated with check (
  registered_by = (select auth.uid()) and status = 'pending'
  and public.can_manage_team(team_id)
);
create policy registrations_organizer_update on public.registrations for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy registrations_manager_cancel on public.registrations for update to authenticated
  using (public.can_manage_team(team_id) and status in ('pending','approved'))
  with check (public.can_manage_team(team_id) and status = 'cancelled');

create policy tournament_groups_read_visible on public.tournament_groups for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy tournament_groups_organizer_insert on public.tournament_groups for insert to authenticated
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy tournament_groups_organizer_update on public.tournament_groups for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy tournament_groups_organizer_delete on public.tournament_groups for delete to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = tournament_groups.id));

create policy group_teams_read_visible on public.group_teams for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy group_teams_organizer_insert on public.group_teams for insert to authenticated
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy group_teams_organizer_update on public.group_teams for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = group_teams.group_id and group_teams.team_id in (m.home_team_id,m.away_team_id)))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = group_teams.group_id and group_teams.team_id in (m.home_team_id,m.away_team_id)));
create policy group_teams_organizer_delete on public.group_teams for delete to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = group_teams.group_id and group_teams.team_id in (m.home_team_id,m.away_team_id)));

create policy matches_read_related on public.matches for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy matches_organizer_insert on public.matches for insert to authenticated with check (
  exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
);
create policy matches_organizer_update on public.matches for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy matches_organizer_delete on public.matches for delete to authenticated using (
  status = 'scheduled'
  and not exists (select 1 from public.match_events e where e.match_id = matches.id)
  and not exists (select 1 from public.result_disputes d where d.match_id = matches.id)
  and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
);

create policy match_events_read_related on public.match_events for select to authenticated using (
  exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
    where m.id = match_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy match_events_organizer_insert on public.match_events for insert to authenticated
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));
create policy match_events_organizer_update on public.match_events for update to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));
create policy match_events_organizer_delete on public.match_events for delete to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));

create policy announcements_read_related on public.announcements for select to authenticated using (
  organizer_id = (select auth.uid()) or exists (select 1 from public.registrations r join public.teams tm on tm.id = r.team_id
    where r.tournament_id = announcements.tournament_id and r.status = 'approved' and public.can_manage_team(tm.id))
);
create policy announcements_organizer_insert on public.announcements for insert to authenticated
  with check (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy announcements_organizer_update on public.announcements for update to authenticated
  using (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy announcements_organizer_delete on public.announcements for delete to authenticated
  using (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));

create policy notifications_read_own on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy notifications_update_own on public.notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy disputes_read_submitter_or_organizer on public.result_disputes for select to authenticated using (
  submitted_by = (select auth.uid()) or exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
    where m.id = match_id and t.organizer_id = (select auth.uid()))
);
create policy disputes_submit_own on public.result_disputes for insert to authenticated with check (
  submitted_by = (select auth.uid()) and status = 'pending'
);
create policy disputes_organizer_update on public.result_disputes for update to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));

create policy audit_logs_read_related on public.audit_logs for select to authenticated using (
  user_id = (select auth.uid()) or
  (table_name = 'teams' and public.can_manage_team(record_id)) or
  (table_name = 'team_members' and (public.can_manage_team((coalesce(new_data, old_data) ->> 'team_id')::uuid))) or
  (table_name = 'players' and exists (select 1 from public.players p where p.id = record_id and public.can_manage_team(p.team_id))) or
  (table_name = 'tournaments' and exists (select 1 from public.tournaments t where t.id = record_id and t.organizer_id = (select auth.uid()))) or
  (table_name = 'registrations' and exists (select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id where r.id = record_id and t.organizer_id = (select auth.uid()))) or
  (table_name = 'matches' and exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = record_id and t.organizer_id = (select auth.uid()))) or
  (table_name = 'announcements' and exists (select 1 from public.announcements a where a.id = record_id and a.organizer_id = (select auth.uid()))) or
  (table_name = 'result_disputes' and exists (select 1 from public.result_disputes d join public.matches m on m.id = d.match_id join public.tournaments t on t.id = m.tournament_id where d.id = record_id and t.organizer_id = (select auth.uid())))
);

-- Remove direct write privileges for audit records; audit rows are created only by the trigger.
revoke all on public.audit_logs from public, anon, authenticated;

-- These SECURITY DEFINER routines are trigger-only; clients must not call them directly.
revoke all on function public.create_profile_for_auth_user() from public, anon, authenticated;
revoke all on function public.check_registration_capacity() from public, anon, authenticated;
revoke all on function public.check_group_team_approved_registration() from public, anon, authenticated;
revoke all on function public.guard_group_team_fixture_history() from public, anon, authenticated;
revoke all on function public.check_match_approved_teams() from public, anon, authenticated;
revoke all on function public.write_audit_log() from public, anon, authenticated;

grant usage on schema public to authenticated;
grant select, insert, update, delete on
  public.profiles, public.teams, public.team_members, public.players, public.tournaments,
  public.registrations, public.tournament_groups, public.group_teams, public.matches,
  public.match_events, public.announcements, public.notifications, public.result_disputes
  to authenticated;
grant select on public.audit_logs to authenticated;
grant select on public.tournament_standings to authenticated;
grant usage on type public.team_member_role, public.competition_format, public.tournament_status,
  public.registration_status, public.match_status, public.match_event_type, public.dispute_status to authenticated;
revoke all on function public.get_tournament_standings(uuid) from public, anon;
grant execute on function public.get_tournament_standings(uuid) to authenticated;
revoke all on function public.can_manage_team(uuid) from public, anon;
grant execute on function public.can_manage_team(uuid) to authenticated;

