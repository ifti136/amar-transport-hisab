## [1.6.3+34] — 2027-01-01

Edit precision, corrections, restore flow and atomic deletes.

- Fuel litres keep two decimals when edited and linked fuel totals use the
  saved expense amount; driver salary preserves paisa on edit (audit B1, B2).
- Customer payments, driver entries (advances, salary payments, driver loans)
  and loan installments can be soft-deleted with a confirmation dialog and
  audit entries; a salary payment and its paired advance deduction remove
  together, and blocked deletes explain why (audit B3).
- After a backup restore, first connect offers to upload the restored books to
  the cloud or replace them with the cloud copy, instead of silently discarding
  the restore (audit B4).
- Fuel and expense delete/edit operations run atomically in one database
  transaction, preventing orphaned linked rows (audit B6).
- Added Bengali and English strings for the new confirmation, deletion and
  restore prompts, plus audit-fix tests.
- **Supabase update required:** re-run `supabase/schema.sql` for server receive
  time sync. Drift schema remains v7.

## [1.6.2+33] — 2027-01-01

Sync reliability and salary/loan safeguards.

- Monthly salary accrual now derives a deterministic UUID v5 sync ID from the
  driver sync ID and month, so two devices upsert one row; existing duplicate
  accruals are soft-deleted (audit A3).
- Incremental sync pulls by server receive time (`server_updated_at`) instead
  of device `updated_at`; `supabase/schema.sql` adds the column, trigger and
  indexes, and local sync cursors move to v2 for one full re-pull (audit A4).
- Back-dated salary payments and advance deductions are capped by all recorded
  entries regardless of date; loan installments are capped by all recorded
  principal repayments (audit A5, A6).
- Amount to pay follows deduction changes until the user edits it (audit B5).
- Loan edits cannot reduce principal below already repaid amounts; driver loan
  repayments above the balance show a confirmation warning.
- **Supabase update required:** re-run `supabase/schema.sql` before using sync
  on a device with the new build. Drift schema remains v7.

Trip and ledger integrity fixes.

- Editing a trip now updates its non-deleted customer payments to the new
  customer and its trip expenses plus linked fuel records to the new vehicle in
  one transaction; existing mismatches are repaired at startup (audit A1, A2).
- Cancelled-trip refunds are included in customer credit, customer ledger and
  van net cash; the trip register shows custom customer names.
- Last odometer readings use deterministic ordering across trips and fuel rows.
- Driver account filters compare by value, fixing stale loan outstanding views.
- No Drift schema change (schema v7).

## [1.6.0+31] — 2026-12-06

M8 release readiness: signed release APK and truthful documentation.

- Added a persistent release signing configuration. `android/app/build.gradle`
  loads `android/key.properties`, signs release builds with the release
  keystore, and fails a release task with a clear error when the file is
  missing. Debug builds keep debug signing. The keystore and properties stay
  gitignored and are backed up outside the repository.
- Added `package_info_plus 8.3.1`, an `appVersionProvider`, and a shared
  localized `AppVersionText` widget. About and Settings now read the installed
  version/build from the package instead of a literal, with Bengali digits in
  the Bengali UI and loading/error fallbacks.
- Added a `v1.6.0` in-app version-history entry and removed the stale
  "(Latest)" marker from `v0.3.1`.
- Added `docs/RELEASE.md`; rewrote README, install and backup guides; updated
  PRD/I18N/PLAN/AGENTS to match the app: plain JSON backups, no automatic
  backup, no backup encryption/passphrase claim, optional Supabase sync, and a
  universal signed APK.
- Audit-log retention (D5) remains deferred: safe retention needs remote
  tombstone/deletion semantics and is out of scope for a release-stability
  phase.
- No schema change (schema v7), no accounting change, no sync behavior change.
- Tests: shared version widget and provider tests at 360×640 / 1.3× in
  Bengali and English.

## [1.5.1+30] — 2026-12-04

Visible sync status, manual sync and table-only refresh.

- Added a dashboard sync action showing syncing, synced, offline and error
  states. It is hidden until cloud sync is configured and signed in; tapping it
  pushes immediately without waiting for receipt uploads.
