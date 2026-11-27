-- Amar Transport Hisab — Supabase setup
--
-- Run this once in your own Supabase project:
--   Dashboard → SQL Editor → New query → paste → Run.
--
-- It creates private Storage buckets for backups and receipts. Every object
-- must live under <auth.uid()>/..., and the policies below prevent one signed-in
-- user from reading or writing another user's files.
--
-- Data-table sync (vehicles, trips, payments, ...) is added in the offline-sync
-- phase, together with owner_id columns and matching RLS policies. Cloud backup
-- on its own only needs the buckets below.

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
