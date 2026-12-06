# P0 Runtime B — Atomic booking reservations

> Historical pinned handoff. Its bucket-exclusivity policy is superseded by
> the owner's approved exact half-open interval policy; see
> [current state](CURRENT_STATE.md) and the
> [reservation source handoff](../tests/RuntimeReservation/README.md).

**Status:** source-only implementation and synthetic SDK tests are present in
this workstream. No Dataverse reservation table or alternate key has been
created, no operation has been wired to this store, and no runtime guarantee
or production booking capability is claimed. `ReservationStoreSettings`
defaults to disabled and requires explicit schema approval and a writer
identity. Existing booking, manual scheduling, `IsOperational`, and security
gates remain unchanged.

## Scope and provenance

This work owns only
[`ReservationStore.cs`](../solutions/CandidateCore/BookingRuntime/ReservationStore.cs),
[`RuntimeReservation`](../tests/RuntimeReservation/RuntimeReservation.Tests.csproj),
and this document. The working branch started at `5f3b278` on the `main`
baseline `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`; the required PR #48 tree
(`3052cabcb032c3231e811e3e1fa083ebabd394e0`) was inspected and validated in a
separate detached worktree. The new source is an incremental, independent
delta; it does not copy or edit PR #48 files. Proposed call sites below are
handoff requirements, not implemented wiring.

The PR #48 offline workflow was `action_required` with zero jobs while approval
was pending. It was not waited on or bypassed.

## Implemented offline contract

`DataverseReservationStore` uses only `IOrganizationService` and requires an
ambient Dataverse transaction, the configured integration writer, the
initiating actor, `Enabled`, and `SchemaApproved`. It validates the persisted
schedule’s Candidate, Round 1, TA and Room logical identities, owner, UTC
interval, mode, booking operation/fingerprint/scope, and expected status.
Manual schedule requests use the same internal boundary and must be validated
by their existing server operation before calling it.

Acquisition creates one exclusive Candidate/Round 1 claim and one claim for
each 15-minute UTC bucket occupied by the TA and (when applicable) Room.
Candidate and resource keys use disjoint canonical identities, for example
`CAND-<candidate-guid>-R01`, `TA-<ta-guid>-<utc-ticks>`, and
`ROOM-<room-guid>-<utc-ticks>`. The claims are created in ordinal key order.
Exact replay for the same operation returns only when the complete active
claim set and its schedule/actor/scope/fingerprint bindings match. A competing
claim fails closed. A duplicate-key fault from Dataverse is converted to the
safe `RESERVATION_CONFLICT` code; callers must allow the exception to escape
so the existing transaction rolls back the intent/schedule, receipt, and all
partially created claims together.

There is no process-local lock. The cross-instance guarantee depends on the
Dataverse unique alternate key being active and on all participating booking
and manual schedule operations calling this boundary in the same transaction.
Availability queries and Graph free/busy checks do not reserve a slot.

The Online path requires a TA but no Room claim. Offline and manual scheduling
require a Room. Intervals must be UTC, positive, aligned at both ends to a
15-minute boundary, and within the configured maximum (which is itself
bounded to 24 hours). Unsupported Round values, malformed resource references,
and mismatched actor/scope/operation bindings are rejected.

Release updates each claim’s unique active key to a unique tombstone key in
the same transaction, retaining the original key and an auditable release
reason, time, actor, and correlation. `ProvenNoExternalEvent` is accepted only for a persisted `Requested` or
`Failed` state with no event ID, a persisted `Withdrawn` schedule status, and
the matching Candidate-scoped request/outcome receipt. The trusted booking
outcome path must reserve `Failed` for a definitive absence proof; timeouts,
ambiguous creates, `Indeterminate`, and `ReconciliationRequired` retain every
claim. `ConfirmedCancellation` requires a persisted Cancelled schedule and a
matching Candidate-scoped cancellation receipt; when a provider event ID
exists, that receipt must represent confirmed external cancellation and a UTC
`os_sr_intv_xcxat` timestamp must be present. The
`ConfirmBookingCancellation` receipt action and `Withdrawn` status value are
proposed integration dependencies, not existing or approved runtime
components. Manual cancellation can use the existing `CancelRound1` receipt
only when no managed provider event exists. Confirmed bookings retain their
claims. These checks do not prove the absence of events created or changed by
external actors.

