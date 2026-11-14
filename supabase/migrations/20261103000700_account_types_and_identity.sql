-- Account type, identity requirements, private documents, and RLS.
begin;

-- Fail early with a useful message when the base schema is incomplete.
do $$
declare
  v_missing text;
begin
  select string_agg(req.name, ', ' order by req.name)
    into v_missing
    from unnest(array[
      'public.profiles', 'public.tournaments', 'public.teams',
      'public.team_members', 'public.players', 'public.registrations',
      'public.matches', 'public.tournament_groups', 'public.group_teams',
      'public.match_events', 'public.announcements', 'public.result_disputes',
      'storage.buckets', 'storage.objects'
    ]) as req(name)
   where to_regclass(req.name) is null;

  if v_missing is not null then
    raise exception 'Migration 15 needs base tables first: %', v_missing;
  end if;
  if to_regprocedure('public.can_manage_team(uuid)') is null then
    raise exception 'Migration 15 needs public.can_manage_team(uuid); apply the base schema first';
  end if;
end;
$$;

-- Account type is assigned once at signup and is never client-editable.
alter table public.profiles
  add column if not exists account_type text;

do $$ begin
  if not exists (select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.profiles'::regclass and conname = 'profiles_account_type_check') then
    alter table public.profiles add constraint profiles_account_type_check
      check (account_type is null or account_type in ('organizer', 'team_manager'));
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournaments' and policyname='account_type_tournament_read') then
    create policy account_type_tournament_read on public.tournaments as restrictive for select to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager'));
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='teams' and policyname='account_type_team_read') then
    create policy account_type_team_read on public.teams as restrictive for select to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager'));
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='players' and policyname='account_type_player_read') then
    create policy account_type_player_read on public.players as restrictive for select to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager'));
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='registrations' and policyname='account_type_registration_read') then
    create policy account_type_registration_read on public.registrations as restrictive for select to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager'));
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='matches' and policyname='account_type_match_read') then
    create policy account_type_match_read on public.matches as restrictive for select to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager'));
  end if;
end $$;

create or replace function public.create_profile_for_auth_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_account_type text;
begin
  v_account_type := new.raw_user_meta_data ->> 'account_type';
  if v_account_type not in ('organizer', 'team_manager') then
    v_account_type := null;
  end if;
  insert into public.profiles (id, full_name, phone, account_type)
  values (
    new.id,
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), nullif(split_part(new.email, '@', 1), ''), 'Pengguna'),
    nullif(btrim(new.raw_user_meta_data ->> 'phone'), ''),
    v_account_type
  ) on conflict (id) do nothing;
  return new;
end;
$$;

-- Existing users chose this value in the signup form before the profiles
-- column existed. Restore only valid signup values into still-unset profiles;
-- never overwrite an account type that is already assigned.
update public.profiles as p
   set account_type = u.raw_user_meta_data ->> 'account_type'
  from auth.users as u
 where u.id = p.id
   and p.account_type is null
   and u.raw_user_meta_data ->> 'account_type' in ('organizer', 'team_manager');

create or replace function public.guard_profile_account_type()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.account_type is distinct from old.account_type
     and current_user not in ('postgres', 'service_role') then
    raise exception 'Account type is immutable after registration' using errcode = '42501';
  end if;
  return new;
end;
$$;
do $$ begin
  if not exists (select 1 from pg_catalog.pg_trigger where tgname = 'profiles_account_type_immutable') then
    create trigger profiles_account_type_immutable before update on public.profiles
      for each row execute function public.guard_profile_account_type();
  end if;
end $$;
revoke update (account_type) on public.profiles from anon, authenticated;

