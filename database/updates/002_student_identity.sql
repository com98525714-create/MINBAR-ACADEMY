-- MINBAR ACADEMY | Update 002: Student ID and QR identity
-- Run this NEW file only after 001_initial_schema.sql. Do not rerun 001.
create sequence if not exists public.student_code_seq start 1;
alter table public.profiles add column if not exists student_code text;

create or replace function public.assign_student_code()
returns trigger language plpgsql security definer set search_path = '' as $$
declare n bigint;
begin
  if new.role = 'student' and (new.student_code is null or btrim(new.student_code) = '') then
    n := nextval('public.student_code_seq');
    new.student_code := 'MIN-' || to_char(now() at time zone 'utc','YY') || '-' || lpad(n::text,6,'0');
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_assign_student_code on public.profiles;
create trigger profiles_assign_student_code before insert or update of role on public.profiles
for each row execute function public.assign_student_code();

-- Backfill students created before this update.
with missing as (
  select id, row_number() over(order by created_at,id) as rn
  from public.profiles where role='student' and (student_code is null or btrim(student_code)='')
), base as (select coalesce(max(nextval('public.student_code_seq')),0) as unused from generate_series(1,0))
update public.profiles p
set student_code = 'MIN-' || to_char(now() at time zone 'utc','YY') || '-' || lpad(nextval('public.student_code_seq')::text,6,'0')
where p.id in (select id from missing);

create unique index if not exists profiles_student_code_unique
on public.profiles(student_code) where student_code is not null;

-- Students may read their own profile; teachers retain access through existing teacher policy.
-- Keep student_code immutable for students: profile update policy must not permit role/code changes.
create or replace function public.protect_profile_identity()
returns trigger language plpgsql set search_path = '' as $$
begin
  if auth.uid() = old.id and not public.is_teacher() then
    new.role := old.role;
    new.student_code := old.student_code;
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_protect_identity on public.profiles;
create trigger profiles_protect_identity before update on public.profiles
for each row execute function public.protect_profile_identity();

comment on column public.profiles.student_code is 'Unique permanent student identity code shown on the student card and QR.';
