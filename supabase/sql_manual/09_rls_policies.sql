-- MATCHDAY_ID manual SQL stage: 09_rls_policies.sql
-- Run only after all preceding numbered stages succeeded.

alter table public.profiles enable row level security;
alter table public.teams enable row level security;
alter table public.team_members enable row level security;
alter table public.players enable row level security;
alter table public.tournaments enable row level security;
alter table public.registrations enable row level security;
alter table public.tournament_groups enable row level security;
alter table public.group_teams enable row level security;
alter table public.matches enable row level security;
alter table public.match_events enable row level security;
alter table public.announcements enable row level security;
alter table public.notifications enable row level security;
alter table public.result_disputes enable row level security;
alter table public.audit_logs enable row level security;

create policy profiles_read_self on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy profiles_update_self on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy teams_read_authenticated on public.teams for select to authenticated using (true);
create policy teams_insert_owner on public.teams for insert to authenticated with check (owner_id = (select auth.uid()));
create policy teams_update_manager on public.teams for update to authenticated using (public.can_manage_team(id)) with check (public.can_manage_team(id));
create policy teams_delete_owner on public.teams for delete to authenticated using (
  owner_id = (select auth.uid()) and not exists (select 1 from public.registrations r where r.team_id = teams.id)
);

create policy team_members_read_related on public.team_members for select to authenticated using (
  user_id = (select auth.uid()) or exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid()))
);
create policy team_members_owner_insert on public.team_members for insert to authenticated
  with check (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())));
create policy team_members_owner_update on public.team_members for update to authenticated
  using (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())))
  with check (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())));
create policy team_members_owner_delete on public.team_members for delete to authenticated
  using (exists (select 1 from public.teams t where t.id = team_id and t.owner_id = (select auth.uid())));

create policy players_read_related on public.players for select to authenticated using (
  public.can_manage_team(team_id)
  or exists (select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id
    where r.team_id = players.team_id and r.status = 'approved' and t.organizer_id = (select auth.uid()))
);
create policy players_manager_insert on public.players for insert to authenticated
  with check (public.can_manage_team(team_id));
create policy players_manager_update on public.players for update to authenticated
  using (public.can_manage_team(team_id))
  with check (public.can_manage_team(team_id));
create policy players_manager_delete on public.players for delete to authenticated
  using (public.can_manage_team(team_id));

create policy tournaments_read_visible on public.tournaments for select to authenticated using (
  organizer_id = (select auth.uid()) or status in ('published','registration_open','registration_closed','ongoing','completed')
);
create policy tournaments_insert_organizer on public.tournaments for insert to authenticated with check (organizer_id = (select auth.uid()));
create policy tournaments_update_organizer on public.tournaments for update to authenticated using (organizer_id = (select auth.uid())) with check (organizer_id = (select auth.uid()));
create policy tournaments_delete_organizer on public.tournaments for delete to authenticated using (
  organizer_id = (select auth.uid()) and status in ('draft','cancelled')
  and not exists (select 1 from public.registrations r where r.tournament_id = tournaments.id)
  and not exists (select 1 from public.matches m where m.tournament_id = tournaments.id)
);

create policy registrations_read_related on public.registrations for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
  or public.can_manage_team(team_id)
);
create policy registrations_manager_insert on public.registrations for insert to authenticated with check (
  registered_by = (select auth.uid()) and status = 'pending'
  and public.can_manage_team(team_id)
);
create policy registrations_organizer_update on public.registrations for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy registrations_manager_cancel on public.registrations for update to authenticated
  using (public.can_manage_team(team_id) and status in ('pending','approved'))
  with check (public.can_manage_team(team_id) and status = 'cancelled');

create policy tournament_groups_read_visible on public.tournament_groups for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy tournament_groups_organizer_insert on public.tournament_groups for insert to authenticated
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy tournament_groups_organizer_update on public.tournament_groups for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy tournament_groups_organizer_delete on public.tournament_groups for delete to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = tournament_groups.id));

create policy group_teams_read_visible on public.group_teams for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy group_teams_organizer_insert on public.group_teams for insert to authenticated
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy group_teams_organizer_update on public.group_teams for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = group_teams.group_id and group_teams.team_id in (m.home_team_id,m.away_team_id)))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = group_teams.group_id and group_teams.team_id in (m.home_team_id,m.away_team_id)));
create policy group_teams_organizer_delete on public.group_teams for delete to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
    and not exists (select 1 from public.matches m where m.group_id = group_teams.group_id and group_teams.team_id in (m.home_team_id,m.away_team_id)));

create policy matches_read_related on public.matches for select to authenticated using (
  exists (select 1 from public.tournaments t where t.id = tournament_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy matches_organizer_insert on public.matches for insert to authenticated with check (
  exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
);
create policy matches_organizer_update on public.matches for update to authenticated
  using (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy matches_organizer_delete on public.matches for delete to authenticated using (
  status = 'scheduled'
  and not exists (select 1 from public.match_events e where e.match_id = matches.id)
  and not exists (select 1 from public.result_disputes d where d.match_id = matches.id)
  and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid()))
);

create policy match_events_read_related on public.match_events for select to authenticated using (
  exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
    where m.id = match_id and (t.organizer_id = (select auth.uid()) or t.status in ('published','registration_open','registration_closed','ongoing','completed')))
);
create policy match_events_organizer_insert on public.match_events for insert to authenticated
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));
create policy match_events_organizer_update on public.match_events for update to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));
create policy match_events_organizer_delete on public.match_events for delete to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));

