-- Public registration is restricted to team managers.
-- Existing organizer profiles remain unchanged. No users, tables, or data are deleted.
-- Run this once in Supabase SQL Editor after the account-type migration (15).

begin;

create or replace function public.create_profile_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Never trust client-supplied user metadata to grant organizer privileges.
  insert into public.profiles (id, full_name, phone, account_type)
  values (
    new.id,
    coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
      nullif(split_part(new.email, '@', 1), ''),
      'Pengguna'
    ),
    nullif(btrim(new.raw_user_meta_data ->> 'phone'), ''),
    'team_manager'
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

create or replace function public.set_my_account_type(p_account_type text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_current_type text;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_account_type is distinct from 'team_manager' then
    raise exception 'Public accounts can only use team_manager account type'
      using errcode = '42501';
  end if;

  select p.account_type
    into v_current_type
    from public.profiles p
   where p.id = v_user_id
   for update;

  if not found then
    raise exception 'Profile not found' using errcode = 'P0002';
  end if;

  if v_current_type is null then
    update public.profiles p
       set account_type = 'team_manager'
     where p.id = v_user_id;
    v_current_type := 'team_manager';
  elsif v_current_type <> 'team_manager' then
    raise exception 'Existing account type cannot be changed'
      using errcode = '42501';
  end if;

  return v_current_type;
end;
$$;

revoke all on function public.set_my_account_type(text) from public, anon;
grant execute on function public.set_my_account_type(text) to authenticated;

commit;
