-- MINBAR ACADEMY | Initial schema
-- Run once in Supabase SQL Editor.
-- SECURITY: never expose the service_role key in frontend code.

create extension if not exists pgcrypto;

do $$ begin
  create type public.user_role as enum ('student','teacher');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.school_stage as enum ('preparatory','secondary');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.school_section as enum ('literary','scientific','not_applicable');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.subscription_status as enum ('pending','active','rejected','expired','cancelled');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.payment_status as enum ('pending','approved','rejected');
exception when duplicate_object then null; end $$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  phone text,
  role public.user_role not null default 'student',
  stage public.school_stage,
  grade smallint check (grade between 1 and 3),
  section public.school_section not null default 'not_applicable',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint valid_student_school_path check (
    (stage is null and grade is null) or
    (stage = 'preparatory' and grade between 1 and 3 and section = 'not_applicable') or
    (stage = 'secondary' and grade between 1 and 3 and section in ('literary','scientific'))
  )
);

create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid references public.subjects(id) on delete set null,
  title text not null,
  description text,
  stage public.school_stage not null,
  grade smallint not null check (grade between 1 and 3),
  section public.school_section not null default 'not_applicable',
  price numeric(10,2) not null default 0 check (price >= 0),
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  constraint valid_course_section check (
    (stage = 'preparatory' and section = 'not_applicable') or
    (stage = 'secondary' and section in ('literary','scientific'))
  )
);