create policy announcements_read_related on public.announcements for select to authenticated using (
  organizer_id = (select auth.uid()) or exists (select 1 from public.registrations r join public.teams tm on tm.id = r.team_id
    where r.tournament_id = announcements.tournament_id and r.status = 'approved' and public.can_manage_team(tm.id))
);
create policy announcements_organizer_insert on public.announcements for insert to authenticated
  with check (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy announcements_organizer_update on public.announcements for update to authenticated
  using (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())))
  with check (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));
create policy announcements_organizer_delete on public.announcements for delete to authenticated
  using (organizer_id = (select auth.uid()) and exists (select 1 from public.tournaments t where t.id = tournament_id and t.organizer_id = (select auth.uid())));

create policy notifications_read_own on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy notifications_update_own on public.notifications for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy disputes_read_submitter_or_organizer on public.result_disputes for select to authenticated using (
  submitted_by = (select auth.uid()) or exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
    where m.id = match_id and t.organizer_id = (select auth.uid()))
);
create policy disputes_submit_own on public.result_disputes for insert to authenticated with check (
  submitted_by = (select auth.uid()) and status = 'pending'
);
create policy disputes_organizer_update on public.result_disputes for update to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())))
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = match_id and t.organizer_id = (select auth.uid())));

-- Restrictive guard for accounts that both organize the tournament and manage a participant team.
create policy disputes_no_self_resolution_guard on public.result_disputes as restrictive for update to authenticated
  using (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
    where m.id = result_disputes.match_id and t.organizer_id = (select auth.uid())
      and result_disputes.submitted_by <> (select auth.uid())))
  with check (exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id
    where m.id = result_disputes.match_id and t.organizer_id = (select auth.uid())
      and result_disputes.submitted_by <> (select auth.uid())));

create policy audit_logs_read_related on public.audit_logs for select to authenticated using (
  user_id = (select auth.uid()) or
  (table_name = 'teams' and public.can_manage_team(record_id)) or
  (table_name = 'team_members' and (public.can_manage_team((coalesce(new_data, old_data) ->> 'team_id')::uuid))) or
  (table_name = 'players' and exists (select 1 from public.players p where p.id = record_id and public.can_manage_team(p.team_id))) or
  (table_name = 'tournaments' and exists (select 1 from public.tournaments t where t.id = record_id and t.organizer_id = (select auth.uid()))) or
  (table_name = 'registrations' and exists (select 1 from public.registrations r join public.tournaments t on t.id = r.tournament_id where r.id = record_id and t.organizer_id = (select auth.uid()))) or
  (table_name = 'matches' and exists (select 1 from public.matches m join public.tournaments t on t.id = m.tournament_id where m.id = record_id and t.organizer_id = (select auth.uid()))) or
  (table_name = 'announcements' and exists (select 1 from public.announcements a where a.id = record_id and a.organizer_id = (select auth.uid()))) or
  (table_name = 'result_disputes' and exists (select 1 from public.result_disputes d join public.matches m on m.id = d.match_id join public.tournaments t on t.id = m.tournament_id where d.id = record_id and t.organizer_id = (select auth.uid())))
);

-- Remove direct write privileges for audit records; audit rows are created only by the trigger.
revoke all on public.audit_logs from public, anon, authenticated;

-- These SECURITY DEFINER routines are trigger-only; clients must not call them directly.
revoke all on function public.create_profile_for_auth_user() from public, anon, authenticated;
revoke all on function public.check_registration_capacity() from public, anon, authenticated;
revoke all on function public.check_group_team_approved_registration() from public, anon, authenticated;
revoke all on function public.guard_group_team_fixture_history() from public, anon, authenticated;
revoke all on function public.check_match_approved_teams() from public, anon, authenticated;
revoke all on function public.write_audit_log() from public, anon, authenticated;

grant usage on schema public to authenticated;
grant select, insert, update, delete on
  public.profiles, public.teams, public.team_members, public.players, public.tournaments,
  public.registrations, public.tournament_groups, public.group_teams, public.matches,
  public.match_events, public.announcements, public.notifications, public.result_disputes
  to authenticated;
grant select on public.audit_logs to authenticated;
grant select on public.tournament_standings to authenticated;
grant usage on type public.team_member_role, public.competition_format, public.tournament_status,
  public.registration_status, public.match_status, public.match_event_type, public.dispute_status to authenticated;
revoke all on function public.get_tournament_standings(uuid) from public, anon;
grant execute on function public.get_tournament_standings(uuid) to authenticated;
revoke all on function public.can_manage_team(uuid) from public, anon;
grant execute on function public.can_manage_team(uuid) to authenticated;