The standalone harness links the actual reservation source. Its in-memory
Dataverse double simulates alternate-key arbitration, separate transaction
contexts, and ambient transaction rollback for deterministic tests; this is
not a Dataverse emulator and does not establish database isolation, active
alternate-key state, plug-in registration, or production correctness.

## Proposed schema and ALM prerequisites — not approved or provisioned

Use the proposed `os_sr_bkrs` table name (`bkrs` = booking reservation). The
following names are exact proposals for Workstream E review. Add `bkrs` to the
shared abbreviation dictionary only through the integration lead’s approved
documentation update. No schema change is made by this workstream.

| Proposed column | Type / constraints | Use |
|---|---|---|
| `os_sr_bkrs_nm` | Required Text(36), primary name | Random nonpersonal row identity |
| `os_sr_bkrs_key` | Required Text(128), unique alternate key `os_sr_bkrs_ak_key` | Active canonical lock key; changed to a unique `REL:` tombstone on safe release |
| `os_sr_bkrs_origkey` | Required Text(100) | Immutable canonical Candidate/Round or resource/bucket key |
| `os_sr_bkrs_opid` | Required Text(36) | Stable operation identity; booking operation GUID or manual schedule GUID |
| `os_sr_bkrs_sch` | Required lookup to `os_sr_intv` | Schedule row bound to every claim |
| `os_sr_bkrs_cand` | Required lookup to `os_sr_cand` | Candidate identity |
| `os_sr_bkrs_ta` | Optional lookup to `os_sr_ta` | TA identity on TA-bucket rows |
| `os_sr_bkrs_loc` | Optional lookup to `os_sr_loc` | Room identity on Room-bucket rows |
| `os_sr_bkrs_actor` | Required lookup to `systemuser` | Initiating actor, distinct from writer identity |
| `os_sr_bkrs_scop` | Optional Text(36) | Authorized Candidate scope binding |
| `os_sr_bkrs_hash` | Required Text(64) | Request fingerprint |
| `os_sr_bkrs_src` | Required Text(16) | `Booking` or `ManualSchedule` |
| `os_sr_bkrs_kind` | Required Text(12) | `Candidate`, `TA`, or `Room` |
| `os_sr_bkrs_mod` | Required Text(8) | `Online` or `Offline` |
| `os_sr_bkrs_rnd` | Required Whole Number | Logical Round number (`1`) |
| `os_sr_bkrs_bkt` | Optional DateTime (UTC) | Resource bucket start; absent for Candidate/Round claim |
| `os_sr_bkrs_strt` / `os_sr_bkrs_end` | Required DateTime (UTC) | Requested interval |
| `os_sr_bkrs_relat` | Optional DateTime (UTC) | Safe release time |
| `os_sr_bkrs_relrsn` | Optional Text(24) | `ProvenNoExternalEvent` or `ConfirmedCancellation` |
| `os_sr_bkrs_relcor` | Optional Text(36) | Release proof correlation |
| `os_sr_bkrs_relby` | Optional lookup to `systemuser` | Actor performing the release |

`os_sr_bkrs_ak_key` is the single required, non-null unique alternate key.
Its values are disjoint canonical strings: Candidate/Round 1, TA plus resource
GUID plus UTC bucket ticks, or Room plus resource GUID plus UTC bucket ticks.
This keeps every row indexed without relying on nullable alternate-key
components. Safe release moves the indexed value to
`REL-<operation-guid>-<original-key>`; the original unique identity remains
available in `os_sr_bkrs_origkey` for audit and replay checks.

Proposed table posture is OrganizationOwned and audit-enabled, with deletes
and cascaded deletes disabled. Only the approved server operation identity
should receive Read/Create/Write for this table; no end-user, Console, Flow, or
general connector access is proposed. Do not grant Delete to the runtime
writer. Candidate, TA, Room, and Schedule relationships should restrict
deletion. Audit retention, exact role/privilege assignment, writer identity,
key activation, and schema migration remain dependencies/open decisions; no
tenant configuration is assumed.

