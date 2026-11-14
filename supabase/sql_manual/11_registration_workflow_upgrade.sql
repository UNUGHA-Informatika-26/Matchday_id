-- Additive registration workflow upgrade for an existing MATCHDAY_ID database.
-- Safe to rerun. Does not drop tables, rows, or existing policies.
begin;

alter table public.registrations
  add column if not exists manager_note text,
  add column if not exists reviewed_by uuid references public.profiles(id) on delete set null,
  add column if not exists reviewed_at timestamptz,
  add column if not exists cancelled_by uuid references public.profiles(id) on delete set null,
  add column if not exists cancelled_at timestamptz;

create index if not exists registrations_pending_queue_idx
  on public.registrations (tournament_id, created_at)
  where status = 'pending';

create index if not exists registrations_team_status_idx
  on public.registrations (team_id, status, created_at desc);

-- Pending applications no longer consume a tournament slot. Slots are reserved
-- only when an organizer approves a team. Locking the tournament row serializes
-- simultaneous approvals, so max_teams cannot be exceeded by concurrent writes.
create or replace function public.check_registration_capacity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tournament_status public.tournament_status;
  v_deadline timestamptz;
  v_limit integer;
  v_approved_count integer;
begin
  if tg_op = 'UPDATE' then
    if new.tournament_id is distinct from old.tournament_id
       or new.team_id is distinct from old.team_id
       or new.registered_by is distinct from old.registered_by then
      raise exception 'Registration ownership and tournament cannot be changed'
        using errcode = '22023';
    end if;
    if new.status is not distinct from old.status then
      return new;
    end if;
  end if;

  select t.status, t.registration_deadline, t.max_teams
    into v_tournament_status, v_deadline, v_limit
    from public.tournaments as t
   where t.id = new.tournament_id
   for update;

  if not found then
    raise exception 'Tournament does not exist' using errcode = '23503';
  end if;

  if tg_op = 'UPDATE'
     and old.status = 'approved'
     and new.status <> 'approved'
     and exists (
       select 1
         from public.matches as m
        where m.tournament_id = new.tournament_id
          and (m.home_team_id = new.team_id or m.away_team_id = new.team_id)
     ) then
    raise exception 'A team with scheduled matches cannot be withdrawn or unapproved'
      using errcode = '23514';
  end if;

  -- Creating or reopening an application requires an open registration period.
  if new.status = 'pending'
     and (tg_op = 'INSERT' or old.status is distinct from 'pending') then
    if v_tournament_status <> 'registration_open' then
      raise exception 'Registration is not open' using errcode = '23514';
    end if;
    if v_deadline is not null and v_deadline < now() then
      raise exception 'Registration deadline has passed' using errcode = '23514';
    end if;
  end if;

  -- Existing applications may be decided after registration closes, but never
  -- after the tournament has started, completed, or been cancelled.
  if new.status = 'approved'
     and v_tournament_status not in ('registration_open', 'registration_closed') then
    raise exception 'This tournament cannot approve registrations in its current status'
      using errcode = '23514';
  end if;

  if new.status = 'approved' and v_limit is not null then
    select count(*)::integer
      into v_approved_count
      from public.registrations as r
     where r.tournament_id = new.tournament_id
       and r.status = 'approved'
       and (tg_op = 'INSERT' or r.id <> new.id);

    if v_approved_count >= v_limit then
      raise exception 'Tournament team capacity has been reached'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$$;

-- Replace in place; PostgreSQL 14+ supports CREATE OR REPLACE TRIGGER.
create or replace trigger registrations_capacity_guard
  before insert or update on public.registrations
  for each row execute function public.check_registration_capacity();

create or replace function public.track_registration_decision()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.reviewed_by := null;
    new.reviewed_at := null;
    new.cancelled_by := null;
    new.cancelled_at := null;
    return new;
  end if;

  if new.status is not distinct from old.status then
    -- These fields are server-maintained metadata and cannot be client-forged.
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
    new.cancelled_by := old.cancelled_by;
    new.cancelled_at := old.cancelled_at;
    return new;
  end if;

  if new.status in ('approved', 'rejected') then
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
    new.cancelled_by := null;
    new.cancelled_at := null;
  elsif new.status = 'cancelled' then
    new.cancelled_by := auth.uid();
    new.cancelled_at := now();
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
  elsif new.status = 'pending' then
    new.reviewed_by := null;
    new.reviewed_at := null;
    new.cancelled_by := null;
    new.cancelled_at := null;
  end if;

  return new;
end;
$$;

create or replace trigger registrations_decision_metadata
  before insert or update on public.registrations
  for each row execute function public.track_registration_decision();

commit;
