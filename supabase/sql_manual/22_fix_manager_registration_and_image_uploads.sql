-- MATCHDAY_ID operational repair for manager registration and private image buckets.
-- Run after 10_storage_configuration.sql, 11_registration_workflow_upgrade.sql,
-- 15_account_types_and_identity.sql, and 21_registration_identity_number.sql.
-- Additive/idempotent: no table, registration, or stored file is deleted.

begin;

-- Keep all MATCHDAY_ID image buckets private and align their limits with the app.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('tournament-posters', 'tournament-posters', false, 15728640, array['image/jpeg','image/png','image/webp']),
  ('tournament-logos', 'tournament-logos', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('team-logos', 'team-logos', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('player-photos', 'player-photos', false, 10485760, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  name = excluded.name,
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Rebuild the named asset policies so stale definitions from earlier attempts
-- cannot block authenticated owners. Restrictive guards below still enforce ownership.
drop policy if exists matchday_tournament_assets_read on storage.objects;
drop policy if exists matchday_tournament_assets_insert on storage.objects;
drop policy if exists matchday_tournament_assets_update on storage.objects;
drop policy if exists matchday_tournament_assets_delete on storage.objects;
drop policy if exists matchday_team_logos_read on storage.objects;
drop policy if exists matchday_player_photos_read on storage.objects;
drop policy if exists matchday_team_assets_insert on storage.objects;
drop policy if exists matchday_team_assets_update on storage.objects;
drop policy if exists matchday_team_assets_delete on storage.objects;
drop policy if exists matchday_dispute_evidence_read on storage.objects;
drop policy if exists matchday_dispute_evidence_insert on storage.objects;
drop policy if exists matchday_dispute_evidence_update on storage.objects;
drop policy if exists matchday_dispute_evidence_delete on storage.objects;
drop policy if exists matchday_storage_select_guard on storage.objects;
drop policy if exists matchday_storage_insert_guard on storage.objects;
drop policy if exists matchday_storage_update_guard on storage.objects;
drop policy if exists matchday_storage_delete_guard on storage.objects;

create policy matchday_tournament_assets_read on storage.objects
for select to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and (t.organizer_id = (select auth.uid())
        or t.status in ('published','registration_open','registration_closed','ongoing','completed'))
  )
);
create policy matchday_tournament_assets_insert on storage.objects
for insert to authenticated with check (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
);
create policy matchday_tournament_assets_update on storage.objects
for update to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
) with check (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
);
create policy matchday_tournament_assets_delete on storage.objects
for delete to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
);

