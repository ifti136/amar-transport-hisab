# Decisions

## Release signing and secret policy (2026-12-06, 1.6.0+31)

**Decision:** Release APKs are signed with a dedicated PKCS12 release keystore,
never with the Android debug key. `android/app/build.gradle` loads
`android/key.properties` and uses the release signing config. A release task
without `key.properties` fails with a clear Gradle error; debug builds are
unaffected. The keystore and properties are gitignored and must never be
committed. The working copy is `android/app/release-keystore.jks` +
`android/key.properties`; a backup is kept outside the repository under
`~/.config/transport-hisab/release/` with directory mode `700` and file mode
`600`. The keystore password and the keystore file should also be kept in
separate safe locations (for example a password manager and an offline copy).

**Why:** A debug-signed build cannot be upgraded in place by a release-signed
build, and losing the release key blocks all future in-place updates. Failing
closed prevents an accidental debug-signed artifact from being published as a
release. Keeping secrets out of the repo and out of logs protects the signing
identity.

## Audit-log retention (D5) deferred (2026-12-06, 1.6.0+31)

**Decision:** Audit-log retention/compaction remains deferred. The audit log
stays append-only and complete for now.

**Why:** A safe retention feature has to delete remote audit rows as well as
local ones and must preserve tombstones so another device cannot re-pull or
resurrect deleted history. That needs a remote deletion/tombstone design and
probably a schema or sync change, which is unsafe to mix into a
release-stability phase. D5 stays open for a future phase.

## Receipt objects and local photo paths (2026-12-03, 1.5.1+29)

**Decision:** Receipt photos are uploaded to the private `receipts` bucket after
a successful table sync, never inside the push loop. The object path is
`<owner>/expenses/<expense.sync_id>/<file-version><ext>`, where the version is
the local file's modification time. Uploads are idempotent (`upsert: true`);
old objects are retained when a photo is replaced or removed. Uploads are
capped at 10 per pass and a failed, missing, oversized or outside-folder file
never aborts the table sync.

A write-back sets `photo_object_path`, `updated_at` and `dirty = 1` only if the
row still has the same `updated_at` and `photo_path`, no object path, and is not
deleted. The resulting dirty row pushes the object path in the next sync run.
`photo_path` stays device-local and is never pushed. A pull keeps the local
`photo_path` only when the remote object path is unchanged; otherwise it clears
it so another device cannot show a stale image. Display prefers a managed local
file and otherwise downloads on demand into a separate `receipts_cache/`, not
`photo_path`, so caching never makes the row dirty or interferes with orphan
cleanup.

**Why:** photos are large and optional, so they must not delay or break expense
sync. Versioned paths make retries idempotent without destroying audit history.
Conditional write-back avoids a race overwriting a newer edit. Keeping local
paths device-specific respects restored databases and cross-device replacement.
On-demand downloads avoid unbounded background traffic in the list.

## Sync pull cursor and first-connect replacement (2026-11-30, 1.5.1+28)

**Decision:** `SyncPullService` pulls parents before children and stores one
inclusive `updated_at` cursor per entity in `sync_meta` (UTC). Remote UUIDs are
resolved to local integer FKs; a local dirty row with a newer or equal
timestamp wins, otherwise a newer/equal clean row accepts the remote copy.
Remote `deleted_at` rows become local tombstones; audit rows are insert-only.
The owner token is `<project-url>|<user-id>`, and changing it clears all sync
bookkeeping. A local-only first push writes a pending marker before uploading;
if the upload fails partway, the next attempt finishes the local push instead
of seeing the partial cloud rows as another device's books. Pull cursors keep
the remote sub-second timestamp, and a run that cannot advance past one
timestamp or exceeds the page cap aborts rather than silently dropping rows.

First connect has four outcomes: empty/empty is ready; local-only pushes local;
cloud-only replaces local; both populated shows a non-dismissible warning.
Confirmation fetches every remote table first, then deletes local business and
audit rows children-first and inserts the cloud copy in one transaction.
Device-local settings are kept. Cancelling leaves sync paused; **Sync now** in
Cloud setup re-runs first connect. The automatic scheduler is activated only
after a ready first-connect and pulls before it pushes. Table updates made while
a run is active are ignored; after a successful push, remaining dirty rows
request one more run. This stops pull boundary re-fetches from rescheduling the
scheduler forever.

**Why:** the owner's rule is that cloud replaces local only after an explicit
choice, while an empty cloud must not lose the local books. Fetch-then-replace
means a network failure cannot leave a half-empty local database. Inclusive
cursors may re-fetch the boundary second, but LWW makes that idempotent. A
project/user token prevents a cursor from one cloud being reused against
another and skipping rows.

## Sync push and first-connect ordering (2026-11-30, 1.5.0+27)

**Decision:** `SyncPushService` pushes dirty rows in a fixed parent-before-child order and marks a row clean only after the remote upsert succeeds. A mark-clean update also requires the row's `updated_at` to be unchanged (audit rows use `sync_id`, because audit rows are immutable), so an edit made while a push is in flight stays dirty. Only `business_name` and `opening_cash_paisa` are pushed from `app_settings`.

