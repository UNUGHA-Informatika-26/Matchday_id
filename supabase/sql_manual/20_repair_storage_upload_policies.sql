-- MATCHDAY_ID repair: authenticated media uploads
-- Run this after sql_manual/10_storage_configuration.sql and the account/identity stage.
-- It replaces only the MATCHDAY_ID upload/update/delete policies; stored objects and
-- database rows are not deleted. Owners remain enforced by auth.uid()/can_manage_team.

begin;

-- Remove stale policy definitions created by earlier attempts so this repair takes effect.
drop policy if exists matchday_tournament_assets_insert on storage.objects;
drop policy if exists matchday_tournament_assets_update on storage.objects;
drop policy if exists matchday_tournament_assets_delete on storage.objects;
drop policy if exists matchday_team_assets_insert on storage.objects;
drop policy if exists matchday_team_assets_update on storage.objects;
drop policy if exists matchday_team_assets_delete on storage.objects;
drop policy if exists matchday_storage_insert_guard on storage.objects;
drop policy if exists matchday_storage_update_guard on storage.objects;
drop policy if exists matchday_storage_delete_guard on storage.objects;

-- Permissive grants: tournament assets belong to the tournament organizer;
-- team logos and player photos belong to a team owner/delegated manager.
create policy matchday_tournament_assets_insert
on storage.objects for insert to authenticated
with check (
  bucket_id in ('tournament-posters', 'tournament-logos')
  and (storage.foldername(objects.name))[1] is not null
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
);

create policy matchday_tournament_assets_update
on storage.objects for update to authenticated
using (
  bucket_id in ('tournament-posters', 'tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
)
with check (
  bucket_id in ('tournament-posters', 'tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
);

create policy matchday_tournament_assets_delete
on storage.objects for delete to authenticated
using (
  bucket_id in ('tournament-posters', 'tournament-logos')
  and exists (
    select 1 from public.tournaments t
    where t.id::text = (storage.foldername(objects.name))[1]
      and t.organizer_id = (select auth.uid())
  )
);

create policy matchday_team_assets_insert
on storage.objects for insert to authenticated
with check (
  bucket_id in ('team-logos', 'player-photos')
  and (storage.foldername(objects.name))[1] is not null
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
);

create policy matchday_team_assets_update
on storage.objects for update to authenticated
using (
  bucket_id in ('team-logos', 'player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
)
with check (
  bucket_id in ('team-logos', 'player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
);

create policy matchday_team_assets_delete
on storage.objects for delete to authenticated
using (
  bucket_id in ('team-logos', 'player-photos')
  and exists (
    select 1 from public.teams tm
    where tm.id::text = (storage.foldername(objects.name))[1]
      and public.can_manage_team(tm.id)
  )
);

-- Restrictive guards ensure any unrelated permissive policy cannot grant upload
-- rights to a different user's tournament/team or to another private bucket.
create policy matchday_storage_insert_guard
on storage.objects as restrictive for insert to authenticated
with check (
  bucket_id not in ('tournament-posters', 'tournament-logos', 'team-logos', 'player-photos', 'dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters', 'tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1]
          and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos', 'player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1]
          and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
          where m.id::text = (storage.foldername(objects.name))[1]
            and r.team_id in (m.home_team_id, m.away_team_id)
            and public.can_manage_team(r.team_id)
        )
      )
    )
  )
);

create policy matchday_storage_update_guard
on storage.objects as restrictive for update to authenticated
using (
  bucket_id not in ('tournament-posters', 'tournament-logos', 'team-logos', 'player-photos', 'dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters', 'tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1]
          and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos', 'player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1]
          and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
          where m.id::text = (storage.foldername(objects.name))[1]
            and r.team_id in (m.home_team_id, m.away_team_id)
            and public.can_manage_team(r.team_id)
        )
      )
    )
  )
)
with check (
  bucket_id not in ('tournament-posters', 'tournament-logos', 'team-logos', 'player-photos', 'dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters', 'tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1]
          and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos', 'player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1]
          and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
        and exists (
          select 1 from public.matches m
          join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
          where m.id::text = (storage.foldername(objects.name))[1]
            and r.team_id in (m.home_team_id, m.away_team_id)
            and public.can_manage_team(r.team_id)
        )
      )
    )
  )
);

create policy matchday_storage_delete_guard
on storage.objects as restrictive for delete to authenticated
using (
  bucket_id not in ('tournament-posters', 'tournament-logos', 'team-logos', 'player-photos', 'dispute-evidence')
  or (
    auth.uid() is not null and (
      (bucket_id in ('tournament-posters', 'tournament-logos') and exists (
        select 1 from public.tournaments t
        where t.id::text = (storage.foldername(objects.name))[1]
          and t.organizer_id = (select auth.uid())
      ))
      or (bucket_id in ('team-logos', 'player-photos') and exists (
        select 1 from public.teams tm
        where tm.id::text = (storage.foldername(objects.name))[1]
          and public.can_manage_team(tm.id)
      ))
      or (bucket_id = 'dispute-evidence'
        and (storage.foldername(objects.name))[2] = (select auth.uid())::text
      )
    )
  )
);

commit;
