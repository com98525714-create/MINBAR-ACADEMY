-- MINBAR ACADEMY | Update 007: Attendance and QR scanning
-- Run this file once after the existing updates 001-006.
-- Requires profiles.student_code from update 002 and public.is_teacher().

create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  attendance_date date not null default (timezone('utc', now())::date),
  status text not null default 'present' check (status in ('present','absent')),
  marked_at timestamptz not null default now(),
  marked_by uuid references auth.users(id) on delete set null,
  notes text,
  created_at timestamptz not null default now(),
  constraint attendance_one_record_per_student_day unique (student_id, attendance_date)
);

create index if not exists attendance_date_idx on public.attendance(attendance_date desc);
create index if not exists attendance_student_idx on public.attendance(student_id, attendance_date desc);

alter table public.attendance enable row level security;

drop policy if exists "staff manage attendance" on public.attendance;
create policy "staff manage attendance" on public.attendance
for all to authenticated
using (public.is_teacher())
with check (public.is_teacher());

comment on table public.attendance is 'Daily student attendance; QR payload is the student_code only.';
