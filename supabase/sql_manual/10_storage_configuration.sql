-- MATCHDAY_ID manual SQL stage: 10_storage_configuration.sql
-- Run only after all preceding numbered stages succeeded.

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

do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_tournament_assets_read') then execute $policy$
create policy matchday_tournament_assets_read on storage.objects for select to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (select 1 from public.tournaments t
    where t.id::text = (storage.foldername(name))[1]
      and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_tournament_assets_insert') then execute $policy$
create policy matchday_tournament_assets_insert on storage.objects for insert to authenticated with check (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_tournament_assets_update') then execute $policy$
create policy matchday_tournament_assets_update on storage.objects for update to authenticated
  using (bucket_id in ('tournament-posters','tournament-logos') and exists (
    select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
  ))
  with check (bucket_id in ('tournament-posters','tournament-logos') and exists (
    select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid())
  ));
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_tournament_assets_delete') then execute $policy$
create policy matchday_tournament_assets_delete on storage.objects for delete to authenticated using (
  bucket_id in ('tournament-posters','tournament-logos')
  and exists (select 1 from public.tournaments t where t.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
);
$policy$; end if; end $$;

do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_team_logos_read') then execute $policy$
create policy matchday_team_logos_read on storage.objects for select to authenticated using (bucket_id = 'team-logos');
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_player_photos_read') then execute $policy$
create policy matchday_player_photos_read on storage.objects for select to authenticated using (
  bucket_id = 'player-photos'
  and exists (select 1 from public.teams tm where tm.id::text = (storage.foldername(name))[1]
    and (public.can_manage_team(tm.id) or exists (
      select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id
      where r.team_id = tm.id and r.status = 'approved' and t.organizer_id = (select auth.uid())
    )))
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_team_assets_insert') then execute $policy$
create policy matchday_team_assets_insert on storage.objects for insert to authenticated with check (
  bucket_id in ('team-logos','player-photos')
  and exists (select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id))
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_team_assets_update') then execute $policy$
create policy matchday_team_assets_update on storage.objects for update to authenticated
  using (bucket_id in ('team-logos','player-photos') and exists (
    select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
  ))
  with check (bucket_id in ('team-logos','player-photos') and exists (
    select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id)
  ));
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_team_assets_delete') then execute $policy$
create policy matchday_team_assets_delete on storage.objects for delete to authenticated using (
  bucket_id in ('team-logos','player-photos')
  and exists (select 1 from public.teams t where t.id::text = (storage.foldername(name))[1] and public.can_manage_team(t.id))
);
$policy$; end if; end $$;

do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_dispute_evidence_read') then execute $policy$
create policy matchday_dispute_evidence_read on storage.objects for select to authenticated using (
  bucket_id = 'dispute-evidence' and (
    (storage.foldername(name))[2] = (select auth.uid())::text
    or exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
      where m.id::text = (storage.foldername(name))[1] and t.organizer_id = (select auth.uid()))
  )
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_dispute_evidence_insert') then execute $policy$
create policy matchday_dispute_evidence_insert on storage.objects for insert to authenticated with check (
  bucket_id = 'dispute-evidence'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (select 1 from public.matches m
    join public.registrations r on r.tournament_id = m.tournament_id and r.status = 'approved'
    join public.teams tm on tm.id = r.team_id and public.can_manage_team(tm.id)
    where m.id::text = (storage.foldername(name))[1] and r.team_id in (m.home_team_id, m.away_team_id))
);
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_dispute_evidence_update') then execute $policy$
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
$policy$; end if; end $$;
do $$ begin if not exists (select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'matchday_dispute_evidence_delete') then execute $policy$
create policy matchday_dispute_evidence_delete on storage.objects for delete to authenticated using (
  bucket_id = 'dispute-evidence' and (storage.foldername(name))[2] = (select auth.uid())::text
);
$policy$; end if; end $$;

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
