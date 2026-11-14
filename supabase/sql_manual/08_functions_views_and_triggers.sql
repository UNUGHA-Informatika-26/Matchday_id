-- MATCHDAY_ID manual SQL stage: 08_functions_views_and_triggers.sql
-- Run only after all preceding numbered stages succeeded.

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

do $$ declare v_table text; begin
  foreach v_table in array array['profiles','teams','players','tournaments','registrations','matches','announcements','result_disputes'] loop
    execute format('create or replace trigger set_updated_at before update on public.%I for each row execute function public.set_updated_at()', v_table);
  end loop;
end $$;
