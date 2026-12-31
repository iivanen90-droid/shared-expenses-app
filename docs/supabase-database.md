# Supabase database and offline support

Tasks: [initial database support](https://trello.com/c/W1fh5dpL), [group sharing](https://trello.com/c/RaRjk0vK).
Research checked on 2026-11-18 for the locked `supabase_flutter` 2.18.3 SDK.

## Offline decision

Keep ObjectBox. Supabase Flutter database requests use the remote PostgREST API.
The database API does not provide an ObjectBox-equivalent persistent local store,
offline write queue surviving process death, or automatic reconciliation of local
writes after reconnecting. This conclusion follows from the documented SDK APIs
and Supabase's separate offline integration guidance; session persistence is not
database persistence.
The SDK's `stream()` retains its current result in memory for a live subscription;
that is not a durable cache and does not survive process restart.

| Capability | Supabase Flutter SDK | Current application |
| --- | --- | --- |
| Remote SQL reads and writes | Yes, through PostgREST/RPC | Generic core wrapper |
| Live row updates | `stream()` combines an initial query with Realtime | Not enabled here |
| Durable local database/cache | Not supplied by the database API | ObjectBox retained |
| Writes with no connection | No durable SDK database queue | Save locally; mark remote write unconfirmed |
| Queue restored after app restart | Not supplied by the database API | Personal snapshots and shared changes persist in ObjectBox |
| Automatic local/remote reconciliation | Not supplied by the database API | On Home subscription and local personal changes |

Official references:

- [Flutter database reads](https://supabase.com/docs/reference/dart/select),
  [writes](https://supabase.com/docs/reference/dart/insert), and
  [RPC](https://supabase.com/docs/reference/dart/rpc).
- [Flutter stream](https://supabase.com/docs/reference/dart/stream) describes
  PostgREST plus Realtime; it does not document durable offline delivery.
- [Supabase's Brick tutorial](https://supabase.com/blog/offline-first-flutter-apps)
  adds SQLite caching and a retry queue through **Brick**, a third-party package.
  These are integration capabilities, not native Supabase Flutter guarantees.
- [PowerSync's Flutter documentation](https://docs.powersync.com/client-sdk-references/flutter)
  describes another third-party local SQLite/sync stack. It requires a separate
  architecture/service assessment, including cost and data access. Neither Brick
  nor PowerSync is installed or enabled by this change.

## Initial data flow (before group sharing)

`RemoteDatabase` in core provides filtered reads, inserts, filtered updates/deletes,
and RPC calls. It uses the same initialized Supabase client/session as auth; it
never initializes a second client. Failures contain only safe kinds, not server
messages, row values, keys or URLs. Calls time out after 15 seconds. A timeout
cannot prove rollback: the server may have committed before the response was lost.
Update/delete require filters to prevent accidental unfiltered mutations.

The Home repository saves a group to ObjectBox **before** any remote request.
A UUID is generated once and stored as `stableId`; the server's group `id` is
exactly this UUID. The integer ObjectBox ID remains a device-local routing key.
Existing records receive UUIDs on opening without changing their numeric IDs,
participants or ownership. Opening Home while signed in binds unowned personal
groups and their existing operations to that account locally. This does not call
the initial creation RPC for those groups.

For a newly created group, capture the signed-in owner's ID before local saving.
Send the group and ordered participant names in one `create_expense_group` RPC.
The server derives access from `auth.uid()`, rejects a mismatching owner, and
commits the group and participants atomically. Repeating an identical UUID and
payload returns that same group; a changed payload with that ID conflicts instead
of overwriting existing data. Participants use `(group_id, position)` as their
stable creation identity. They are names, not invited accounts.

Home shows local-only, uploaded, or unconfirmed status. A remote error preserves
the local group and gives a localized notice. The persisted `pending` state also
displays as unconfirmed after a crash. An uploaded badge means the initial group
and participant transaction was acknowledged, not ongoing synchronization.

## Local queue (Trello #45, part 1)

Home filters groups by the active account, preferring the local membership
account for shared groups. Guests see only unowned groups. Changing accounts
hides previous groups without deleting their records. The category catalog is
device-wide. Category removal fails if it would rewrite another account's expenses
or change a frozen publication.

ObjectBox stores one pending change ID per personal group. A group or participant
edit, an expense, a transfer or unlinking a category replaces the ID in the same
transaction as the change. The group and its operations hold the current data.
A reply can clear only the version it acknowledges. Older owned groups are queued
once on upgrade because the original creation RPC did not upload later changes.
Guest groups stay off the queue until claimed. Pending Share publications use the
existing retry flow below.

## Initial server migration

This branch includes the current authentication implementation from PR #28 and
uses its single initialized client. PR #29 must be merged after #28, but its
integrated branch can be tested against the development project before either PR
is merged. Apply
`supabase/migrations/20261118140000_expense_groups.sql` once to the **development**
project using Supabase SQL Editor or an authorized migration runner. It creates
new tables, indexes, constraints, owner-only RLS policies and an invoker RPC.
No existing application data is removed. Never paste database passwords, Google
client secrets, access tokens, or service-role/secret keys into source or PRs.
The app continues to use the ignored URL/publishable-key configuration from auth.

Enable the Data API for the public schema if it was disabled at project creation.
Tables grant no access to `anon`; enabling the API alone is not a substitute for
these RLS policies. Test the migration before uploading real participant names.
The owner cannot be changed with a table update. No sharing policies are added.
See [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)
and [invoker functions](https://supabase.com/docs/guides/database/functions).

Run `node tools/test_supabase_schema.cjs` after installing `@electric-sql/pglite`
in a temporary folder and setting `PGLITE_MODULE` to its absolute module path.
This test uses isolated PostgreSQL WASM with mocked Auth roles/UIDs, not a live
Supabase project. It validates RLS for two users and anon, atomicity and replay.
Live deployment, PostgREST schema exposure, and end-to-end tests with two real
development users still require a configured development project.

## Group sharing (Trello card 44)

After the initial migration, deploy
`supabase/migrations/20261220114000_group_sharing.sql` to the development project.
Deploy the public, redirect-only Edge Function with `supabase functions deploy group-invite`.
Its configuration disables gateway JWT verification for the redirect endpoint only.
It never reads or writes database data. Invitation tokens remain in the URL fragment,
so the redirect request contains only the application flavor. The mobile app accepts
its own project and flavor; the Join form also accepts the generated link.

On first Share, the application explicitly claims an unowned local group for the
signed-in account, freezes local mutations during publication, and uploads the latest
group, stable participant keys and existing operations in one server transaction.
The same group UUID and operation UUIDs make retries safe. A previously owned group
cannot be claimed by a different account. A failed or uncertain publication can be
retried from Share. Local records are retained. The shared group metadata is cached
only for the authorized account and is hidden at sign-out.

Shared groups use online authoritative operations; the Home list initially fetches
memberships and the group screen refreshes data from the server when opened or using
Refresh. Members can record expenses and transfers online, while only the owner can
edit shared group metadata and manage invitations. Balances and Insights use shared
operations and stable participant keys. Category labels are captured on the server;
the local category catalog is not a shared configuration. See part 2 below for offline writes and replay.

The owner may create a general link that appends a new participant, or target an
unclaimed existing participant key. The recipient previews the group and explicitly
confirms. A target is never chosen by name. Invitation tokens expire after seven
days and all active invitations can be revoked. Membership is unique by account and
participant key. Existing membership remains valid after token expiry or revocation.
Server reads are restricted to members; direct shared writes are restricted to RPCs.

Test both Android and iOS with separate signed-in development accounts after
deploying the migration and function. Confirm that opening the HTTPS redirect in
a messenger launches the installed flavor; copying the link into Join is also
supported. Test a local-only group with prior expenses, a targeted invitation,
a new participant, a revoked/expired link, and refresh after another member adds
an expense. Run `node tools/test_supabase_schema.cjs` using the temporary PGlite
module as described above to verify both migrations and sharing rules.

## Server reconciliation ([Trello #45](https://trello.com/c/P7qu9ESd), part 2)

Apply `20261230071846_group_sync.sql` after the two previous migrations before
using this client. Keep `group_sharing_private` out of the Data API exposed
schemas. Run `node tools/test_supabase_schema.cjs` with PGlite as described above.
Apply `20261230071848_operation_validation.sql` after the preceding migrations.
The script runs the migrations and the sharing and synchronization fixtures
in an isolated database. It never connects to a live project.

The Home subscription starts a pass for the signed-in account after guest
adoption and requests another pass on new personal change IDs. The production
client uses `list_personal_groups` and `sync_personal_group` instead of the
original creation-only RPC. Each pass reads full personal snapshots. Only newer
revisions replace clean local state. The group, participant keys and ordered
operations are applied in one ObjectBox transaction. Operation omissions
represent deletions. A null snapshot is an explicit group deletion, and the
server retains a tombstone. Local update/delete methods are data-layer entry
points. This change adds no new editing or deletion screens.

The server checks the account, group owner, group type and base revision under
the same lock as publication. A change UUID identifies a retry. The client
records the in-flight UUID so a lost response can be recognized even after
another offline edit. If two devices change the same revision, the first
accepted snapshot remains authoritative. An incompatible local change stays
pending for explicit reconciliation. Never resolve this by clearing ObjectBox.
Publishing a stale personal version is rejected.

Membership refresh replays pending owner edits before shared operations.
The client stores the last downloaded operation list and queued additions
per membership. Cached values are available on connection failure. A successful
membership list that no longer includes the group hides it and clears its
downloaded operation cache. An operation UUID prevents replay duplicates.
Existing shared permissions remain in force. Shared operations remain append-only.

### Realtime and verification

Apply `20261230071847_group_sync_signals.sql` after the personal sync migration.
The project must have a `supabase_realtime` publication. Subscribers receive
account-scoped invalidations and reload through the existing authenticated RPCs.
No group names or amounts are sent through the signal table.

Home reconciles on startup, resume, reconnect and local changes. Failed passes
retry after 5, 10, 20, 40 and then 60 seconds. While the feed is unavailable,
a successful HTTP pass schedules another check in one minute. Accepting a
server version replaces only the confirmed pending edit. A shared edit with
queued operations stays local to avoid discarding participant references.

Run `node tools/test_supabase_schema.cjs` with PGlite to check trigger delivery
to the correct rows and RLS. This does not exercise WebSocket delivery.

For concurrent joins, run `python tools/test_concurrent_joins.py` as a non-root
user with PostgreSQL 16 (`initdb`, `pg_ctl`) on PATH and Python 3.11 with
`psycopg[binary]==3.2.13`. The test starts a disposable loopback cluster and
uses two authenticated sessions to join each other's groups. It checks both
memberships and signal versions for groups created before and after the migration.

Test in a development project on two devices with
different accounts and with one account on both devices. Include airplane mode,
restart, account switching, revoked membership and simultaneous changes.
Full snapshot transfers should be measured on large groups before rollout.