create or replace function public.set_my_account_type(p_account_type text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current_type text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode='42501';
  end if;
  if p_account_type not in ('organizer','team_manager') then
    raise exception 'Invalid account type' using errcode='22023';
  end if;
  select p.account_type into v_current_type
  from public.profiles p
  where p.id=(select auth.uid())
  for update;
  if not found then
    raise exception 'Profile not found' using errcode='P0002';
  end if;
  if v_current_type is null then
    update public.profiles p
      set account_type=p_account_type
      where p.id=(select auth.uid());
    v_current_type := p_account_type;
  elsif v_current_type <> p_account_type then
    raise exception 'Account type is already set and cannot be changed' using errcode='42501';
  end if;
  return v_current_type;
end;
$$;
revoke all on function public.set_my_account_type(text) from public, anon;
grant execute on function public.set_my_account_type(text) to authenticated;

-- Require the immutable account category for each write path. Existing owner
-- and relation policies continue to limit access to the user's own records.
do $$ begin
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournaments' and policyname='account_type_tournament_insert') then
    create policy account_type_tournament_insert on public.tournaments as restrictive for insert to authenticated with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournaments' and policyname='account_type_tournament_update') then
    create policy account_type_tournament_update on public.tournaments as restrictive for update to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='organizer') with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournaments' and policyname='account_type_tournament_delete') then
    create policy account_type_tournament_delete on public.tournaments as restrictive for delete to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='teams' and policyname='account_type_team_insert') then
    create policy account_type_team_insert on public.teams as restrictive for insert to authenticated with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='teams' and policyname='account_type_team_update') then
    create policy account_type_team_update on public.teams as restrictive for update to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='team_manager') with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='teams' and policyname='account_type_team_delete') then
    create policy account_type_team_delete on public.teams as restrictive for delete to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='players' and policyname='account_type_player_write') then
    create policy account_type_player_write on public.players as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='team_manager') with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='team_members' and policyname='account_type_member_write') then
    create policy account_type_member_write on public.team_members as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='team_manager') with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='matches' and policyname='account_type_match_write') then
    create policy account_type_match_write on public.matches as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager')) with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournament_groups' and policyname='account_type_group_write') then
    create policy account_type_group_write on public.tournament_groups as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager')) with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='group_teams' and policyname='account_type_group_team_write') then
    create policy account_type_group_team_write on public.group_teams as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager')) with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='match_events' and policyname='account_type_match_event_write') then
    create policy account_type_match_event_write on public.match_events as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager')) with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='announcements' and policyname='account_type_announcement_write') then
    create policy account_type_announcement_write on public.announcements as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid())) in ('organizer','team_manager')) with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
  if to_regclass('public.team_formations') is not null
     and not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='team_formations' and policyname='account_type_formation_access') then
    create policy account_type_formation_access on public.team_formations as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='team_manager') with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if to_regclass('public.team_formation_players') is not null
     and not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='team_formation_players' and policyname='account_type_formation_player_access') then
    create policy account_type_formation_player_access on public.team_formation_players as restrictive for all to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='team_manager') with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
end $$;

do $$ begin
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='registrations' and policyname='account_type_registration_insert') then
    create policy account_type_registration_insert on public.registrations as restrictive for insert to authenticated with check (
      (select account_type from public.profiles where id=(select auth.uid()))='team_manager' and public.can_manage_team(team_id)
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='registrations' and policyname='account_type_registration_update') then
    create policy account_type_registration_update on public.registrations as restrictive for update to authenticated using (
      ((select account_type from public.profiles where id=(select auth.uid()))='organizer' and exists (select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=(select auth.uid()))) or
      ((select account_type from public.profiles where id=(select auth.uid()))='team_manager' and public.can_manage_team(team_id))
    ) with check (
      ((select account_type from public.profiles where id=(select auth.uid()))='organizer' and exists (select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=(select auth.uid()))) or
      ((select account_type from public.profiles where id=(select auth.uid()))='team_manager' and public.can_manage_team(team_id))
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='result_disputes' and policyname='account_type_dispute_insert') then
    create policy account_type_dispute_insert on public.result_disputes as restrictive for insert to authenticated with check ((select account_type from public.profiles where id=(select auth.uid()))='team_manager');
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='result_disputes' and policyname='account_type_dispute_update') then
    create policy account_type_dispute_update on public.result_disputes as restrictive for update to authenticated using ((select account_type from public.profiles where id=(select auth.uid()))='organizer') with check ((select account_type from public.profiles where id=(select auth.uid()))='organizer');
  end if;
