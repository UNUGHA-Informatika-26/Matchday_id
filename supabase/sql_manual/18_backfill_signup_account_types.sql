-- Restore the account type already selected during signup for legacy profiles.
-- Safe to rerun: only NULL account types with an exact allowed Auth metadata
-- value are updated. No account with an assigned type is changed.
begin;

do $$
begin
  if to_regclass('public.profiles') is null then
    raise exception 'Run the base profile schema before this account type backfill';
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'account_type'
  ) then
    raise exception 'Run migration 15 before this account type backfill';
  end if;
end;
$$;

update public.profiles as p
   set account_type = u.raw_user_meta_data ->> 'account_type'
  from auth.users as u
 where u.id = p.id
   and p.account_type is null
   and u.raw_user_meta_data ->> 'account_type' in ('organizer', 'team_manager');

commit;