- Manual sync reuses the existing push path with `runAfterRun: false`, so the
  button resolves on the data upload. Automatic debounce/resume runs still do
  receipt cleanup. Concurrent taps are coalesced.
- Persisted the last successful sync time per owner in `sync_meta`, seeded the
  scheduler from it, and cleared it after a backup or cloud restore. Writes to
  `sync_meta` are ignored by the scheduler and the refresh gate, preventing a
  sync loop.
- Added a `DataRefreshGate` that invalidates one-shot providers after a table
  change (including pull-applied rows) while leaving Drift stream providers to
  update themselves.
- Added pull-to-refresh to the dashboard, reports, lists and detail screens,
  including empty and error states, with a bounded 15-second wait.
- Report tables now scroll vertically on the outside so the refresh gesture is
  reachable; the totals row stays visible. Empty report text is localized.
- Detail screens read the latest row by id so edits elsewhere are reflected.
- Added English/Bengali strings for sync status, last-synced text, pending
  changes and empty reports, plus `formatDateTime` with Bengali digits.

## [1.5.1+29] — 2026-12-03

Receipt photo upload, download and cross-device display.

- Added a signed-in-only receipt transport for the private `receipts` bucket.
  Object paths are versioned (`<owner>/expenses/<syncId>/<version>.<ext>`) so a
  retry reuses one object while a replacement keeps the old object for audit.
  Paths are validated for owner, UUID, extension and traversal before a request.
- Added `ReceiptSyncService`: backfills active expenses that have a managed
  local `photo_path` and no `photo_object_path`, at most 10 per pass. Missing,
  empty, oversized and outside-folder files are skipped; upload failures never
  abort the table sync. A conditional write-back (`updated_at`, `photo_path`,
  `photo_object_path IS NULL`, not deleted) marks the row dirty so the object
  path is pushed on the next run.
- Added `ReceiptDisplayService`: prefers a managed local file, otherwise
  validates the owner and downloads on demand into an atomic `receipts_cache/`
  copy. Typed failures separate signed-out, invalid-path, download and cache
  errors. The cache is cleared on sign-out or owner/project change.
- Added `ReceiptPhoto` for expense detail with loading, sign-in, unavailable and
  retry states. The list shows a receipt icon for local or cloud receipts but
  never downloads thumbnails.
- The expense form preserves the object path when the photo is untouched,
  clears it on remove/replace, and exposes a remote-only cloud hint with a
  remove action. Local `photo_path` stays device-local; pulls clear it when the
  remote object path changes or is removed.
- Tests cover path validation, signed-out guards, upload selection/cap/size/
  race/soft-delete/failure isolation, display fallback/cache/errors, scheduler
  follow-up, pull preservation, providers and the 360×640/1.3 form/detail
  states.

## [1.5.1+28] — 2026-11-30

Pull, LWW, tombstones and the first-connect gate.

- Added `SyncPullService`: parents are pulled before children (vehicles →
  drivers/customers → trips → payments/expenses → fuel → driver transactions →
  loans → installments → business settings → audit), remote UUIDs resolve to
  the local integer FKs, and audit rows link back to their target row.
- Per-entity cursors in `sync_meta` use inclusive `updated_at >= cursor`;
  timestamps are stored as UTC and may re-fetch the boundary second. A changed
  project URL or user id clears the cursor and first-connect flag.
- LWW applies newer remote rows, keeps an unsynced local row when timestamps
  are equal, and otherwise accepts the remote copy. Remote `deleted_at`
  becomes a soft-delete tombstone; audit rows are immutable.
- First connect: empty/empty is ready; local-only pushes local; cloud-only
  replaces local; both populated requires an explicit warning. Confirming
  replaces business rows and audit history with the cloud copy in one
  transaction, while device-local settings (theme, language, app lock) stay.
- `SyncCoordinator` runs first connect, starts the pull-before-push scheduler,
  and retries on resume; the app-shell gate shows the warning and a **Sync
  now** action in Cloud setup after the owner dismisses it.
