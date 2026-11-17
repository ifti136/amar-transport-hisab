-- =====================================================================
-- Amar Transport Hisab — Supabase schema (target schema v3)
-- Run once in the Supabase SQL editor of the user's OWN project.
-- Safe to re-run (idempotent). Requires Supabase Auth (email sign-in).
--
-- Local Drift remains schema v2 until Part 3; this file is the target v3.
-- Mapping rules vs local Drift (v3):
--   int autoincrement id        -> uuid (client-generated, text in SQLite)
--   DateTime (unix seconds)     -> timestamptz
--   *_paisa int                 -> bigint
--   litres real                 -> numeric(10,2)
--   every table gets owner_id   -> RLS: auth.uid() = owner_id
--   deleted_at kept (soft delete = sync tombstone)
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- shared helpers -------------------------------------------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ---------- vehicles --------------------------------------------------
create table if not exists public.vehicles (
  id               uuid primary key default gen_random_uuid(),
  owner_id         uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reg_no           text not null check (char_length(reg_no) between 1 and 20),
  type             text not null default 'Covered Van',
  insurance_expiry timestamptz,
  fitness_expiry   timestamptz,
  tax_expiry       timestamptz,
  status           text not null default 'active' check (status in ('active','sold','retired')),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);
-- reg_no unique per owner among non-deleted rows
create unique index if not exists vehicles_owner_reg_uq
  on public.vehicles(owner_id, lower(reg_no)) where deleted_at is null;
create index if not exists vehicles_owner_status_idx on public.vehicles(owner_id, status);
create index if not exists vehicles_insurance_idx on public.vehicles(owner_id, insurance_expiry);

-- ---------- drivers ---------------------------------------------------
create table if not exists public.drivers (
  id                   uuid primary key default gen_random_uuid(),
  owner_id             uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name                 text not null check (char_length(name) between 1 and 100),
  phone                text,
  monthly_salary_paisa bigint not null check (monthly_salary_paisa >= 0),
  status               text not null default 'active' check (status in ('active','inactive')),
  joined_date          timestamptz not null,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  deleted_at           timestamptz
);
create index if not exists drivers_owner_status_idx on public.drivers(owner_id, status);

-- ---------- customers -------------------------------------------------
create table if not exists public.customers (
  id                     uuid primary key default gen_random_uuid(),
  owner_id               uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name                   text not null check (char_length(name) between 1 and 100),
  phone                  text,
  opening_balance_paisa  bigint not null default 0,  -- may be negative (credit)
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  deleted_at             timestamptz
);
create index if not exists customers_owner_idx on public.customers(owner_id);

-- ---------- trips -----------------------------------------------------
create table if not exists public.trips (
  id                    uuid primary key default gen_random_uuid(),
  owner_id              uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id            uuid not null references public.vehicles(id),
  driver_id             uuid not null references public.drivers(id),
  customer_id           uuid references public.customers(id),
  custom_customer_name  text,
  trip_date             timestamptz not null,
  agreed_fare_paisa     bigint not null check (agreed_fare_paisa >= 0),
  advance_paisa         bigint not null default 0 check (advance_paisa >= 0),
  refunded_paisa        bigint not null default 0 check (refunded_paisa >= 0),
  refund_date           timestamptz,
  start_odo             integer,            -- v3: nullable (was NOT NULL, always 0)
  end_odo               integer,            -- v3 plan: true odometer; distance_km added below
  distance_km           integer check (distance_km is null or distance_km >= 0),
  status                text not null default 'pending' check (status in ('pending','completed','cancelled')),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  deleted_at            timestamptz
);
create index if not exists trips_vehicle_date_idx  on public.trips(owner_id, vehicle_id,  trip_date);
create index if not exists trips_customer_date_idx on public.trips(owner_id, customer_id, trip_date);
create index if not exists trips_driver_date_idx   on public.trips(owner_id, driver_id,   trip_date);
create index if not exists trips_status_date_idx   on public.trips(owner_id, status,      trip_date);

