-- MATCHDAY_ID manual SQL stage: 07_disputes_and_audit_logs.sql
-- Run only after all preceding numbered stages succeeded.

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