- The scheduler ignores table writes made by its own run and reschedules only
  after a successful push still has dirty rows, so re-fetched cursor-boundary
  rows cannot loop forever.
- A local-only first push is marked before upload; if it fails partway, the
  retry finishes the local push instead of treating the partial cloud upload as
  another device's books. Pull cursors keep sub-second precision, and a paging
  run that hits the page bound or cannot advance past one timestamp aborts
  instead of silently truncating.
- Tests cover pull round-trip/FK mapping, LWW, equal-timestamp dirty rows,
  tombstones, cursors, first-connect decisions, replacement and coordinator
  phases. 214 tests pass.

## [1.5.0+27] — 2026-11-30

Push engine for dirty local rows.

- Added `SyncPushService`, which sends dirty rows in FK order (vehicles →
  drivers/customers → trips → payments/expenses → fuel → driver transactions →
  loans → installments → business settings → audit).
- Local integer foreign keys are translated to the parent row's `sync_id`;
  local ids, local photo cache paths, and sync bookkeeping never leave the
  device. Audit rows send `row_sync_id`, `occurred_at` and no local `row_id`.
- Only `business_name` and `opening_cash_paisa` settings sync. Theme,
  language, app lock and notification settings stay device-local.
- Mark-clean is guarded by `updated_at` (audit by `sync_id`) so an edit made
  during a push stays dirty for the next run. `SyncPendingCounter` powers the
  pending count without a network connection.
- Added a debounced Drift-update/app-resume `SyncScheduler` with offline/error
  states. It is built and tested here but deliberately not activated in the app
  shell until 1.5.1+28 adds the first-connect warning/replacement decision, so
  existing local books cannot be pushed into a populated cloud first.
- Added push-order/mapping/mark-clean/pending-count tests and scheduler tests.
  201 tests pass.

## [1.5.0+26] — 2026-11-30

Supabase sync tables and transport boundary.

- `supabase/schema.sql` now creates all 12 synced tables with `owner_id`,
  UUID primary keys matching local `sync_id`, `updated_at`/`deleted_at`
  tombstones, foreign keys, sync indexes, and owner-only RLS policies.
- Added `SyncEntity` and `SyncRemote` as the transport contract. The Supabase
  adapter validates the pull limit, requires a signed-in user, scopes reads to
  the owner, adds `owner_id` on every upsert, and converts `DateTime` values to
  UTC ISO-8601.
- `app_settings` uses a composite `(owner_id, key)` identity; every other table
  upserts by UUID `id`. Audit rows use `occurred_at` and `row_sync_id` because
  local integer row ids are device-specific.
- Added a fake-free contract test that reads `schema.sql` and checks every
  entity has a table, RLS policy, grants and sync index, plus adapter tests for
  signed-out and invalid-limit paths. 193 tests pass.

## [1.5.0+25] — 2026-11-29

Sync identity schema and backup compatibility.

- Schema v7 adds `sync_id` UUIDs, `dirty`/`synced_at` markers and `row_sync_id`
  to business and audit tables; `app_settings` gains timestamps; `sync_meta`
  stores the local pull cursor.
- Existing rows are backfilled with UUIDs in an additive migration; local
  integer IDs and foreign keys stay unchanged.
- Dirty triggers and audit linkage keep edited rows queued for sync. Backup and
  restore normalize old files, generate missing UUIDs, and clear `sync_meta`.

## [1.4.1+24] — 2026-11-27

Cloud backup upload, list, download and restore.

- Signed-in users can open **Cloud backups** from Cloud setup or Settings and
  upload a full JSON backup to `backups/<uid>/backup-<timestamp>.json`.
- The list is newest-first, with restore and delete actions. Restore downloads
  the file, runs the same validation as local restore, confirms with record
  counts, and creates the existing pre-restore snapshot before replacing data.
- Object names are restricted to `backup-*.json` without path separators, so a
  remote name cannot escape the user's Storage folder.
- Missing bucket/404 errors point back to the setup SQL. The old fake cloud
  switch is replaced by a plain "Share backup file" action and a real Cloud
  backups entry that appears only when signed in.

## [1.4.0+23] — 2026-11-22

