-- Additive formation storage. Player ownership is enforced by composite FKs;
-- writes replace the lineup in one transaction through save_team_formation.
begin;
create table if not exists public.team_formations (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 80),
  formation_code text not null check (formation_code in ('4-3-3','4-4-2','4-2-3-1','3-5-2')),
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, team_id)
);
create index if not exists team_formations_team_idx on public.team_formations(team_id, updated_at desc);
do $$ begin
  if not exists (select 1 from pg_trigger where tgrelid = 'public.team_formations'::regclass
      and tgname = 'team_formations_set_updated_at' and not tgisinternal) then
    create trigger team_formations_set_updated_at before update on public.team_formations
      for each row execute function public.set_updated_at();
  end if;
end $$;

create table if not exists public.team_formation_players (
  id uuid primary key default gen_random_uuid(),
  formation_id uuid not null,
  team_id uuid not null,
  player_id uuid not null,
  slot_code text not null check (length(btrim(slot_code)) between 1 and 24),
  x numeric(5,2) not null check (x between 0 and 100),
  y numeric(5,2) not null check (y between 0 and 100),
  created_at timestamptz not null default now(),
  foreign key (formation_id, team_id) references public.team_formations(id, team_id) on delete cascade,
  foreign key (player_id, team_id) references public.players(id, team_id) on delete cascade,
  unique (formation_id, player_id),
  unique (formation_id, slot_code)
);
create index if not exists team_formation_players_team_idx on public.team_formation_players(team_id);
alter table public.team_formations enable row level security;
alter table public.team_formation_players enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where schemaname = 'public'
      and tablename = 'team_formations' and policyname = 'team_formations_manager_access') then
    create policy team_formations_manager_access on public.team_formations to authenticated
      using (public.can_manage_team(team_id)) with check (public.can_manage_team(team_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'public'
      and tablename = 'team_formation_players' and policyname = 'team_formation_players_manager_access') then
    create policy team_formation_players_manager_access on public.team_formation_players to authenticated
      using (public.can_manage_team(team_id)) with check (public.can_manage_team(team_id));
  end if;
end $$;

create or replace function public.save_team_formation(
  p_team_id uuid, p_name text, p_formation_code text, p_players jsonb, p_formation_id uuid default null
) returns uuid language plpgsql security invoker set search_path = '' as $$
declare v_id uuid := coalesce(p_formation_id, gen_random_uuid());
begin
  if not public.can_manage_team(p_team_id) then
    raise exception 'Not authorized to manage this team' using errcode = '42501';
  end if;
  if nullif(btrim(p_name), '') is null or length(btrim(p_name)) > 80 then
    raise exception 'Nama susunan wajib diisi (maksimal 80 karakter)';
  end if;
  if p_formation_code not in ('4-3-3','4-4-2','4-2-3-1','3-5-2') then
    raise exception 'Formasi tidak dikenal';
  end if;
  if jsonb_typeof(p_players) <> 'array' then raise exception 'Daftar pemain tidak valid'; end if;
  if jsonb_array_length(p_players) <> 11 then raise exception 'Susunan harus berisi tepat 11 pemain'; end if;
  if exists (
    select 1 from jsonb_to_recordset(p_players) as p(player_id uuid, slot_code text, x numeric, y numeric)
    group by p.player_id having count(*) > 1
  ) or exists (
    select 1 from jsonb_to_recordset(p_players) as p(player_id uuid, slot_code text, x numeric, y numeric)
    group by p.slot_code having count(*) > 1
  ) then raise exception 'Pemain atau slot tidak boleh berulang'; end if;
  if exists (
    select 1 from jsonb_to_recordset(p_players) as p(player_id uuid, slot_code text, x numeric, y numeric)
    left join public.players pl on pl.id = p.player_id and pl.team_id = p_team_id
    where pl.id is null or p.x not between 0 and 100 or p.y not between 0 and 100
      or nullif(btrim(p.slot_code), '') is null
  ) then raise exception 'Pemain atau posisi tidak valid untuk tim ini'; end if;

  if p_formation_id is null then
    insert into public.team_formations(id, team_id, name, formation_code, created_by)
    values (v_id, p_team_id, btrim(p_name), p_formation_code, auth.uid());
  else
    update public.team_formations set name = btrim(p_name), formation_code = p_formation_code, updated_at = now()
    where id = p_formation_id and team_id = p_team_id;
    if not found then raise exception 'Susunan tidak ditemukan'; end if;
    delete from public.team_formation_players where formation_id = p_formation_id and team_id = p_team_id;
  end if;
  insert into public.team_formation_players(formation_id, team_id, player_id, slot_code, x, y)
  select v_id, p_team_id, p.player_id, p.slot_code, p.x, p.y
  from jsonb_to_recordset(p_players) as p(player_id uuid, slot_code text, x numeric, y numeric);
  return v_id;
end;
$$;

create or replace function public.delete_team_formation(p_formation_id uuid)
returns void language plpgsql security invoker set search_path = '' as $$
begin
  delete from public.team_formations f where f.id = p_formation_id and public.can_manage_team(f.team_id);
  if not found then raise exception 'Susunan tidak ditemukan atau akses ditolak' using errcode = '42501'; end if;
end;
$$;
revoke all on function public.save_team_formation(uuid,text,text,jsonb,uuid) from public, anon;
revoke all on function public.delete_team_formation(uuid) from public, anon;
grant execute on function public.save_team_formation(uuid,text,text,jsonb,uuid) to authenticated;
grant execute on function public.delete_team_formation(uuid) to authenticated;
grant select, insert, update, delete on public.team_formations, public.team_formation_players to authenticated;
commit;
