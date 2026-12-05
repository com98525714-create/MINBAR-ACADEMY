-- MINBAR ACADEMY | Update 006: Staff roles for enum-based profiles.role
-- This replaces the broken 005 migration. Do not rerun 001-005.
--
-- IMPORTANT: Run this file in TWO EXECUTIONS:
-- 1) Select and run ONLY SECTION A. Wait for success (this commits the enum values).
-- 2) Then select and run ONLY SECTION B.
-- PostgreSQL does not allow newly-added enum values to be used before commit.

-- =========================
-- SECTION A - RUN FIRST
-- =========================
alter type public.user_role add value if not exists 'admin';
alter type public.user_role add value if not exists 'assistant';

-- =========================
-- SECTION B - RUN SECOND, AFTER SECTION A SUCCEEDS
-- =========================

-- Staff roles can use the existing admin-side RLS policies.
create or replace function public.is_teacher()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.role in (
        'teacher'::public.user_role,
        'admin'::public.user_role,
        'assistant'::public.user_role
      )
  );
$$;

-- Protect role changes: only the primary teacher can assign/revoke staff.
create or replace function public.guard_staff_role_changes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_role public.user_role;
begin
  if new.role is distinct from old.role then
    select p.role into actor_role
    from public.profiles p
    where p.id = (select auth.uid());

    if actor_role is distinct from 'teacher'::public.user_role then
      raise exception 'Only the primary teacher can change staff roles.';
    end if;

    if old.role = 'teacher'::public.user_role
       and new.role <> 'teacher'::public.user_role then
      raise exception 'The primary teacher role cannot be removed.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_guard_staff_roles on public.profiles;
create trigger profiles_guard_staff_roles
before update of role on public.profiles
for each row execute function public.guard_staff_role_changes();

-- Assign/revoke staff access by an already registered email.
create or replace function public.set_staff_role(p_email text, p_role text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_id uuid;
  normalized_role text;
begin
  if not exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'teacher'::public.user_role
  ) then
    raise exception 'Only the primary teacher can manage staff accounts.';
  end if;

  normalized_role := lower(trim(coalesce(p_role, '')));
  if lower(trim(coalesce(p_email, ''))) = '' then
    raise exception 'Email is required.';
  end if;

  if normalized_role not in ('assistant','admin','student') then
    raise exception 'Allowed roles are assistant, admin, or student.';
  end if;

  select u.id into target_id
  from auth.users u
  where lower(u.email) = lower(trim(p_email))
  limit 1;

  if target_id is null then
    raise exception 'No registered account found for this email.';
  end if;

  if target_id = (select auth.uid()) then
    raise exception 'You cannot change your own primary teacher role.';
  end if;

  update public.profiles
  set role = normalized_role::public.user_role,
      updated_at = now()
  where id = target_id;

  if not found then
    raise exception 'The account profile was not found.';
  end if;
end;
$$;

revoke all on function public.set_staff_role(text,text) from public;
grant execute on function public.set_staff_role(text,text) to authenticated;

-- List staff emails for the primary teacher only.
create or replace function public.list_staff_accounts()
returns table(email text, full_name text, role text)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'teacher'::public.user_role
  ) then
    raise exception 'Only the primary teacher can view staff accounts.';
  end if;

  return query
    select u.email::text, p.full_name::text, p.role::text
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.role in (
      'teacher'::public.user_role,
      'admin'::public.user_role,
      'assistant'::public.user_role
    )
    order by case p.role
      when 'teacher'::public.user_role then 0
      when 'admin'::public.user_role then 1
      else 2
    end, u.email;
end;
$$;

revoke all on function public.list_staff_accounts() from public;
grant execute on function public.list_staff_accounts() to authenticated;

comment on function public.set_staff_role(text,text) is
  'Primary teacher only: assign assistant/admin role to an existing account or return it to student.';
