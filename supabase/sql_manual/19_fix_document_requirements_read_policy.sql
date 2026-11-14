-- MATCHDAY_ID additive repair: scope document requirements to the same tournament.
-- Safe for existing populated databases: changes one RLS policy only; no table or row data is altered.
-- Run in Supabase SQL Editor after confirming tournament_document_requirements exists
-- and the account-type migration (stage 15) has already been applied.

begin;

drop policy if exists document_requirements_read_related
  on public.tournament_document_requirements;

create policy document_requirements_read_related
  on public.tournament_document_requirements
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.tournaments t
      where t.id = tournament_document_requirements.tournament_id
        and t.organizer_id = (select auth.uid())
    )
    or exists (
      select 1
      from public.registrations r
      join public.teams tm on tm.id = r.team_id
      where r.tournament_id = tournament_document_requirements.tournament_id
        and public.can_manage_team(tm.id)
    )
  );

commit;
