-- Let an organizer inspect the roster attached to a registration without
-- granting general access to unapproved teams' player records.
begin;

create or replace function public.get_registration_roster(p_registration_id uuid)
returns table (
  player_id uuid,
  player_name text,
  jersey_number smallint,
  player_position text,
  photo_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.name, p.jersey_number, p.position, p.photo_url
  from public.registrations r
  join public.tournaments t on t.id = r.tournament_id
  join public.players p on p.team_id = r.team_id
  where r.id = p_registration_id
    and t.organizer_id = (select auth.uid())
  order by p.jersey_number nulls last, p.name;
$$;

revoke all on function public.get_registration_roster(uuid) from public, anon;
grant execute on function public.get_registration_roster(uuid) to authenticated;

commit;