Before any future enablement, Workstream E must approve and create the schema,
confirm the alternate key is Active, and backfill/reconcile all existing active
and proposed schedules into claims. Any duplicate Candidate/Round or resource
bucket must block enablement pending an approved resolution. Historical,
uncertain, or externally managed events must not be silently discarded.
Rollback is to keep the runtime gate off; removal of rows, keys, or the table
requires a separate approved backup and dependency review.

## Exact integration handoff — do not wire in this workstream

The following are proposed call sites in the PR #48 baseline and remain
unmodified:

1. **Booking create:** call `Acquire` inside
   `BookingPersistenceStore.BeginOrRead`, after `service.Create(schedule)` and
   before `CreateReceipt`. Supply the new schedule ID, operation ID,
   resolved Candidate/TA/Room/scope, actor, mode, UTC interval, and the same
   request fingerprint. Let any conflict abort the transaction.
2. **Manual create:** call the same store from
   `DataverseStore.CreateRound1Schedule` after its schedule `Create` returns
   the schedule ID and before readback/commit. Use the schedule ID as the
   stable manual operation ID, and derive the request fingerprint from the
   already-authorized actor, scope, Candidate, references, mode, and interval.
3. **Manual Proposed promotion:** in
   `DataverseStore.UpdateRound1Schedule`, after fresh availability and
   reference validation and before the Proposed-to-Active update, call
   `Acquire` with the same stable schedule operation ID. This is an exact
   replay, not a second reservation.
4. **Safe release:** call `Release` only after the authoritative operation
   has persisted the safe terminal state and matching Candidate-scoped
   operation receipt in the same transaction. For manual cancellation, the
   exact proposed hook is in `Operation.Execute` after
   `store.CreateReceipt(request, result)` for `CancelRound1`, before the
   transaction commits; `UpdateRound1Schedule` itself runs before that receipt
   exists. For booking, `Failed` must mean a provider lookup/readback proved no
   event and the schedule must be Withdrawn; for event-backed cancellation,
   persist Cancelled, a `ConfirmBookingCancellation` receipt, and
   `os_sr_intv_xcxat` after provider cancellation confirmation. That
   cancellation receipt action is a proposed seam; no such action is
   registered. For manual schedules, only a confirmed Dataverse `CancelRound1`
   receipt with no managed provider event qualifies. Do not release for an
   uncertain external result.
5. **Reschedule:** a proposed replacement must not release the old
   Candidate/Round claim before the replacement is safely committed. The
   reservation transfer/reuse policy requires integration-lead review; this
   workstream does not invent or implement it.

Do not alter `DataversePlugin.cs`, existing manual scheduling, booking
registration, `IsOperational`, B1/B2, or security gates as part of this
handoff.

## Validation and non-claims

The source-linked synthetic suite covers Candidate/Round conflict across
distinct operation IDs, overlapping TA and Room buckets across Candidates,
separate contexts interleaved before commit, deterministic acquisition order,
partial rollback, exact replay, online without a Room, shared manual/booking
reservations, UTC/alignment and identity validation, safe release/retry,
cancellation confirmation, and retention after uncertain outcomes. Results
are reported from the exact
commands run in the implementation handoff:

| Command | Result |
|---|---|
| `dotnet run --project tests/RuntimeReservation/RuntimeReservation.Tests.csproj` | Exit 0; 39 assertions |
| `dotnet run --project tests/RuntimeReservation/RuntimeReservation.Tests.csproj` (run from the isolated PR #48 overlay) | Exit 0; 39 assertions |
| `dotnet run --project tests/BookingPersistence/BookingPersistence.Tests.csproj` (exact PR #48 worktree) | Exit 0; 80 assertions |
| `node --test tests/CandidateConsoleBookingApi.test.cjs tests/CandidateConsoleBookingContext.test.cjs` (exact PR #48 worktree) | Exit 0; 12/12 |
| `node --test tests/CheckCalendar.Integration.test.cjs` (exact PR #48 worktree) | Exit 0; 13/13 |
| `node --test tests/CandidateConsoleScheduling.test.cjs` (exact PR #48 worktree) | Exit 0; 40/40 |

These are synthetic/offline checks, not live runtime acceptance. The separate
PR #48 workflow remained approval-gated and was not used as a test substitute.

No Dataverse, PAC, tenant, Graph, or Flow access occurred. No table, key,
privilege, plug-in, operation wiring, deployment, or migration was performed.
