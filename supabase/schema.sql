-- Amar Transport Hisab — Supabase setup
--
-- Run this once in your own Supabase project:
--   Dashboard → SQL Editor → New query → paste → Run.
--
-- It creates:
--   1. The synced business tables. Every row is owned by auth.uid() and the
--      RLS policies below keep one owner's books private. Remote `id` is the
--      local row's `sync_id` UUID; local integer IDs never leave the device.
--   2. Private Storage buckets for JSON backups and receipt images. Every
--      object must live under <auth.uid()>/... .
--
-- Re-running this file is safe: tables, indexes, policies and buckets are all
-- created with `if not exists` / `drop policy if exists` guards.

-- ---------------------------------------------------------------------------
-- Synced business tables
-- ---------------------------------------------------------------------------

create table if not exists public.vehicles (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reg_no text not null,
  type text not null default 'Covered Van',
  insurance_expiry timestamptz,
  fitness_expiry timestamptz,
  tax_expiry timestamptz,
  status text not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.drivers (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  phone text,
  monthly_salary_paisa bigint not null default 0,
  status text not null default 'active',
  joined_date timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.customers (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  phone text,
  opening_balance_paisa bigint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.trips (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.vehicles(id),
  driver_id uuid not null references public.drivers(id),
  customer_id uuid references public.customers(id),
  custom_customer_name text,
  trip_date timestamptz not null,
  agreed_fare_paisa bigint not null default 0,
  advance_paisa bigint not null default 0,
  refunded_paisa bigint not null default 0,
  refund_date timestamptz,
  start_odo bigint,
  end_odo bigint,
  distance_km bigint,
  status text not null default 'pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.customer_payments (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  trip_id uuid not null references public.trips(id),
  customer_id uuid references public.customers(id),
  amount_paisa bigint not null,
  payment_date timestamptz not null,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.expenses (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.vehicles(id),
  trip_id uuid references public.trips(id),
  category text not null,
  amount_paisa bigint not null,
  expense_date timestamptz not null,
  note text,
  photo_object_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.fuel_records (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.vehicles(id),
  expense_id uuid not null references public.expenses(id),
  litres_centi bigint not null,
  rate_per_litre_paisa bigint not null default 0,
  odometer bigint,
  fuel_date timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.driver_transactions (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  driver_id uuid not null references public.drivers(id),
  type text not null,
  amount_paisa bigint not null default 0,
  transaction_date timestamptz not null,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.vehicle_loans (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.vehicles(id),
  principal_paisa bigint not null,
  annual_interest_rate_bps integer not null default 0,
  start_date timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists public.loan_installments (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  loan_id uuid not null references public.vehicle_loans(id),
  installment_date timestamptz not null,
  total_paid_paisa bigint not null,
  principal_portion_paisa bigint not null default 0,
  interest_portion_paisa bigint not null default 0,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Audit rows are append-only locally. `row_sync_id` points at the audited
-- row's sync UUID because local integer row ids are device-specific.
create table if not exists public.audit_log (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  target_table text not null,
  row_sync_id uuid,
  field_name text not null,
  old_value text,
  new_value text,
  action text not null,
  occurred_at timestamptz not null default now(),
  user_note text,
  updated_at timestamptz not null default now()
);

-- Only business settings sync. Device-local settings (theme, language, lock,
-- notifications) stay on each device and are not written here.
create table if not exists public.app_settings (
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  key text not null,
  value text not null,
  updated_at timestamptz not null default now(),
  primary key (owner_id, key)
);

-- ---------------------------------------------------------------------------
-- Sync indexes
-- ---------------------------------------------------------------------------

create index if not exists vehicles_owner_updated_idx
  on public.vehicles (owner_id, updated_at);
create index if not exists drivers_owner_updated_idx
  on public.drivers (owner_id, updated_at);
create index if not exists customers_owner_updated_idx
  on public.customers (owner_id, updated_at);
create index if not exists trips_owner_updated_idx
  on public.trips (owner_id, updated_at);
create index if not exists customer_payments_owner_updated_idx
  on public.customer_payments (owner_id, updated_at);
create index if not exists expenses_owner_updated_idx
  on public.expenses (owner_id, updated_at);
create index if not exists fuel_records_owner_updated_idx
  on public.fuel_records (owner_id, updated_at);
create index if not exists driver_transactions_owner_updated_idx
  on public.driver_transactions (owner_id, updated_at);
create index if not exists vehicle_loans_owner_updated_idx
  on public.vehicle_loans (owner_id, updated_at);
create index if not exists loan_installments_owner_updated_idx
  on public.loan_installments (owner_id, updated_at);
create index if not exists audit_log_owner_updated_idx
  on public.audit_log (owner_id, updated_at);
create index if not exists app_settings_owner_updated_idx
  on public.app_settings (owner_id, updated_at);

create index if not exists trips_owner_vehicle_idx
  on public.trips (owner_id, vehicle_id);
create index if not exists trips_owner_driver_idx
  on public.trips (owner_id, driver_id);
create index if not exists trips_owner_customer_idx
  on public.trips (owner_id, customer_id);
create index if not exists customer_payments_owner_trip_idx
  on public.customer_payments (owner_id, trip_id);
create index if not exists customer_payments_owner_customer_idx
  on public.customer_payments (owner_id, customer_id);
create index if not exists expenses_owner_vehicle_idx
  on public.expenses (owner_id, vehicle_id);
create index if not exists expenses_owner_trip_idx
  on public.expenses (owner_id, trip_id);
create index if not exists fuel_records_owner_vehicle_idx
  on public.fuel_records (owner_id, vehicle_id);
create index if not exists fuel_records_owner_expense_idx
  on public.fuel_records (owner_id, expense_id);
create index if not exists driver_transactions_owner_driver_idx
  on public.driver_transactions (owner_id, driver_id);
create index if not exists vehicle_loans_owner_vehicle_idx
  on public.vehicle_loans (owner_id, vehicle_id);
create index if not exists loan_installments_owner_loan_idx
  on public.loan_installments (owner_id, loan_id);
create index if not exists audit_log_owner_row_sync_idx
  on public.audit_log (owner_id, row_sync_id);

-- One active registration per owner, matching the local partial unique index.
create unique index if not exists vehicles_owner_reg_active_idx
  on public.vehicles (owner_id, lower(reg_no))
  where deleted_at is null;

-- ---------------------------------------------------------------------------
-- Server receive time
--
-- Devices pull by `server_updated_at` (when the server got the row), not by
-- `updated_at` (when it was edited), so late uploads from an offline device are
-- not skipped.
-- ---------------------------------------------------------------------------

create or replace function public.set_server_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.server_updated_at = clock_timestamp();
  return new;
end;
$$;

alter table public.vehicles
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.vehicles;
create trigger set_server_updated_at
  before insert or update on public.vehicles
  for each row execute function public.set_server_updated_at();
create index if not exists vehicles_owner_server_idx
  on public.vehicles (owner_id, server_updated_at);

alter table public.drivers
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.drivers;
create trigger set_server_updated_at
  before insert or update on public.drivers
  for each row execute function public.set_server_updated_at();
create index if not exists drivers_owner_server_idx
  on public.drivers (owner_id, server_updated_at);

alter table public.customers
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.customers;
create trigger set_server_updated_at
  before insert or update on public.customers
  for each row execute function public.set_server_updated_at();
create index if not exists customers_owner_server_idx
  on public.customers (owner_id, server_updated_at);

alter table public.trips
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.trips;
create trigger set_server_updated_at
  before insert or update on public.trips
  for each row execute function public.set_server_updated_at();
create index if not exists trips_owner_server_idx
  on public.trips (owner_id, server_updated_at);

alter table public.customer_payments
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.customer_payments;
create trigger set_server_updated_at
  before insert or update on public.customer_payments
  for each row execute function public.set_server_updated_at();
create index if not exists customer_payments_owner_server_idx
  on public.customer_payments (owner_id, server_updated_at);

alter table public.expenses
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.expenses;
create trigger set_server_updated_at
  before insert or update on public.expenses
  for each row execute function public.set_server_updated_at();
create index if not exists expenses_owner_server_idx
  on public.expenses (owner_id, server_updated_at);

alter table public.fuel_records
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.fuel_records;
create trigger set_server_updated_at
  before insert or update on public.fuel_records
  for each row execute function public.set_server_updated_at();
create index if not exists fuel_records_owner_server_idx
  on public.fuel_records (owner_id, server_updated_at);

alter table public.driver_transactions
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.driver_transactions;
create trigger set_server_updated_at
  before insert or update on public.driver_transactions
  for each row execute function public.set_server_updated_at();
create index if not exists driver_transactions_owner_server_idx
  on public.driver_transactions (owner_id, server_updated_at);

alter table public.vehicle_loans
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.vehicle_loans;
create trigger set_server_updated_at
  before insert or update on public.vehicle_loans
  for each row execute function public.set_server_updated_at();
create index if not exists vehicle_loans_owner_server_idx
  on public.vehicle_loans (owner_id, server_updated_at);

alter table public.loan_installments
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.loan_installments;
create trigger set_server_updated_at
  before insert or update on public.loan_installments
  for each row execute function public.set_server_updated_at();
create index if not exists loan_installments_owner_server_idx
  on public.loan_installments (owner_id, server_updated_at);

alter table public.audit_log
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.audit_log;
create trigger set_server_updated_at
  before insert or update on public.audit_log
  for each row execute function public.set_server_updated_at();
create index if not exists audit_log_owner_server_idx
  on public.audit_log (owner_id, server_updated_at);

alter table public.app_settings
  add column if not exists server_updated_at timestamptz not null default now();
drop trigger if exists set_server_updated_at on public.app_settings;
create trigger set_server_updated_at
  before insert or update on public.app_settings
  for each row execute function public.set_server_updated_at();
create index if not exists app_settings_owner_server_idx
  on public.app_settings (owner_id, server_updated_at);

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

alter table public.vehicles enable row level security;
drop policy if exists "owner all vehicles" on public.vehicles;
create policy "owner all vehicles"
on public.vehicles for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.vehicles to authenticated;

alter table public.drivers enable row level security;
drop policy if exists "owner all drivers" on public.drivers;
create policy "owner all drivers"
on public.drivers for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.drivers to authenticated;

alter table public.customers enable row level security;
drop policy if exists "owner all customers" on public.customers;
create policy "owner all customers"
on public.customers for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.customers to authenticated;

alter table public.trips enable row level security;
drop policy if exists "owner all trips" on public.trips;
create policy "owner all trips"
on public.trips for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.trips to authenticated;

alter table public.customer_payments enable row level security;
drop policy if exists "owner all customer payments" on public.customer_payments;
create policy "owner all customer payments"
on public.customer_payments for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.customer_payments to authenticated;

alter table public.expenses enable row level security;
drop policy if exists "owner all expenses" on public.expenses;
create policy "owner all expenses"
on public.expenses for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.expenses to authenticated;

alter table public.fuel_records enable row level security;
drop policy if exists "owner all fuel records" on public.fuel_records;
create policy "owner all fuel records"
on public.fuel_records for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.fuel_records to authenticated;

alter table public.driver_transactions enable row level security;
drop policy if exists "owner all driver transactions" on public.driver_transactions;
create policy "owner all driver transactions"
on public.driver_transactions for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.driver_transactions to authenticated;

alter table public.vehicle_loans enable row level security;
drop policy if exists "owner all vehicle loans" on public.vehicle_loans;
create policy "owner all vehicle loans"
on public.vehicle_loans for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.vehicle_loans to authenticated;

alter table public.loan_installments enable row level security;
drop policy if exists "owner all loan installments" on public.loan_installments;
create policy "owner all loan installments"
on public.loan_installments for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.loan_installments to authenticated;

alter table public.audit_log enable row level security;
drop policy if exists "owner all audit log" on public.audit_log;
create policy "owner all audit log"
on public.audit_log for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.audit_log to authenticated;

alter table public.app_settings enable row level security;
drop policy if exists "owner all app settings" on public.app_settings;
create policy "owner all app settings"
on public.app_settings for all
to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));
grant select, insert, update, delete on table public.app_settings to authenticated;

-- ---------------------------------------------------------------------------
-- Private Storage buckets
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit)
values
  ('backups', 'backups', false, 52428800),
  ('receipts', 'receipts', false, 10485760)
on conflict (id) do nothing;

drop policy if exists "owner reads backup objects" on storage.objects;
create policy "owner reads backup objects"
on storage.objects for select
to authenticated
using (
  bucket_id = 'backups'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner writes backup objects" on storage.objects;
create policy "owner writes backup objects"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'backups'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner updates backup objects" on storage.objects;
create policy "owner updates backup objects"
on storage.objects for update
to authenticated
using (
  bucket_id = 'backups'
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'backups'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner deletes backup objects" on storage.objects;
create policy "owner deletes backup objects"
on storage.objects for delete
to authenticated
using (
  bucket_id = 'backups'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner reads receipt objects" on storage.objects;
create policy "owner reads receipt objects"
on storage.objects for select
to authenticated
using (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner writes receipt objects" on storage.objects;
create policy "owner writes receipt objects"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner updates receipt objects" on storage.objects;
create policy "owner updates receipt objects"
on storage.objects for update
to authenticated
using (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "owner deletes receipt objects" on storage.objects;
create policy "owner deletes receipt objects"
on storage.objects for delete
to authenticated
using (
  bucket_id = 'receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
