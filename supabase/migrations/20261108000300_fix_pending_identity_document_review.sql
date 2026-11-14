-- Allow the organizer of a pending registration to review submitted identity
-- documents and their private Storage objects despite players-table RLS.
begin;

create or replace function public.can_access_registration_identity_documents(
  p_registration_id uuid,
  p_player_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
set row_security = off
as $$
  select (select auth.uid()) is not null and exists (
    select 1
    from public.registrations r
    join public.players pl
      on pl.id = p_player_id
     and pl.team_id = r.team_id
    join public.tournaments t on t.id = r.tournament_id
    join public.profiles actor on actor.id = (select auth.uid())
    where r.id = p_registration_id
      and (
        (actor.account_type = 'organizer' and t.organizer_id = actor.id)
        or
        (actor.account_type = 'team_manager' and public.can_manage_team(r.team_id))
      )
  );
$$;

create or replace function public.can_access_identity_document_object(
  p_object_path text
)
returns boolean
language sql
stable
security definer
set search_path = ''
set row_security = off
as $$
  select exists (
    select 1
    from public.player_identity_documents d
    where d.object_path = p_object_path
      and public.can_access_registration_identity_documents(
        d.registration_id,
        d.player_id
      )
  );
$$;

revoke all on function public.can_access_registration_identity_documents(uuid, uuid)
  from public, anon;
revoke all on function public.can_access_identity_document_object(text)
  from public, anon;
grant execute on function public.can_access_registration_identity_documents(uuid, uuid)
  to authenticated;
grant execute on function public.can_access_identity_document_object(text)
  to authenticated;

drop policy if exists identity_documents_read_related
  on public.player_identity_documents;
create policy identity_documents_read_related
  on public.player_identity_documents
  for select to authenticated
  using (
    public.can_access_registration_identity_documents(registration_id, player_id)
  );

drop policy if exists identity_documents_read_related on storage.objects;
create policy identity_documents_read_related
  on storage.objects
  for select to authenticated
  using (
    bucket_id = 'player-identity-documents'
    and (select auth.uid()) is not null
    and public.can_access_identity_document_object(name)
  );

drop policy if exists identity_documents_storage_guard_select on storage.objects;
create policy identity_documents_storage_guard_select
  on storage.objects
  as restrictive
  for select to authenticated
  using (
    bucket_id <> 'player-identity-documents'
    or (
      (select auth.uid()) is not null
      and public.can_access_identity_document_object(name)
    )
  );

commit;
