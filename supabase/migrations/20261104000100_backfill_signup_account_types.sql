-- Restore signup-selected account types for profiles created before migration 15.
-- Idempotent and non-destructive: existing non-NULL values are never overwritten.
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