-- ---------- customer_payments ----------------------------------------
create table if not exists public.customer_payments (
  id            uuid primary key default gen_random_uuid(),
  owner_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  trip_id       uuid not null references public.trips(id),
  customer_id   uuid references public.customers(id),
  amount_paisa  bigint not null check (amount_paisa > 0),
  payment_date  timestamptz not null,
  note          text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists cust_pay_trip_idx     on public.customer_payments(owner_id, trip_id);
create index if not exists cust_pay_customer_idx on public.customer_payments(owner_id, customer_id, payment_date);

-- ---------- expenses --------------------------------------------------
create table if not exists public.expenses (
  id            uuid primary key default gen_random_uuid(),
  owner_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id    uuid not null references public.vehicles(id),
  trip_id       uuid references public.trips(id),
  category      text not null check (char_length(category) between 1 and 40),
  amount_paisa  bigint not null check (amount_paisa > 0),
  expense_date  timestamptz not null,
  note          text,
  photo_path    text,   -- v3: storage object path (bucket 'receipts'), not a device path
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists expenses_vehicle_date_idx   on public.expenses(owner_id, vehicle_id, expense_date);
create index if not exists expenses_trip_idx           on public.expenses(owner_id, trip_id);
create index if not exists expenses_category_date_idx  on public.expenses(owner_id, category, expense_date);

-- ---------- fuel_records ----------------------------------------------
create table if not exists public.fuel_records (
  id                     uuid primary key default gen_random_uuid(),
  owner_id               uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id             uuid not null references public.vehicles(id),
  expense_id             uuid not null references public.expenses(id),
  litres                 numeric(10,2) not null check (litres > 0),
  rate_per_litre_paisa   bigint not null check (rate_per_litre_paisa > 0),
  odometer               integer,   -- v3: nullable (was NOT NULL, always 0)
  fuel_date              timestamptz not null,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  deleted_at             timestamptz
);
create index if not exists fuel_vehicle_date_idx on public.fuel_records(owner_id, vehicle_id, fuel_date);
create unique index if not exists fuel_expense_uq on public.fuel_records(expense_id) where deleted_at is null;

-- ---------- driver_transactions ---------------------------------------
create table if not exists public.driver_transactions (
  id                uuid primary key default gen_random_uuid(),
  owner_id          uuid not null default auth.uid() references auth.users(id) on delete cascade,
  driver_id         uuid not null references public.drivers(id),
  type              text not null check (type in
                      ('salary_earned','salary_paid','advance_given','advance_deducted',
                       'loan_given','loan_repaid','opening_balance')),
  amount_paisa      bigint not null check (amount_paisa <> 0),
  transaction_date  timestamptz not null,
  note              text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz
);
create index if not exists drv_tx_driver_type_date_idx
  on public.driver_transactions(owner_id, driver_id, type, transaction_date);

-- ---------- vehicle_loans ---------------------------------------------
create table if not exists public.vehicle_loans (
  id                       uuid primary key default gen_random_uuid(),
  owner_id                 uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id               uuid not null references public.vehicles(id),
  principal_paisa          bigint not null check (principal_paisa > 0),
  annual_interest_rate_bps integer not null check (annual_interest_rate_bps >= 0),  -- 1200 = 12.00%
  start_date               timestamptz not null,
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  deleted_at               timestamptz
);
create index if not exists vloans_vehicle_idx on public.vehicle_loans(owner_id, vehicle_id);

-- ---------- loan_installments -----------------------------------------
create table if not exists public.loan_installments (
  id                       uuid primary key default gen_random_uuid(),
  owner_id                 uuid not null default auth.uid() references auth.users(id) on delete cascade,
  loan_id                  uuid not null references public.vehicle_loans(id),
  installment_date         timestamptz not null,
  total_paid_paisa         bigint not null check (total_paid_paisa > 0),
  principal_portion_paisa  bigint not null check (principal_portion_paisa >= 0),
  interest_portion_paisa   bigint not null check (interest_portion_paisa >= 0),
  note                     text,
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  deleted_at               timestamptz,
  constraint loan_inst_split_ck
    check (principal_portion_paisa + interest_portion_paisa = total_paid_paisa)
);
create index if not exists loan_inst_loan_idx on public.loan_installments(owner_id, loan_id, installment_date);

-- ---------- app_settings (business-level keys only) --------------------
-- Synced keys: opening_cash_paisa, business_name, currency. Device-local keys
-- (locale, theme_mode, app_lock_enabled, supabase credentials) stay in SQLite /
-- secure storage and are NEVER uploaded.
-- `updated_at` is part of target v3; local Drift adds it in Part 3.
create table if not exists public.app_settings (
  owner_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  key         text not null,
  value       text not null,
  updated_at  timestamptz not null default now(),
  primary key (owner_id, key)
);

-- ---------- audit_log (append-only) ------------------------------------
create table if not exists public.audit_log (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  table_name   text not null,
  row_id       uuid not null,
  field_name   text not null,
  old_value    text,
  new_value    text,
  action       text not null check (action in ('insert','update','delete','soft_delete')),
  "timestamp"  timestamptz not null default now(),
  user_note    text
);
create index if not exists audit_row_idx  on public.audit_log(owner_id, table_name, row_id);
create index if not exists audit_time_idx on public.audit_log(owner_id, "timestamp");

-- ---------- updated_at triggers (sync cursor) --------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'vehicles','drivers','customers','trips','customer_payments','expenses',
    'fuel_records','driver_transactions','vehicle_loans','loan_installments','app_settings'
  ] loop
    execute format('drop trigger if exists trg_%1$s_updated on public.%1$s', t);
    execute format('create trigger trg_%1$s_updated before update on public.%1$s
                    for each row execute function public.set_updated_at()', t);
  end loop;
end $$;

-- ---------- Row Level Security ----------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'vehicles','drivers','customers','trips','customer_payments','expenses',
    'fuel_records','driver_transactions','vehicle_loans','loan_installments',
    'app_settings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "owner_all" on public.%I', t);
    execute format('create policy "owner_all" on public.%I for all to authenticated
                    using ((select auth.uid()) = owner_id)
                    with check ((select auth.uid()) = owner_id)', t);
  end loop;
end $$;

-- audit_log: insert + select only (no update/delete)
alter table public.audit_log enable row level security;
drop policy if exists "audit_select" on public.audit_log;
drop policy if exists "audit_insert" on public.audit_log;
create policy "audit_select" on public.audit_log for select to authenticated
  using ((select auth.uid()) = owner_id);
create policy "audit_insert" on public.audit_log for insert to authenticated
  with check ((select auth.uid()) = owner_id);

-- ---------- Storage: backups + receipts (private, per-user folder) ------
insert into storage.buckets (id, name, public)
values ('backups','backups',false), ('receipts','receipts',false)
on conflict (id) do nothing;

do $$
declare b text;
begin
  foreach b in array array['backups','receipts'] loop
    execute format('drop policy if exists "%1$s_owner_rw" on storage.objects', b);
    execute format($p$create policy "%1$s_owner_rw" on storage.objects for all to authenticated
      using (bucket_id = %1$L and (storage.foldername(name))[1] = (select auth.uid())::text)
      with check (bucket_id = %1$L and (storage.foldername(name))[1] = (select auth.uid())::text)$p$, b);
  end loop;
end $$;
-- Object path convention: <auth.uid()>/<file>, e.g. 3f.../backup-2026-11-14.json
