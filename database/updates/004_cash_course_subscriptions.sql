-- MINBAR ACADEMY: cash payment details and direct course subscriptions
-- Run after migrations 001, 002 and 003.

alter table public.payments add column if not exists course_id uuid references public.courses(id) on delete set null;

create table if not exists public.cash_payment_settings (
  id text primary key default 'main' check (id = 'main'),
  account_name text not null default '',
  wallet_number text not null default '',
  wallet_provider text,
  instructions text,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null
);

alter table public.cash_payment_settings enable row level security;

drop policy if exists "cash settings read authenticated" on public.cash_payment_settings;
create policy "cash settings read authenticated" on public.cash_payment_settings
  for select to authenticated using (true);

drop policy if exists "cash settings teacher manage" on public.cash_payment_settings;
create policy "cash settings teacher manage" on public.cash_payment_settings
  for all to authenticated using (public.is_teacher()) with check (public.is_teacher());

create index if not exists idx_payments_course_id on public.payments(course_id);

-- Validate student course-payment requests against the published course and student's school path.
create or replace function public.validate_course_payment_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  c public.courses%rowtype;
  st public.profiles%rowtype;
begin
  if new.course_id is null then
    return new;
  end if;
  select * into c from public.courses where id = new.course_id;
  if not found or not c.is_published then
    raise exception 'الكورس غير متاح للاشتراك حالياً';
  end if;
  select * into st from public.profiles where id = new.student_id;
  if not found or st.stage is distinct from c.stage or st.grade is distinct from c.grade
     or (c.stage = 'secondary' and st.section is distinct from c.section) then
    raise exception 'هذا الكورس غير مخصص لمرحلتك أو صفك';
  end if;
  if new.amount is distinct from c.price then
    raise exception 'قيمة الدفع لا تطابق سعر الكورس';
  end if;
  new.method := 'cash_wallet';
  new.status := 'pending';
  return new;
end;
$$;

drop trigger if exists validate_course_payment_before_insert on public.payments;
create trigger validate_course_payment_before_insert
before insert on public.payments
for each row execute function public.validate_course_payment_request();