Optional Supabase cloud setup (bring your own project).

- Settings → Cloud backup opens a setup screen for the user's own project URL
  and publishable/anon key. Secret and service_role keys are rejected.
- Credentials and the auth session live in Android Keystore-backed secure
  storage. A runtime `SupabaseClient` is created only when configured; normal
  offline flows never touch it.
- Email/password sign-in and account creation, including the email-confirmation
  path. Session refresh is persisted; sign-out clears only the session.
- "Copy setup SQL" bundles `supabase/schema.sql`, which creates private
  `backups` and `receipts` buckets with per-user Storage RLS.
- Connection errors explain paused free projects. The old cloud toggle is now
  honestly labelled "Share backup file" (plain JSON via the system sheet).
- Android: minSdk 24 (as specified), compileSdk 35, INTERNET permission for the
  optional cloud path.

## [1.2.4+22] — 2026-11-21

Separate receipt storage paths from device cache paths.

- Schema v6 adds nullable `expenses.photo_object_path` for the future Supabase
  Storage location; `photo_path` remains this device's local cache.
- Audit rows include both fields. Upload and syncing land in Part 4/5.

## [1.2.3+21] — 2026-11-21

Restore older backups after the schema v3–v5 changes.

- Legacy trip rows gain `refundedPaisa = 0`, derive `distanceKm` from the old
  odometer values, and clear placeholder zero odometers.
- Legacy fuel rows convert `litres` (REAL) to `litresCenti` and clear a zero
  odometer, so backups made before 1.2.x restore correctly.

## [1.2.2+20] — 2026-11-21

Exact litre storage (F8).

- Fuel litres move from `REAL` to integer `litres_centi` (hundredths of a litre);
  schema v5 converts existing rows with `round(litres × 100)`.
- Fuel forms parse litres with the shared two-decimal money parser, so the
  stored value, the displayed rate, and the input precision always agree.
- Fuel totals, rate, and consumption calculations use integer centi-litres;
  only display converts to `double`.

## [1.2.1+19] — 2026-11-21

Schema v4 data-integrity pass (F3–F6) and the dashboard refund reminder.

- Every DAO update and soft delete now advances `updated_at`, so a future sync
  cursor and last-write-wins have a real timestamp (F3).
- Active vehicle registration numbers are unique case-insensitively via a
  partial unique index; the vehicle form shows a friendly duplicate error
  before writing (F4).
- Schema v4 rebuilds financial tables with CHECKs: positive expense and payment
  amounts, positive fuel litres, non-negative loan/installment portions, and
  enum checks for vehicle/driver status and driver transaction types (F5, F6).
  Expense categories remain owner-extensible, so they only require non-empty.
- Dashboard shows a "refund due" banner for cancelled trips with money still
  to return (3.2a), linking to the trip list.

## [1.2.0+18] — 2026-11-21

Schema v3 and trip/fuel correctness (A22, A27, D1).

- Trips: `start_odo`/`end_odo` are nullable legacy readings; new trips store
  `distance_km`. Migration copies the old distance into `distance_km` and clears
  placeholder zeros. Fuel odometer is optional too.
- Trip form: distance replaces start/end odometer; advance > fare and fare below
  money already received are rejected. Cancelling a trip with money received
  opens a refund step (amount + date) stored on the trip; a refunded cancelled
  trip cannot be un-cancelled.
- Cash flow shows trip refunds as an outflow on the refund date; cancelled trips
  stay out of revenue and customer outstanding.
- Fuel: consumption uses the odometer gap between fills and the linked diesel
  expense amount for cost; no readings means no consumption figure.
- Schema: money checks, full index set created on fresh installs and upgrades,
  v1→v3 and v2→v3 migration tests. Text UUIDs (F1) deferred to a later schema
  version.

## [1.1.4+17] — 2026-11-21

Export rewrite (A31).

- Excel: money/count/rate cells are written as real numbers (int or double),
  not strings, so SUM and sort work. Bengali digits become ASCII in every cell;
  leading-zero identifiers stay text. Single-report export no longer leaves an
  empty `Sheet1`.
