-- Additive hardening for deployments that already applied the previous MATCHDAY_ID initial schema.
-- Run once only after confirming the 14 MATCHDAY_ID tables and five private buckets exist.
-- This file does not drop or rewrite tables/data. It backfills missing profiles, replaces
-- two function bodies, and adds Storage restrictive guards to contain older broad policies.

-- Backfill Auth users created before this schema was installed without replacing profiles.
insert into public.profiles (id, full_name)
select u.id,
       coalesce(nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
                nullif(split_part(u.email, '@', 1), ''), 'Pengguna')
from auth.users u
on conflict (id) do nothing;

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

-- Restrictive guards keep pre-existing permissive storage policies from widening
-- access to these private buckets. The standard policies above still grant access.
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_select_guard') then execute $policy$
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
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_insert_guard') then execute $policy$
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
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_update_guard') then execute $policy$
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
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_delete_guard') then execute $policy$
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
$policy$; end if; end $$;
-- Anonymous clients must never access the private MATCHDAY_ID buckets, even if
-- another PUBLIC policy exists on storage.objects. Unrelated buckets are untouched.
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_anon_select_guard') then execute $policy$
create policy matchday_storage_anon_select_guard on storage.objects as restrictive for select to anon using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_anon_insert_guard') then execute $policy$
create policy matchday_storage_anon_insert_guard on storage.objects as restrictive for insert to anon with check (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_anon_update_guard') then execute $policy$
create policy matchday_storage_anon_update_guard on storage.objects as restrictive for update to anon
using (bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence'))
with check (bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence'));
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_storage_anon_delete_guard') then execute $policy$
create policy matchday_storage_anon_delete_guard on storage.objects as restrictive for delete to anon using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
);
$policy$; end if; end $$;

-- Trigger-only SECURITY DEFINER functions should not be callable by API roles.
revoke all on function public.create_profile_for_auth_user() from public, anon, authenticated;
revoke all on function public.check_registration_capacity() from public, anon, authenticated;
revoke all on function public.check_group_team_approved_registration() from public, anon, authenticated;
revoke all on function public.guard_group_team_fixture_history() from public, anon, authenticated;
revoke all on function public.check_match_approved_teams() from public, anon, authenticated;
revoke all on function public.write_audit_log() from public, anon, authenticated;
