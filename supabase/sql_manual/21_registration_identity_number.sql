-- MATCHDAY_ID: require a national identity number and card per roster player.
-- Additive and safe for an existing project: no table, row, or Storage object is deleted.
-- Run after 15_account_types_and_identity.sql (and 19 if it is still pending).

begin;

alter table public.player_identity_documents
  add column if not exists identity_number text;

do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.player_identity_documents'::regclass
      and conname = 'player_identity_documents_identity_number_check'
  ) then
    alter table public.player_identity_documents
      add constraint player_identity_documents_identity_number_check
      check (
        (document_type = 'identity_card'
          and (identity_number is null or identity_number ~ '^[0-9]{16}$'))
        or (document_type <> 'identity_card' and identity_number is null)
      ) not valid;
  end if;
end;
$$;

-- Identity card and NIK are a fixed requirement for every tournament.
-- Existing optional document requirements are preserved.
insert into public.tournament_document_requirements(tournament_id, document_type, required)
select t.id, 'identity_card', true
from public.tournaments t
where t.status not in ('completed', 'cancelled')
on conflict (tournament_id, document_type)
do update set required = true;

-- Prevent client calls from removing the mandatory identity-card requirement.
create or replace function public.set_tournament_document_requirements(
  p_tournament_id uuid,
  p_document_types text[]
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_document_types text[];
begin
  if auth.uid() is null or not exists (
    select 1 from public.tournaments t
    join public.profiles p on p.id = t.organizer_id
    where t.id = p_tournament_id
      and t.organizer_id = auth.uid()
      and p.account_type = 'organizer'
  ) then
    raise exception 'Only the tournament organizer can configure document requirements'
      using errcode = '42501';
  end if;

  if exists (
    select 1 from public.registrations r
    where r.tournament_id = p_tournament_id and r.status = 'approved'
  ) then
    raise exception 'Document requirements cannot be changed after teams are approved'
      using errcode = '23514';
  end if;

  if exists (
    select 1 from unnest(coalesce(p_document_types, array[]::text[])) x
    where x not in ('identity_card', 'birth_certificate', 'player_photo')
  ) then
    raise exception 'Invalid document type' using errcode = '22023';
  end if;

  select array_agg(distinct x)
    into v_document_types
    from unnest(array_append(coalesce(p_document_types, array[]::text[]), 'identity_card')) x;

  delete from public.tournament_document_requirements q
  where q.tournament_id = p_tournament_id
    and not (q.document_type = any(v_document_types));

  insert into public.tournament_document_requirements(tournament_id, document_type, required)
  select p_tournament_id, x, true from unnest(v_document_types) x
  on conflict (tournament_id, document_type) do update set required = true;
end;
$$;
revoke all on function public.set_tournament_document_requirements(uuid, text[]) from public, anon;
grant execute on function public.set_tournament_document_requirements(uuid, text[]) to authenticated;

-- Manager may submit only their team documents, including the mandatory ID card.
-- The existing RLS checks on registration, roster ownership, role and requirement remain authoritative.
drop policy if exists identity_documents_manager_insert on public.player_identity_documents;
create policy identity_documents_manager_insert
on public.player_identity_documents for insert to authenticated
with check (
  status = 'pending' and reviewed_by is null and reviewed_at is null
  and (select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
  and exists (
    select 1 from public.players p
    join public.registrations r on r.id = registration_id
    where p.id = player_id and p.team_id = r.team_id
      and public.can_manage_team(p.team_id)
  )
  and (
    document_type = 'identity_card'
    or exists (
      select 1 from public.tournament_document_requirements q
      join public.registrations r on r.tournament_id = q.tournament_id
      join public.players p on p.id = player_id
      where r.id = registration_id and p.team_id = r.team_id
        and q.document_type = player_identity_documents.document_type
        and q.required
    )
  )
);

create or replace function public.require_identity_documents_before_approval()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'approved' and old.status is distinct from 'approved' then
    if not exists (select 1 from public.players p where p.team_id = new.team_id) then
      raise exception 'Team roster is empty; add players and submit their identity documents first'
        using errcode = '23514';
    end if;

    if exists (
      select 1 from public.players p
      where p.team_id = new.team_id
        and not exists (
          select 1 from public.player_identity_documents d
          where d.registration_id = new.id
            and d.player_id = p.id
            and d.document_type = 'identity_card'
            and d.identity_number ~ '^[0-9]{16}$'
            and d.status = 'verified'
        )
    ) then
      raise exception 'Every roster player must have a verified 16-digit identity number and identity card'
        using errcode = '23514';
    end if;

    if exists (
      select 1 from public.tournament_document_requirements q
      join public.players p on p.team_id = new.team_id
      where q.tournament_id = new.tournament_id and q.required
        and not exists (
          select 1 from public.player_identity_documents d
          where d.registration_id = new.id and d.player_id = p.id
            and d.document_type = q.document_type and d.status = 'verified'
        )
    ) then
      raise exception 'Required player documents have not been verified'
        using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.require_identity_documents_before_approval() from public, anon, authenticated;

commit;