end $$;

-- Tournament discovery reads public statuses only; draft remains private to owner.
-- Requirements are per tournament, while uploaded identity files stay private.
create table if not exists public.tournament_document_requirements (
  id uuid primary key default gen_random_uuid(),
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  document_type text not null check (document_type in ('identity_card', 'birth_certificate', 'player_photo')),
  required boolean not null default true,
  created_at timestamptz not null default now(),
  unique (tournament_id, document_type)
);
create index if not exists tournament_document_requirements_tournament_idx
  on public.tournament_document_requirements(tournament_id);

create or replace function public.set_tournament_document_requirements(
  p_tournament_id uuid,
  p_document_types text[]
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.tournaments t join public.profiles p on p.id=t.organizer_id
    where t.id=p_tournament_id and t.organizer_id=auth.uid() and p.account_type='organizer'
  ) then
    raise exception 'Only the tournament organizer can configure document requirements' using errcode='42501';
  end if;
  if exists (select 1 from public.registrations r where r.tournament_id=p_tournament_id and r.status='approved') then
    raise exception 'Document requirements cannot be changed after teams are approved' using errcode='23514';
  end if;
  if exists (select 1 from unnest(coalesce(p_document_types, array[]::text[])) x
    where x not in ('identity_card','birth_certificate','player_photo')) then
    raise exception 'Invalid document type' using errcode='22023';
  end if;
  delete from public.tournament_document_requirements q
   where q.tournament_id=p_tournament_id
     and not (q.document_type = any(coalesce(p_document_types, array[]::text[])));
  insert into public.tournament_document_requirements(tournament_id,document_type,required)
  select p_tournament_id,x,true from unnest(coalesce(p_document_types,array[]::text[])) x
  on conflict (tournament_id,document_type) do update set required=true;
end;
$$;
revoke all on function public.set_tournament_document_requirements(uuid,text[]) from public, anon;
grant execute on function public.set_tournament_document_requirements(uuid,text[]) to authenticated;

