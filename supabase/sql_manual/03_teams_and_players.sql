-- MATCHDAY_ID manual SQL stage: 03_teams_and_players.sql
-- Run only after all preceding numbered stages succeeded.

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

create function public.prevent_team_owner_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.owner_id <> old.owner_id then
    raise exception 'Team ownership cannot be transferred by a profile update';
  end if;
  return new;
end;
$$;
create trigger teams_owner_immutable before update on public.teams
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

create function public.can_manage_team(p_team_id uuid)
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
