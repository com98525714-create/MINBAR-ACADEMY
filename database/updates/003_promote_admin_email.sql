-- MINBAR ACADEMY | Update 003: Promote the specified account to teacher/admin
-- Prerequisite: create and confirm this account through the normal registration flow first.
-- Run this file in Supabase SQL Editor using the project owner account.
-- This does not create a login or change the account password.

do $$
declare
  v_user_id uuid;
begin
  select id into v_user_id
  from auth.users
  where lower(email) = lower('com98525714@gmail.com')
  limit 1;

  if v_user_id is null then
    raise exception 'No Supabase Auth account found for com98525714@gmail.com. Register this email first, then run this update again.';
  end if;

  update public.profiles
  set role = 'teacher', updated_at = now()
  where id = v_user_id;

  if not found then
    raise exception 'Auth account exists, but its profile row is missing. Check the on_auth_user_created trigger before retrying.';
  end if;
end;
$$;

-- Verify the result:
select u.email, p.role
from auth.users u
join public.profiles p on p.id = u.id
where lower(u.email) = lower('com98525714@gmail.com');
