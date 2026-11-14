-- MATCHDAY_ID manual SQL stage: 04_tournaments_and_registrations.sql
-- Run only after all preceding numbered stages succeeded.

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