create policy matchday_team_logos_read on storage.objects
for select to authenticated using (bucket_id = 'team-logos');
create policy matchday_player_photos_read on storage.objects
for select to authenticated using (
  bucket_id = 'player-photos'
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and (public.can_manage_team(tm.id) or exists (
        select 1 from public.registrations r
        join public.tournaments t on t.id = r.tournament_id
        where r.team_id = tm.id and r.status = 'approved'
          and t.organizer_id = (select auth.uid())
      ))
  )
);
create policy matchday_team_assets_insert on storage.objects
for insert to authenticated with check (
  bucket_id in ('team-logos','player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
);
create policy matchday_team_assets_update on storage.objects
for update to authenticated using (
  bucket_id in ('team-logos','player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
) with check (
  bucket_id in ('team-logos','player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
);
create policy matchday_team_assets_delete on storage.objects
for delete to authenticated using (
  bucket_id in ('team-logos','player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
);

-- Preserve dispute evidence restrictions while repairing the shared guards.
create policy matchday_dispute_evidence_read on storage.objects
for select to authenticated using (
  bucket_id = 'dispute-evidence' and (
    (storage.foldername(objects.name))[2] = (select auth.uid())::text
    or exists (
      select 1 from public.matches m
      join public.tournaments t on t.id = m.tournament_id
      where m.id::text = (storage.foldername(objects.name))[1]
        and t.organizer_id = (select auth.uid())
    )
  )
);
create policy matchday_dispute_evidence_insert on storage.objects
for insert to authenticated with check (
  bucket_id = 'dispute-evidence'
  and (storage.foldername(objects.name))[2] = (select auth.uid())::text
  and exists (
    select 1 from public.matches m
    join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
    where m.id::text = (storage.foldername(objects.name))[1]
      and r.team_id in (m.home_team_id,m.away_team_id)
      and public.can_manage_team(r.team_id)
  )
);
create policy matchday_dispute_evidence_update on storage.objects
for update to authenticated using (
  bucket_id = 'dispute-evidence'
  and (storage.foldername(objects.name))[2] = (select auth.uid())::text
) with check (
  bucket_id = 'dispute-evidence'
  and (storage.foldername(objects.name))[2] = (select auth.uid())::text
);
create policy matchday_dispute_evidence_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'dispute-evidence'
  and (storage.foldername(objects.name))[2] = (select auth.uid())::text
);

create policy matchday_storage_select_guard on storage.objects
as restrictive for select to authenticated using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    (select auth.uid()) is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1]
          and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed'))
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1]
          and (public.can_manage_team(tm.id) or exists (
            select 1 from public.registrations r
            join public.tournaments t on t.id = r.tournament_id
            where r.team_id = tm.id and r.status = 'approved'
              and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed'))
          ))
      ))
      or (bucket_id = 'dispute-evidence' and (
        (storage.foldername(objects.name))[2] = (select auth.uid())::text
        or exists (
          select 1 from public.matches m
          join public.tournaments t on t.id = m.tournament_id
          where m.id::text = (storage.foldername(objects.name))[1]
            and t.organizer_id = (select auth.uid())
        )
      ))
    )
  )
);
create policy matchday_storage_insert_guard on storage.objects
as restrictive for insert to authenticated with check (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    (select auth.uid()) is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1] and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
          where m.id::text = (storage.foldername(objects.name))[1]
            and r.team_id in (m.home_team_id,m.away_team_id)
            and public.can_manage_team(r.team_id)
        )
      )
    )
  )
);
create policy matchday_storage_update_guard on storage.objects
as restrictive for update to authenticated using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    (select auth.uid()) is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1] and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
          where m.id::text = (storage.foldername(objects.name))[1]
            and r.team_id in (m.home_team_id,m.away_team_id)
            and public.can_manage_team(r.team_id)
        )
      )
    )
  )
) with check (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    (select auth.uid()) is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1] and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
          where m.id::text = (storage.foldername(objects.name))[1]
            and r.team_id in (m.home_team_id,m.away_team_id)
            and public.can_manage_team(r.team_id)
        )
      )
    )
  )
);
create policy matchday_storage_delete_guard on storage.objects
as restrictive for delete to authenticated using (
  bucket_id not in ('tournament-posters','tournament-logos','team-logos','player-photos','dispute-evidence')
  or (
    (select auth.uid()) is not null and (
      (bucket_id in ('tournament-posters','tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1] and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos','player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1] and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
      )
    )
  )
);

-- A manager cannot create an application for a team that has no roster.
drop policy if exists registrations_require_roster_before_apply on public.registrations;
create policy registrations_require_roster_before_apply
on public.registrations as restrictive for insert to authenticated
with check (exists (select 1 from public.players p where p.team_id = registrations.team_id));

-- Reuse an existing application; allow a manager to reopen a rejected/cancelled
-- application only while the tournament is still open (capacity trigger validates it).
create or replace function public.reopen_team_registration(p_registration_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_registration public.registrations%rowtype;
begin
  if auth.uid() is null or (select p.account_type from public.profiles p where p.id = auth.uid()) is distinct from 'team_manager' then
    raise exception 'Only a team manager can reopen a registration' using errcode = '42501';
  end if;

  select r.* into v_registration
  from public.registrations r
  where r.id = p_registration_id
  for update;

  if not found then
    raise exception 'Registration not found or the team is not managed by this account' using errcode = '42501';
  end if;
  if not public.can_manage_team(v_registration.team_id) then
    raise exception 'Registration not found or the team is not managed by this account' using errcode = '42501';
  end if;

  if v_registration.status in ('pending','approved') then
    return v_registration.id;
  end if;
  if v_registration.status not in ('rejected','cancelled') then
    raise exception 'This registration cannot be reopened' using errcode = '23514';
  end if;

  update public.registrations r
  set status = 'pending', rejection_reason = null
  where r.id = p_registration_id;
  return p_registration_id;
end;
$$;
revoke all on function public.reopen_team_registration(uuid) from public, anon;
grant execute on function public.reopen_team_registration(uuid) to authenticated;

commit;
