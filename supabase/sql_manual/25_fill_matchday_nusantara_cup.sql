-- Populate the existing MatchDay tournament rows for a complete presentation.
-- This updates only the previous placeholder tournament and its 16 marked
-- placeholder teams. It creates no Auth users, managers, identity numbers,
-- identity documents, or Storage objects. Player names below are invented
-- display names, as requested; they are not verified real-world rosters.
-- No rows are deleted. Run once in Supabase SQL Editor; reruns update scores
-- and keep existing announcement text if that announcement already exists.

begin;

do $$
declare
  v_tournament_id uuid;
  v_organizer_id uuid;
  v_tournament_count integer;
  v_registration_count integer;
  v_match_count integer;
  v_team_id uuid;
  v_team_ids uuid[] := array[]::uuid[];
  v_old_team_names text[] := array[
    'DEMO · Garuda Muda FC',
    'DEMO · Nusantara United',
    'DEMO · Bintang Selatan',
    'DEMO · Rajawali City',
    'DEMO · Pesisir Athletic',
    'DEMO · Tunas Harapan',
    'DEMO · Laskar Merapi',
    'DEMO · Cakra Mandala',
    'DEMO · Mutiara Timur',
    'DEMO · Putra Samudra',
    'DEMO · Elang Perkasa',
    'DEMO · Persada Muda',
    'DEMO · Satria Kencana',
    'DEMO · Bhakti Arena',
    'DEMO · Kota Purnama',
    'DEMO · Borneo Eleven'
  ];
  v_club_names text[] := array[
    'Persib Bandung',
    'Persija Jakarta',
    'Arema FC',
    'Persebaya Surabaya',
    'Bali United FC',
    'Bhayangkara Lampung FC',
    'Borneo FC Samarinda',
    'Dewa United Banten FC',
    'Madura United FC',
    'Garudayaksa FC',
    'Isenmulang Kalteng FC',
    'Java United FC',
    'Persijap Jepara',
    'Persik Kediri',
    'PERSITA',
    'PSM Makassar'
  ];
  v_first_names text[] := array[
    'Raka', 'Bagas', 'Dimas', 'Fajar', 'Galang', 'Rizky',
    'Ilham', 'Reza', 'Yoga', 'Naufal', 'Bayu'
  ];
  v_last_names text[] := array[
    'Pratama', 'Nugraha', 'Saputra', 'Wibowo', 'Ramadhan', 'Firmansyah',
    'Setiawan', 'Kurniawan', 'Mahendra', 'Purnama', 'Hidayat', 'Maulana',
    'Santoso', 'Akbar', 'Pamungkas', 'Syahputra'
  ];
  i integer;
  v_fixture record;
  v_updated integer;