- PDF: totals row now has the same number of cells as the table (no shifted
  columns); page footer is numeric-only; title has a period + generated-date
  subtitle.
- Shared `ReportSheetData` model; removed duplicate class and unused imports.
- Schema unchanged (v2).

## [1.1.3+16] — 2026-11-21

Vehicle card redesign (U1) plus backup integrity fixes (D3, D4, D6).

- Vehicle card is compact: identity row (icon, reg no + type, chevron), one
  row of four metrics, one row of up to three expiry chips (`Ins 3d`,
  `Fit 20d`, `Tax 100d`). Falls back to a 2x2 metric grid under 340 dp or text
  scale above 1.3. Card height roughly halves; 360 dp golden and widget tests
  cover 3 chips, 0 chips, long names and text scale 1.5.
- Backups: README/About no longer claim encryption (plain JSON); cryptography
  is marked as planned.
- Restore writes a real full pre-restore snapshot instead of an empty `{}`.
- Schema unchanged (v2).

## [1.1.2+15] — 2026-11-21

Part 2A-3: backdating, loan interest, and money validators.

- Receive payment, pay salary, give advance, and driver loan now show a date
  picker defaulting to today; backdated rows use the picked business date.
- Pay Salary recomputes salary earned/paid and advance outstanding as of the
  selected date; both salary_paid and advance_deducted rows share that date.
- Loan installment form suggests interest from the annual rate and days
  (`principal * rateBps * days / (10000 * 365)`, rounded to paisa, clamped at
  zero); the suggestion is editable and never forced. Outstanding is reloaded
  as of the selected date and clamped at zero in the DAO.
- Installment, driver loan, and give advance forms use `parseMoneyInput` /
  integer paisa instead of `double.tryParse`; Bengali digits are accepted.
- Overpayment credit remains visible as customer credit (A25 evidence test
  added: ৳12,000 paid on a ৳10,000 trip leaves ৳2,000 credit).
- Schema unchanged (v2).

## [1.1.1+14] — 2026-11-18

Part 1B: reports across time, salary catch-up, expiry consistency and van cash
reconciliation.

- Salary accrual catches up every missed month and prorates the joining month by
  inclusive calendar days; soft-deleted accruals are not recreated and future
  joins accrue nothing. Inactive drivers are not backfilled (no left-date column).
- Expiry dates use one date-only `daysUntil` helper: a document is valid through
  its expiry day (`0`), and only a negative value is expired, on cards, detail,
  dashboard strip and reports.
- Vehicle P&L honours an arbitrary date range and vehicle filter, shows revenue,
  expenses, operating profit, loan interest and net profit per van (7 columns
  plus totals), and includes sold/retired vans with activity in range.
- Trip Register totals count only billable (completed, non-deleted) trips while
  cancelled/pending rows stay visible; the selected end day is fully included.
- Dashboard lists every active van plus sold/retired vans with activity, labels
  the vehicle figure "Van net cash", and shows a localized unallocated-cash row
  so `sum(van net cash) + unallocated = global cash`.
- Cash Flow report verified (A14): opening cash and separate lines for driver
  salary, advances, driver loans and vehicle loan installments; range filter
  reloads the figures.
- Documented the A35 decision: vehicle-loan principal is not treated as a cash
  receipt because van purchase is not tracked.
- Schema: unchanged (v2).

## [1.1.0+13] — 2026-11-14

Part 1A accounting truth core.

- Cash is now opening cash + all receipts − all payments, with period
  opening/closing; trip advances and driver loan repayments count as receipts.
- Customer outstanding uses completed fares minus advances and payments, and
  clamps per customer. Overpayments and pending/cancelled advances show as
  separate customer credit.
- Customer and driver ledgers use prior activity for their opening balance and
  show trip advances (customer) and advance deductions (driver).
- Driver salary pending subtracts earlier advance deductions; driver balances
  include loans and opening balances with the correct sign.
- Dashboard profit is net of salary earned and loan interest, with operating
  profit broken out separately.
- Cash Flow report recomputes from its selected date range.
- Schema: unchanged (v2).
