-- MATCHDAY_ID manual SQL stage: 02_profiles_and_auth.sql
-- Run only after all preceding numbered stages succeeded.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (length(btrim(full_name)) > 0),
  username text,
  phone text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists profiles_username_lower_uidx
  on public.profiles (lower(username)) where username is not null;

create function public.create_profile_for_auth_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), nullif(split_part(new.email, '@', 1), ''), 'Pengguna')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;
create or replace trigger on_auth_user_created_profile
  after insert on auth.users for each row execute function public.create_profile_for_auth_user();

-- Backfill Auth users created before this schema was installed without replacing profiles.
insert into public.profiles (id, full_name)
select u.id,
       coalesce(nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
                nullif(split_part(u.email, '@', 1), ''), 'Pengguna')
from auth.users u
on conflict (id) do nothing;
