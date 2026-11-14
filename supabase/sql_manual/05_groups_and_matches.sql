-- MATCHDAY_ID manual SQL stage: 05_groups_and_matches.sql
-- Run only after all preceding numbered stages succeeded.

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