begin
  select count(*)::integer
    into v_tournament_count
    from public.tournaments
   where name in (
     '[DEMO] MatchDay Community Cup',
     'MatchDay Nusantara Cup 2026'
   );
  if v_tournament_count <> 1 then
    raise exception 'Expected exactly one existing MatchDay Cup placeholder, found %. No rows were changed.', v_tournament_count;
  end if;

  select t.id, t.organizer_id
    into v_tournament_id, v_organizer_id
    from public.tournaments t
   where t.name in (
     '[DEMO] MatchDay Community Cup',
     'MatchDay Nusantara Cup 2026'
   )
   for update;

  if not exists (
    select 1 from public.profiles p
     where p.id = v_organizer_id and p.account_type = 'organizer'
  ) then
    raise exception 'The tournament owner is not an organizer profile. No rows were changed.';
  end if;

  select count(*)::integer into v_registration_count
    from public.registrations r
   where r.tournament_id = v_tournament_id and r.status = 'approved';
  select count(*)::integer into v_match_count
    from public.matches m where m.tournament_id = v_tournament_id;
  if v_registration_count <> 16 or v_match_count <> 15 then
    raise exception 'Expected the existing 16-team, 15-match tournament structure (found % approved registrations and % matches). No rows were changed.', v_registration_count, v_match_count;
  end if;

  for i in 1..16 loop
    select tm.id into v_team_id
      from public.teams tm
     where tm.owner_id = v_organizer_id
       and tm.name in (v_old_team_names[i], v_club_names[i]);
    if v_team_id is null then
      raise exception 'Could not safely identify team slot % for update. No rows were changed.', i;
    end if;
    if not exists (
      select 1 from public.registrations r
       where r.tournament_id = v_tournament_id
         and r.team_id = v_team_id and r.status = 'approved'
    ) then
      raise exception 'Team slot % is not an approved participant. No rows were changed.', i;
    end if;
    v_team_ids := array_append(v_team_ids, v_team_id);
  end loop;

  if exists (
    select 1 from public.registrations r
    join public.teams tm on tm.id = r.team_id
    where r.tournament_id = v_tournament_id
      and tm.id <> all(v_team_ids)
  ) then
    raise exception 'The tournament contains a team outside the 16 managed slots. No rows were changed.';
  end if;

  update public.tournaments
     set name = 'MatchDay Nusantara Cup 2026',
         description = 'Turnamen sepak bola antarklub dengan sistem gugur. Pertandingan dan hasil tersimpan pada halaman kompetisi.',
         location = 'Stadion Utama Nusantara',
         start_date = date '2026-11-07',
         end_date = date '2026-11-08',
         registration_deadline = timestamptz '2026-11-05 23:59:00+07',
         registration_fee = 0,
         max_teams = 16,
         competition_format = 'knockout',
         status = 'ongoing'
   where id = v_tournament_id;

  for i in 1..16 loop
    update public.teams
       set name = v_club_names[i],
           description = 'Klub peserta MatchDay Nusantara Cup 2026.',
           city = case i
             when 1 then 'Bandung'
             when 2 then 'Jakarta'
             when 3 then 'Malang'
             when 4 then 'Surabaya'
             when 5 then 'Gianyar'
             when 6 then 'Bandar Lampung'
             when 7 then 'Samarinda'
             when 8 then 'Tangerang'
             when 9 then 'Pamekasan'
             when 10 then 'Cibinong'
             when 11 then 'Palangka Raya'
             when 12 then 'Semarang'
             when 13 then 'Jepara'
             when 14 then 'Kediri'
             when 15 then 'Tangerang'
             else 'Parepare'
           end
     where id = v_team_ids[i]
       and (name is distinct from v_club_names[i]
         or description is distinct from 'Klub peserta MatchDay Nusantara Cup 2026.'
         or city is distinct from case i
         when 1 then 'Bandung' when 2 then 'Jakarta' when 3 then 'Malang'
         when 4 then 'Surabaya' when 5 then 'Gianyar' when 6 then 'Bandar Lampung'
         when 7 then 'Samarinda' when 8 then 'Tangerang' when 9 then 'Pamekasan'
         when 10 then 'Cibinong' when 11 then 'Palangka Raya' when 12 then 'Semarang'
         when 13 then 'Jepara' when 14 then 'Kediri' when 15 then 'Tangerang'
         else 'Parepare' end);

    update public.players p
       set name = format(
         '%s %s',
         v_first_names[((p.jersey_number - 1) % array_length(v_first_names, 1)) + 1],
         v_last_names[i]
       )
     where p.team_id = v_team_ids[i]
       and p.jersey_number between 1 and 11
       and p.name like 'Pemain Demo %';

    if (select count(*) from public.players p where p.team_id = v_team_ids[i]) <> 11 then
      raise exception 'Expected 11 roster players for %; no transaction changes will be committed.', v_club_names[i];
    end if;
  end loop;

  for v_fixture in
    select * from (values
      ('Babak 16 Besar',  1,16,2,0, timestamptz '2026-11-07 09:00:00+07', 'Stadion Gelora Bandung Lautan Api'),
      ('Babak 16 Besar',  8, 9,0,1, timestamptz '2026-11-07 09:00:00+07', 'Jakarta International Stadium'),
      ('Babak 16 Besar',  5,12,2,1, timestamptz '2026-11-07 13:00:00+07', 'Stadion Kapten I Wayan Dipta'),
      ('Babak 16 Besar',  4,13,1,0, timestamptz '2026-11-07 13:00:00+07', 'Stadion Gelora Bung Tomo'),
      ('Babak 16 Besar',  3,14,2,0, timestamptz '2026-11-07 16:00:00+07', 'Stadion Kanjuruhan'),
      ('Babak 16 Besar',  6,11,1,0, timestamptz '2026-11-07 16:00:00+07', 'Stadion Sumpah Pemuda'),
      ('Babak 16 Besar',  7,10,2,1, timestamptz '2026-11-08 09:00:00+07', 'Stadion Segiri'),
      ('Babak 16 Besar',  2,15,3,0, timestamptz '2026-11-08 09:00:00+07', 'Jakarta International Stadium'),
      ('Perempat Final',  1, 9,2,1, timestamptz '2026-11-08 13:00:00+07', 'Stadion Gelora Bandung Lautan Api'),
      ('Perempat Final',  5, 4,0,1, timestamptz '2026-11-08 13:00:00+07', 'Stadion Gelora Bung Tomo'),
      ('Perempat Final',  3, 6,1,0, timestamptz '2026-11-08 16:00:00+07', 'Stadion Kanjuruhan'),
      ('Perempat Final',  7, 2,0,2, timestamptz '2026-11-08 16:00:00+07', 'Jakarta International Stadium'),
      ('Semifinal',        1, 4,2,1, timestamptz '2026-11-08 19:00:00+07', 'Stadion Gelora Bandung Lautan Api'),
      ('Semifinal',        3, 2,1,0, timestamptz '2026-11-08 19:00:00+07', 'Jakarta International Stadium'),
      ('Final',             1, 3,2,1, timestamptz '2026-11-08 21:00:00+07', 'Stadion Utama Nusantara')
    ) as f(round_name, home_slot, away_slot, home_score, away_score, match_date, location)
  loop
    update public.matches m
       set home_score = v_fixture.home_score,
           away_score = v_fixture.away_score,
           match_date = v_fixture.match_date,
           location = v_fixture.location,
           status = 'completed'
     where m.tournament_id = v_tournament_id
       and m.group_id is null
       and m.round_name = v_fixture.round_name
       and m.home_team_id = v_team_ids[v_fixture.home_slot]
       and m.away_team_id = v_team_ids[v_fixture.away_slot];
    get diagnostics v_updated = row_count;
    if v_updated <> 1 then
      raise exception 'Could not update exactly one fixture: % vs %. The transaction will roll back.',
        v_club_names[v_fixture.home_slot], v_club_names[v_fixture.away_slot];
    end if;
  end loop;

  update public.tournaments
     set status = 'completed'
   where id = v_tournament_id;

  if not exists (
    select 1 from public.announcements a
     where a.tournament_id = v_tournament_id
       and a.title = 'Juara MatchDay Nusantara Cup 2026'
  ) then
    insert into public.announcements (
      tournament_id, organizer_id, title, content
    ) values (
      v_tournament_id,
      v_organizer_id,
      'Juara MatchDay Nusantara Cup 2026',
      'Persib Bandung menjadi juara setelah mengalahkan Arema FC dengan skor 2–1 pada partai final. Terima kasih kepada seluruh klub yang telah bertanding.'
    );
  end if;

  -- Announcement text is public for published/active/completed tournaments,
  -- while draft/cancelled announcements and write access remain restricted.
  if not exists (
    select 1 from pg_catalog.pg_policies p
     where p.schemaname = 'public'
       and p.tablename = 'announcements'
       and p.policyname = 'announcements_read_published_tournament'
  ) then
    execute $policy$
      create policy announcements_read_published_tournament
        on public.announcements
        for select to authenticated
        using (exists (
          select 1 from public.tournaments t
           where t.id = announcements.tournament_id
             and t.status in (
               'published', 'registration_open', 'registration_closed',
               'ongoing', 'completed'
             )
        ))
    $policy$;
  end if;

  raise notice 'MatchDay Nusantara Cup 2026 updated: 16 clubs, 176 roster names, 15 completed fixtures, and one championship announcement.';
end;
$$;

commit;