create or replace function public.get_registration_roster(p_registration_id uuid)
returns table (player_id uuid, player_name text, jersey_number smallint, player_position text, photo_url text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.name, p.jersey_number, p.position, p.photo_url
  from public.registrations r
  join public.tournaments t on t.id=r.tournament_id
  join public.profiles pr on pr.id=t.organizer_id and pr.account_type='organizer'
  join public.players p on p.team_id=r.team_id
  where r.id=p_registration_id and t.organizer_id=(select auth.uid())
  order by p.jersey_number nulls last, p.name;
$$;
revoke all on function public.get_registration_roster(uuid) from public, anon;
grant execute on function public.get_registration_roster(uuid) to authenticated;

create table if not exists public.player_identity_documents (
  id uuid primary key default gen_random_uuid(),
  registration_id uuid not null references public.registrations(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  document_type text not null check (document_type in ('identity_card', 'birth_certificate', 'player_photo')),
  object_path text not null unique,
  consent_at timestamptz not null,
  consent_version text not null check (consent_version = 'identity-verification-v1'),
  status text not null default 'pending' check (status in ('pending', 'verified', 'rejected')),
  rejection_reason text,
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (registration_id, player_id, document_type),
  check (status <> 'rejected' or nullif(btrim(rejection_reason), '') is not null),
  check ((status = 'pending' and reviewed_by is null and reviewed_at is null) or
         (status <> 'pending' and reviewed_by is not null and reviewed_at is not null))
);
create index if not exists player_identity_documents_registration_idx
  on public.player_identity_documents(registration_id, status);
create index if not exists player_identity_documents_player_idx
  on public.player_identity_documents(player_id);
do $$ begin
  if not exists (select 1 from pg_catalog.pg_trigger where tgname='player_identity_documents_updated_at') then
    create trigger player_identity_documents_updated_at before update on public.player_identity_documents
      for each row execute function public.set_updated_at();
  end if;
end $$;

create or replace function public.stamp_identity_document_consent()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.consent_at := now();
  new.status := 'pending';
  new.reviewed_by := null;
  new.reviewed_at := null;
  new.rejection_reason := null;
  return new;
end;
$$;
do $$ begin
  if not exists (select 1 from pg_catalog.pg_trigger where tgname='player_identity_documents_consent_stamp') then
    create trigger player_identity_documents_consent_stamp before insert on public.player_identity_documents
      for each row execute function public.stamp_identity_document_consent();
  end if;
end $$;

alter table public.tournament_document_requirements enable row level security;
alter table public.player_identity_documents enable row level security;

do $$ begin
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournament_document_requirements' and policyname='document_requirements_read_related') then
    create policy document_requirements_read_related on public.tournament_document_requirements for select to authenticated using (
      exists (select 1 from public.tournaments t where t.id=tournament_id and t.organizer_id=(select auth.uid())) or
      exists (select 1 from public.registrations r join public.teams tm on tm.id=r.team_id where r.tournament_id=tournament_id and public.can_manage_team(tm.id))
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournament_document_requirements' and policyname='document_requirements_organizer_insert') then
    create policy document_requirements_organizer_insert on public.tournament_document_requirements for insert to authenticated with check (
      exists (select 1 from public.tournaments t join public.profiles pr on pr.id=t.organizer_id where t.id=tournament_id and t.organizer_id=(select auth.uid()) and pr.account_type='organizer')
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournament_document_requirements' and policyname='document_requirements_organizer_update') then
    create policy document_requirements_organizer_update on public.tournament_document_requirements for update to authenticated using (
      exists (select 1 from public.tournaments t join public.profiles pr on pr.id=t.organizer_id where t.id=tournament_id and t.organizer_id=(select auth.uid()) and pr.account_type='organizer')
    ) with check (exists (select 1 from public.tournaments t join public.profiles pr on pr.id=t.organizer_id where t.id=tournament_id and t.organizer_id=(select auth.uid()) and pr.account_type='organizer'));
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='tournament_document_requirements' and policyname='document_requirements_organizer_delete') then
    create policy document_requirements_organizer_delete on public.tournament_document_requirements for delete to authenticated using (
      exists (select 1 from public.tournaments t join public.profiles pr on pr.id=t.organizer_id where t.id=tournament_id and t.organizer_id=(select auth.uid()) and pr.account_type='organizer')
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='player_identity_documents' and policyname='identity_documents_read_related') then
    create policy identity_documents_read_related on public.player_identity_documents for select to authenticated using (
      exists (select 1 from public.players p where p.id=player_id and public.can_manage_team(p.team_id) and (select account_type from public.profiles where id=(select auth.uid()))='team_manager') or
      exists (select 1 from public.registrations r join public.players p on p.id=player_id join public.tournaments t on t.id=r.tournament_id where r.id=registration_id and r.team_id=p.team_id and t.organizer_id=(select auth.uid()) and (select account_type from public.profiles where id=(select auth.uid()))='organizer')
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='player_identity_documents' and policyname='identity_documents_manager_insert') then
    create policy identity_documents_manager_insert on public.player_identity_documents for insert to authenticated with check (
      status='pending' and reviewed_by is null and reviewed_at is null and
      (select account_type from public.profiles where id=(select auth.uid()))='team_manager' and
      exists (select 1 from public.players p join public.registrations r on r.id=registration_id where p.id=player_id and p.team_id=r.team_id and public.can_manage_team(p.team_id)) and
      exists (select 1 from public.tournament_document_requirements q join public.registrations r on r.tournament_id=q.tournament_id join public.players p on p.id=player_id where r.id=registration_id and p.team_id=r.team_id and q.document_type=player_identity_documents.document_type and q.required)
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='player_identity_documents' and policyname='identity_documents_review_update') then
    create policy identity_documents_review_update on public.player_identity_documents for update to authenticated using (
      exists (select 1 from public.registrations r join public.tournaments t on t.id=r.tournament_id where r.id=registration_id and t.organizer_id=(select auth.uid()) and (select account_type from public.profiles where id=(select auth.uid()))='organizer')
    ) with check (
      status in ('verified','rejected') and reviewed_by=(select auth.uid()) and reviewed_at is not null and
      exists (select 1 from public.registrations r join public.tournaments t on t.id=r.tournament_id where r.id=registration_id and t.organizer_id=(select auth.uid()) and (select account_type from public.profiles where id=(select auth.uid()))='organizer')
    );
  end if;
  if not exists (select 1 from pg_catalog.pg_policies where schemaname='public' and tablename='player_identity_documents' and policyname='identity_documents_manager_resubmit') then
    create policy identity_documents_manager_resubmit on public.player_identity_documents for update to authenticated using (
      status='rejected' and (select account_type from public.profiles where id=(select auth.uid()))='team_manager' and
      exists (select 1 from public.players p join public.registrations r on r.id=registration_id where p.id=player_id and p.team_id=r.team_id and public.can_manage_team(p.team_id))
    ) with check (
      status='pending' and reviewed_by is null and reviewed_at is null and rejection_reason is null and
      exists (select 1 from public.players p join public.registrations r on r.id=registration_id where p.id=player_id and p.team_id=r.team_id and public.can_manage_team(p.team_id))
    );
  end if;
end $$;

create or replace function public.guard_identity_document_review()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.registration_id is distinct from old.registration_id or new.player_id is distinct from old.player_id or
     new.document_type is distinct from old.document_type or new.object_path is distinct from old.object_path or
     new.consent_at is distinct from old.consent_at or new.consent_version is distinct from old.consent_version then
    if not public.can_manage_team((select p.team_id from public.players p where p.id=old.player_id)) then
      raise exception 'Identity document ownership fields are immutable' using errcode='42501';
    end if;
  end if;
  if new.status is distinct from old.status then
    if new.status='pending' and old.status='rejected'
       and public.can_manage_team((select p.team_id from public.players p where p.id=old.player_id)) then
      new.reviewed_by := null;
      new.reviewed_at := null;
      new.rejection_reason := null;
      return new;
    end if;
    if new.status not in ('verified','rejected') then
      raise exception 'Document review cannot be reset by client' using errcode='42501';
    end if;
    if not exists (select 1 from public.registrations r join public.tournaments t on t.id=r.tournament_id where r.id=old.registration_id and t.organizer_id=auth.uid()) then
      raise exception 'Only the tournament organizer may review this document' using errcode='42501';
    end if;
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
  end if;
  return new;
end;
$$;
do $$ begin
  if not exists (select 1 from pg_catalog.pg_trigger where tgname='player_identity_documents_review_guard') then
    create trigger player_identity_documents_review_guard before update on public.player_identity_documents
      for each row execute function public.guard_identity_document_review();
  end if;
end $$;

create or replace function public.require_identity_documents_before_approval()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status='approved' and old.status is distinct from 'approved'
     and exists (select 1 from public.tournament_document_requirements q where q.tournament_id=new.tournament_id and q.required)
     and not exists (select 1 from public.players p where p.team_id=new.team_id) then
    raise exception 'Team roster is empty; required identity documents cannot be verified' using errcode='23514';
  end if;
  if new.status='approved' and old.status is distinct from 'approved' and exists (
    select 1 from public.tournament_document_requirements q
    join public.players p on p.team_id=new.team_id
    where q.tournament_id=new.tournament_id and q.required and not exists (
      select 1 from public.player_identity_documents d where d.registration_id=new.id and d.player_id=p.id and d.document_type=q.document_type and d.status='verified'
    )
  ) then
    raise exception 'Required player identity documents have not been verified' using errcode='23514';
  end if;
  return new;
end;
$$;
do $$ begin
  if not exists (select 1 from pg_catalog.pg_trigger where tgname='registrations_identity_documents_guard') then
    create trigger registrations_identity_documents_guard before update on public.registrations
      for each row execute function public.require_identity_documents_before_approval();
  end if;
end $$;
revoke all on function public.require_identity_documents_before_approval() from public, anon, authenticated;
revoke all on function public.guard_identity_document_review() from public, anon, authenticated;
revoke all on function public.stamp_identity_document_consent() from public, anon, authenticated;
grant select, insert, update, delete on public.tournament_document_requirements, public.player_identity_documents to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('player-identity-documents','player-identity-documents',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do nothing;
do $$ begin
  if exists (select 1 from storage.buckets where id='player-identity-documents' and public) then
    raise exception 'player-identity-documents bucket exists but is public; make it private before continuing';
  end if;
end $$;

-- Replace only policies owned by this migration so rerunning this file also
-- repairs an earlier version. These drops and recreates are atomic with the
-- surrounding transaction and do not delete storage objects or user data.
drop policy if exists identity_documents_read_related on storage.objects;
drop policy if exists identity_documents_manager_insert on storage.objects;
drop policy if exists identity_documents_manager_update on storage.objects;
drop policy if exists identity_documents_manager_delete on storage.objects;
drop policy if exists identity_documents_storage_guard_select on storage.objects;
drop policy if exists identity_documents_storage_guard_insert on storage.objects;
drop policy if exists identity_documents_storage_guard_update on storage.objects;
drop policy if exists identity_documents_storage_guard_delete on storage.objects;
drop policy if exists identity_documents_storage_anon_select_guard on storage.objects;
drop policy if exists identity_documents_storage_anon_insert_guard on storage.objects;
drop policy if exists identity_documents_storage_anon_update_guard on storage.objects;
drop policy if exists identity_documents_storage_anon_delete_guard on storage.objects;

create policy identity_documents_read_related on storage.objects
  for select to authenticated using (
    objects.bucket_id = 'player-identity-documents'
    and exists (
      select 1
      from public.player_identity_documents d
      join public.players p on p.id = d.player_id
      join public.registrations r on r.id = d.registration_id and r.team_id = p.team_id
      join public.tournaments t on t.id = r.tournament_id
      where d.object_path = objects.name
        and (
          ((select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
            and public.can_manage_team(p.team_id))
          or
          ((select account_type from public.profiles where id = (select auth.uid())) = 'organizer'
            and t.organizer_id = (select auth.uid()))
        )
    )
  );

create policy identity_documents_manager_insert on storage.objects
  for insert to authenticated with check (
    objects.bucket_id = 'player-identity-documents'
    and array_length(storage.foldername(objects.name), 1) >= 2
    and (select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
    and exists (
      select 1
      from public.registrations r
      join public.players p
        on p.id::text = (storage.foldername(objects.name))[2]
       and r.id::text = (storage.foldername(objects.name))[1]
      where r.team_id = p.team_id
        and public.can_manage_team(p.team_id)
        and exists (
          select 1 from public.tournament_document_requirements q
          where q.tournament_id = r.tournament_id and q.required
        )
    )
  );

create policy identity_documents_manager_update on storage.objects
  for update to authenticated using (
    objects.bucket_id = 'player-identity-documents'
    and (select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
    and exists (
      select 1
      from public.registrations r
      join public.players p
        on p.id::text = (storage.foldername(objects.name))[2]
       and r.id::text = (storage.foldername(objects.name))[1]
      where r.team_id = p.team_id and public.can_manage_team(p.team_id)
    )
  ) with check (
    objects.bucket_id = 'player-identity-documents'
    and (select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
    and exists (
      select 1
      from public.registrations r
      join public.players p
        on p.id::text = (storage.foldername(objects.name))[2]
       and r.id::text = (storage.foldername(objects.name))[1]
      where r.team_id = p.team_id and public.can_manage_team(p.team_id)
    )
  );

create policy identity_documents_manager_delete on storage.objects
  for delete to authenticated using (
    objects.bucket_id = 'player-identity-documents'
    and (select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
    and exists (
      select 1
      from public.registrations r
      join public.players p
        on p.id::text = (storage.foldername(objects.name))[2]
       and r.id::text = (storage.foldername(objects.name))[1]
      where r.team_id = p.team_id and public.can_manage_team(p.team_id)
    )
  );

-- Restrictive guards prevent any broader legacy storage policy from making
-- this private identity-document bucket publicly readable or writable.
create policy identity_documents_storage_guard_select on storage.objects
  as restrictive for select to authenticated using (
    objects.bucket_id <> 'player-identity-documents'
    or (
      (select auth.uid()) is not null
      and exists (
        select 1
        from public.player_identity_documents d
        join public.players p on p.id = d.player_id
        join public.registrations r on r.id = d.registration_id and r.team_id = p.team_id
        join public.tournaments t on t.id = r.tournament_id
        where d.object_path = objects.name
          and (
            ((select account_type from public.profiles where id = (select auth.uid())) = 'team_manager'
              and public.can_manage_team(p.team_id))
            or
            ((select account_type from public.profiles where id = (select auth.uid())) = 'organizer'
              and t.organizer_id = (select auth.uid()))
          )
      )
    )
  );

create policy identity_documents_storage_guard_insert on storage.objects
  as restrictive for insert to authenticated with check (
    objects.bucket_id <> 'player-identity-documents'
    or (
      (select auth.uid()) is not null
      and exists (
        select 1
        from public.registrations r
        join public.players p
          on p.id::text = (storage.foldername(objects.name))[2]
         and r.id::text = (storage.foldername(objects.name))[1]
        where r.team_id = p.team_id
          and public.can_manage_team(p.team_id)
          and exists (
            select 1 from public.tournament_document_requirements q
            where q.tournament_id = r.tournament_id and q.required
          )
      )
    )
  );

create policy identity_documents_storage_guard_update on storage.objects
  as restrictive for update to authenticated using (
    objects.bucket_id <> 'player-identity-documents'
    or (
      (select auth.uid()) is not null
      and exists (
        select 1
        from public.registrations r
        join public.players p
          on p.id::text = (storage.foldername(objects.name))[2]
         and r.id::text = (storage.foldername(objects.name))[1]
        where r.team_id = p.team_id and public.can_manage_team(p.team_id)
      )
    )
  ) with check (
    objects.bucket_id <> 'player-identity-documents'
    or (
      (select auth.uid()) is not null
      and exists (
        select 1
        from public.registrations r
        join public.players p
          on p.id::text = (storage.foldername(objects.name))[2]
         and r.id::text = (storage.foldername(objects.name))[1]
        where r.team_id = p.team_id and public.can_manage_team(p.team_id)
      )
    )
  );

create policy identity_documents_storage_guard_delete on storage.objects
  as restrictive for delete to authenticated using (
    objects.bucket_id <> 'player-identity-documents'
    or (
      (select auth.uid()) is not null
      and exists (
        select 1
        from public.registrations r
        join public.players p
          on p.id::text = (storage.foldername(objects.name))[2]
         and r.id::text = (storage.foldername(objects.name))[1]
        where r.team_id = p.team_id and public.can_manage_team(p.team_id)
      )
    )
  );

create policy identity_documents_storage_anon_select_guard on storage.objects
  as restrictive for select to anon using (objects.bucket_id <> 'player-identity-documents');
create policy identity_documents_storage_anon_insert_guard on storage.objects
  as restrictive for insert to anon with check (objects.bucket_id <> 'player-identity-documents');
create policy identity_documents_storage_anon_update_guard on storage.objects
  as restrictive for update to anon using (objects.bucket_id <> 'player-identity-documents')
  with check (objects.bucket_id <> 'player-identity-documents');
create policy identity_documents_storage_anon_delete_guard on storage.objects
  as restrictive for delete to anon using (objects.bucket_id <> 'player-identity-documents');

commit;