`SyncScheduler` (debounced Drift updates plus app resume) was built and tested in 1.5.0+27. 1.5.1+28 activates it only after the first-connect choice between an empty cloud, a populated cloud, and local-only books.

**Why:** A push on sign-in or app start would upload all migrated local rows before the first-connect decision could run. If the cloud already held another device's books, the remote would become a mix of both before the owner saw the warning, and the later "cloud replaces local" step would leave the pushed local rows behind. Keeping the engine ready but inactive preserves the owner's rule that the cloud replaces local only after an explicit choice.

## Sync identity and remote schema (2026-11-30, 1.5.0+25/+26)

**Decision:** Local integer primary keys and foreign keys stay unchanged. Each business row and audit row gets a client-generated `sync_id` UUID; the remote primary key is that UUID. Remote tables carry `owner_id uuid default auth.uid()` and owner-only RLS. `updated_at` is the last-write-wins and pull-cursor timestamp; `deleted_at` is a tombstone. `app_settings` uses a composite `(owner_id, key)` identity because its local primary key is the setting key, not a UUID. Audit rows push `row_sync_id` and `occurred_at`; the local integer `row_id` is device-specific and never leaves the device. The `SyncRemote` interface takes rows in remote column names; `SupabaseSyncRemote` adds the signed-in owner id and converts `DateTime` values to UTC ISO-8601.

**Why:** Keeping local integer IDs avoids a risky rewrite of every DAO, FK and test. UUID `sync_id` gives cross-device identity and survives restore. Owner-only RLS plus explicit `owner_id` on upsert prevents a stale or malicious row from writing into another owner's books. The composite settings key matches the existing local table and lets business settings sync without inventing a synthetic UUID per key.

## Per-van cash and outstanding labels (2026-11, revised Part 1B)

**Decision:** The per-van figure is named **Van net cash** (formerly "Net cash (all time)") and the outstanding figure stays **Trip outstanding (all time)**. Both are computed by `computeVanMetrics()` in `lib/domain/accounting/van_metrics.dart` and documented in `docs/ACCOUNTING.md` §2.x.

The dashboard also shows a localized **cash not attached to a live van** row so the owner can see that:

```
sum(Van net cash for listed vans) + unallocated cash = global cash
```

**Why:** The values are attributed to one van only; they exclude global opening cash, driver salary/advances/loans, customer opening balances and cash attached to soft-deleted vehicles. Calling either a "balance" would falsely imply they reconcile with the dashboard's global `cashBalancePaisa` / `totalOutstandingPaisa`; the explicit unallocated row makes the reconciliation instead of hiding it.

## Monthly salary accrual trigger and catch-up (2026-11, revised Part 1B)

**Decision:** Monthly salary accrual runs from `_AppLockOverlayState` (app start + `AppLifecycleState.resumed`) through `salaryAccrualTriggerProvider`, and again before `PaySalarySheet` loads its totals. `SalaryAccrualService.ensureMonthlySalaryAccrued` now loops every month from the driver's joining month to the current month. The joining month is prorated by inclusive calendar days via the shared pure `salaryForMonth` helper; later months are full salary. The existence check includes soft-deleted rows and runs with the audited insert inside one Drift transaction, so concurrent triggers cannot double-accrue and a deliberate deletion is not recreated. A driver whose joining date is in the future (month or day) accrues nothing.

**Why:** The trigger previously had no observer, so `salary_earned` rows were never written; the earlier version also only accrued the current month at full salary. Historical catch-up and joining-month proration are now deterministic and idempotent.

**Known limitation:** only active drivers are accrued. There is no driver left-date column, so an inactive driver's missing months cannot be prorated or bounded and are deliberately not backfilled. A future schema change can add a left date.

## Manual sync and refresh boundary (2026-12, 1.5.1+30)

**Decision:** The user-facing sync button calls `SyncCoordinator.syncNow()`, which delegates to `SyncScheduler.syncNow(runAfterRun: false)`. Automatic debounce/resume runs keep `runAfterRun: true`, so receipt uploads stay best-effort and never gate the button. Last-successful-sync time is stored per owner in `sync_meta` and is written only when the push status is `synced` with zero pending rows. `sync_meta` writes are filtered out by both the scheduler's table-update listener and `DataRefreshGate`.

**Why:** A manual sync that waits for receipt uploads looks hung on a slow connection, and a sync-state write that re-triggers the scheduler would create an endless push loop. Persisting the timestamp per owner means signing into a different project/user cannot show another account's sync time.

## A35: vehicle-loan principal is not cash in (2026-11)

**Decision:** Option (a) — keep the current cash treatment. Vehicle-loan principal received is **not** a cash receipt. Only loan installments are cash out; principal is never an operating expense.

**Why:** Van purchase is not tracked, so a loan disbursement would have no matching outflow and would make cash look artificially higher. The limitation is documented in `docs/ACCOUNTING.md` §2.8/§2.10 and closed as a deliberate decision.
