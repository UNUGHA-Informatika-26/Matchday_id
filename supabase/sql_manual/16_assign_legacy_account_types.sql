-- Read-only list after running 18_backfill_signup_account_types.sql.
-- Remaining accounts have no valid role in their original signup metadata;
-- confirm those with each account owner before they choose once in the app.
select p.id, u.email, p.full_name, p.created_at
from public.profiles p
join auth.users u on u.id = p.id
where p.account_type is null
order by p.created_at;