create table if not exists public.units (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references public.units(id) on delete cascade,
  title text not null,
  description text,
  video_path text,
  duration_seconds integer check (duration_seconds is null or duration_seconds >= 0),
  sort_order integer not null default 0,
  is_published boolean not null default false,
  available_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.lesson_files (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.lessons(id) on delete cascade,
  file_path text not null,
  file_name text not null,
  mime_type text,
  created_at timestamptz not null default now()
);

create table if not exists public.subscription_plans (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  duration_days integer not null check (duration_days > 0),
  price numeric(10,2) not null check (price >= 0),
  stage public.school_stage,
  grade smallint check (grade between 1 and 3),
  section public.school_section,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  plan_id uuid references public.subscription_plans(id) on delete set null,
  amount numeric(10,2) not null check (amount >= 0),
  method text not null default 'manual_transfer',
  receipt_path text,
  status public.payment_status not null default 'pending',
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid references public.courses(id) on delete cascade,
  plan_id uuid references public.subscription_plans(id) on delete set null,
  payment_id uuid references public.payments(id) on delete set null,
  status public.subscription_status not null default 'pending',
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  constraint valid_subscription_dates check (ends_at is null or starts_at is null or ends_at > starts_at)
);

create table if not exists public.exams (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  title text not null,
  description text,
  duration_minutes integer check (duration_minutes is null or duration_minutes > 0),
  max_attempts integer not null default 1 check (max_attempts > 0),
  show_answers_after_submit boolean not null default false,
  is_published boolean not null default false,
  available_from timestamptz,
  available_until timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  question_text text not null,
  question_type text not null default 'mcq' check (question_type in ('mcq','true_false','essay')),
  options jsonb not null default '[]'::jsonb,
  correct_answer jsonb,
  points numeric(7,2) not null default 1 check (points >= 0),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.exam_attempts (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null references public.exams(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  score numeric(8,2),
  total_points numeric(8,2),
  status text not null default 'in_progress' check (status in ('in_progress','submitted','graded')),
  created_at timestamptz not null default now()
);

create table if not exists public.answers (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.exam_attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete cascade,
  answer_value jsonb,
  awarded_points numeric(7,2),
  teacher_feedback text,
  created_at timestamptz not null default now(),
  unique(attempt_id, question_id)
);

create table if not exists public.lesson_progress (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id uuid not null references public.lessons(id) on delete cascade,
  last_position_seconds integer not null default 0 check (last_position_seconds >= 0),
  is_completed boolean not null default false,
  updated_at timestamptz not null default now(),
  unique(student_id, lesson_id)
);

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  stage public.school_stage,
  grade smallint check (grade between 1 and 3),
  section public.school_section,
  published_at timestamptz not null default now(),
  is_published boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  body text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_courses_school_path on public.courses(stage, grade, section);
create index if not exists idx_lessons_unit_sort on public.lessons(unit_id, sort_order);
create index if not exists idx_subscriptions_student_status on public.subscriptions(student_id, status);
create index if not exists idx_payments_student_status on public.payments(student_id, status);
create index if not exists idx_attempts_student_exam on public.exam_attempts(student_id, exam_id);
create index if not exists idx_notifications_user_created on public.notifications(user_id, created_at desc);

-- Create a profile automatically whenever a user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage public.school_stage;
  v_grade smallint;
  v_section public.school_section;
begin
  if (new.raw_user_meta_data ->> 'stage') in ('preparatory','secondary') then
    v_stage := (new.raw_user_meta_data ->> 'stage')::public.school_stage;
  end if;
  if coalesce(new.raw_user_meta_data ->> 'grade','') ~ '^[1-3]$' then
    v_grade := (new.raw_user_meta_data ->> 'grade')::smallint;
  end if;
  if (new.raw_user_meta_data ->> 'section') in ('literary','scientific','not_applicable') then
    v_section := (new.raw_user_meta_data ->> 'section')::public.school_section;
  else
    v_section := 'not_applicable';
  end if;

  insert into public.profiles(id, full_name, phone, stage, grade, section)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name',''),
    new.raw_user_meta_data ->> 'phone',
    v_stage, v_grade, v_section
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_teacher()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'teacher'
  );
$$;

create or replace function public.has_active_course_access(p_course_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.subscriptions s
    where s.student_id = (select auth.uid())
      and s.course_id = p_course_id
      and s.status = 'active'
      and (s.starts_at is null or s.starts_at <= now())
      and (s.ends_at is null or s.ends_at > now())
  );
$$;

alter table public.profiles enable row level security;
alter table public.subjects enable row level security;
alter table public.courses enable row level security;
alter table public.units enable row level security;
alter table public.lessons enable row level security;
alter table public.lesson_files enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.payments enable row level security;
alter table public.subscriptions enable row level security;
alter table public.exams enable row level security;
alter table public.questions enable row level security;
alter table public.exam_attempts enable row level security;
alter table public.answers enable row level security;
alter table public.lesson_progress enable row level security;
alter table public.announcements enable row level security;
alter table public.notifications enable row level security;

-- Profiles
drop policy if exists "profile read self or teacher" on public.profiles;
create policy "profile read self or teacher" on public.profiles for select
using (id = (select auth.uid()) or public.is_teacher());
drop policy if exists "profile update self or teacher" on public.profiles;
create policy "profile update self or teacher" on public.profiles for update
using (id = (select auth.uid()) or public.is_teacher())
with check (
  (id = (select auth.uid()) and role = 'student')
  or public.is_teacher()
);

-- Teacher-only content management; students see published course catalogue.
drop policy if exists "subjects read active" on public.subjects;
create policy "subjects read active" on public.subjects for select
using (is_active or public.is_teacher());
drop policy if exists "subjects teacher all" on public.subjects;
create policy "subjects teacher all" on public.subjects for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "courses read published" on public.courses;
create policy "courses read published" on public.courses for select
using (is_published or public.is_teacher());
drop policy if exists "courses teacher all" on public.courses;
create policy "courses teacher all" on public.courses for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "units read published course" on public.units;
create policy "units read published course" on public.units for select
using (
  public.is_teacher() or exists (
    select 1 from public.courses c
    where c.id = course_id and c.is_published
  )
);
drop policy if exists "units teacher all" on public.units;
create policy "units teacher all" on public.units for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "lessons read published course" on public.lessons;
create policy "lessons read published course" on public.lessons for select
using (
  public.is_teacher() or (
    is_published and exists (
      select 1 from public.units u join public.courses c on c.id = u.course_id
      where u.id = unit_id and c.is_published
    )
  )
);
drop policy if exists "lessons teacher all" on public.lessons;
create policy "lessons teacher all" on public.lessons for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "lesson files teacher or subscribed" on public.lesson_files;
create policy "lesson files teacher or subscribed" on public.lesson_files for select
using (
  public.is_teacher() or exists (
    select 1 from public.lessons l
    join public.units u on u.id = l.unit_id
    where l.id = lesson_id and public.has_active_course_access(u.course_id)
  )
);
drop policy if exists "lesson files teacher all" on public.lesson_files;
create policy "lesson files teacher all" on public.lesson_files for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "plans read active" on public.subscription_plans;
create policy "plans read active" on public.subscription_plans for select
using (is_active or public.is_teacher());
drop policy if exists "plans teacher all" on public.subscription_plans;
create policy "plans teacher all" on public.subscription_plans for all
using (public.is_teacher()) with check (public.is_teacher());

-- Students can create a payment request for themselves; only teacher reviews it.
drop policy if exists "payments read own or teacher" on public.payments;
create policy "payments read own or teacher" on public.payments for select
using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "payments create own pending" on public.payments;
create policy "payments create own pending" on public.payments for insert
with check (student_id = (select auth.uid()) and status = 'pending');
drop policy if exists "payments teacher update" on public.payments;
create policy "payments teacher update" on public.payments for update
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "subscriptions read own or teacher" on public.subscriptions;
create policy "subscriptions read own or teacher" on public.subscriptions for select
using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "subscriptions teacher manage" on public.subscriptions;
create policy "subscriptions teacher manage" on public.subscriptions for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "exams read published or teacher" on public.exams;
create policy "exams read published or teacher" on public.exams for select
using (public.is_teacher() or (is_published and public.has_active_course_access(course_id)));
drop policy if exists "exams teacher all" on public.exams;
create policy "exams teacher all" on public.exams for all
using (public.is_teacher()) with check (public.is_teacher());

-- Question answer keys must not be exposed to students. This starter policy exposes question rows
-- only to teachers; a secure student exam delivery function/API should be added before launch.
drop policy if exists "questions teacher only" on public.questions;
create policy "questions teacher only" on public.questions for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "attempts read own or teacher" on public.exam_attempts;
create policy "attempts read own or teacher" on public.exam_attempts for select
using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "attempts create own" on public.exam_attempts;
create policy "attempts create own" on public.exam_attempts for insert
with check (
  student_id = (select auth.uid()) and exists (
    select 1 from public.exams e
    where e.id = exam_id and e.is_published and public.has_active_course_access(e.course_id)
  )
);
drop policy if exists "attempts teacher update" on public.exam_attempts;
create policy "attempts teacher update" on public.exam_attempts for update
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "answers read own or teacher" on public.answers;
create policy "answers read own or teacher" on public.answers for select
using (public.is_teacher() or exists (
  select 1 from public.exam_attempts a
  where a.id = attempt_id and a.student_id = (select auth.uid())
));
drop policy if exists "answers create own attempt" on public.answers;
create policy "answers create own attempt" on public.answers for insert
with check (exists (
  select 1 from public.exam_attempts a
  where a.id = attempt_id and a.student_id = (select auth.uid()) and a.status = 'in_progress'
));
drop policy if exists "answers teacher update" on public.answers;
create policy "answers teacher update" on public.answers for update
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "progress read own or teacher" on public.lesson_progress;
create policy "progress read own or teacher" on public.lesson_progress for select
using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "progress manage own" on public.lesson_progress;
create policy "progress manage own" on public.lesson_progress for all
using (student_id = (select auth.uid()) or public.is_teacher())
with check (student_id = (select auth.uid()) or public.is_teacher());

drop policy if exists "announcements read published" on public.announcements;
create policy "announcements read published" on public.announcements for select
using (is_published or public.is_teacher());
drop policy if exists "announcements teacher all" on public.announcements;
create policy "announcements teacher all" on public.announcements for all
using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists "notifications read own or teacher" on public.notifications;
create policy "notifications read own or teacher" on public.notifications for select
using (user_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "notifications update own or teacher" on public.notifications;
create policy "notifications update own or teacher" on public.notifications for update
using (user_id = (select auth.uid()) or public.is_teacher())
with check (user_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "notifications teacher insert" on public.notifications;
create policy "notifications teacher insert" on public.notifications for insert
with check (public.is_teacher());

-- Storage buckets are private. Create these buckets from Storage UI or via dashboard:
-- minbar-videos (private), minbar-materials (private), minbar-payment-receipts (private).
-- Storage object policies are intentionally not opened broadly here. Configure private access
-- through authenticated policies and signed URLs after validating subscription server-side.

-- After creating the teacher account through the normal sign-up flow, promote it manually:
-- Replace the UUID below with the teacher user's auth.users.id, then run:
-- update public.profiles set role = 'teacher' where id = 'PASTE-TEACHER-USER-UUID-HERE';
--
-- Do not allow public sign-up metadata to set role = teacher.
