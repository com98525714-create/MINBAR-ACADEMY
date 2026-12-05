-- MINBAR ACADEMY | Update 008: Random unique 6-digit student codes
-- Run ONCE after the existing updates. Do not rerun 001-007.
-- Existing student codes are replaced with 6-digit numeric codes.

begin;

-- Generate a unique six-digit code. Advisory lock prevents concurrent generators
-- from selecting the same currently-unused value.
create or replace function public.generate_unique_student_code()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  candidate text;
begin
  perform pg_advisory_xact_lock(741926583);
  loop
    candidate := (100000 + floor(random() * 900000)::integer)::text;
    exit when not exists (
      select 1 from public.profiles p where p.student_code = candidate
    );
  end loop;
  return candidate;
end;
$$;

revoke all on function public.generate_unique_student_code() from public;

-- Replace the old MIN-YY-... values for every existing student.
do $$
declare
  r record;
begin
  for r in
    select p.id
    from public.profiles p
    where p.role = 'student'
    order by p.created_at, p.id
  loop
    update public.profiles
    set student_code = public.generate_unique_student_code()
    where id = r.id;
  end loop;
end;
$$;

-- Keep the existing unique index and add a format constraint.
alter table public.profiles
  drop constraint if exists profiles_student_code_six_digits;
alter table public.profiles
  add constraint profiles_student_code_six_digits
  check (student_code is null or student_code ~ '^[0-9]{6}$');

-- New student accounts automatically receive a unique numeric code.
create or replace function public.assign_student_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.role = 'student' and
     (new.student_code is null or new.student_code !~ '^[0-9]{6}$') then
    new.student_code := public.generate_unique_student_code();
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_assign_student_code on public.profiles;
create trigger profiles_assign_student_code
before insert or update of role, student_code on public.profiles
for each row execute function public.assign_student_code();

comment on column public.profiles.student_code is
  'Unique permanent six-digit numeric student code used on the student card and QR.';

commit;

-- Verify: all student codes should be six digits and unique.
select
  count(*) as total_students,
  count(student_code) as students_with_codes,
  count(distinct student_code) as unique_codes,
  count(*) filter (where student_code !~ '^[0-9]{6}$') as invalid_codes
from public.profiles
where role = 'student';
