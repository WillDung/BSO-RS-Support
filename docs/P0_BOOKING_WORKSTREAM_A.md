# P0 durable booking persistence — Workstream A

**Status:** Offline Candidate Core source and SDK-fixture tests only. No booking API is registered or dispatched; no schema has been registered or deployed; no Flow, provider call, calendar event, invitation, or Candidate business write was made. Booking remains disabled, `IsOperational=false`, and Manual Scheduling is unchanged.

**Combined-source continuation (2026-12-03):** the Availability Query coordinator
now defines a versioned claim DTO carrying actor/scope/operation/version/
fingerprint/reference data and can replay a mapped terminal receipt without
provider work. This does not change the persistence boundary described below:
Candidate Core still exposes only its operation-ID claim method, has no adapter
validating the V2 fields, and has no production outcome-provenance binding.
There is no approved cross-assembly API/service composition.

## Baseline and scope

- The owner-authorized source pin is PR #36 head `02d14878582b0cc04e3703a5e5573a5681848fc0`, based on `main` `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`. Its coordinator and lifecycle signatures were read from that exact GitHub revision.
- **Actual local worktree base:** `48d915923aea78ad99627f17514a1d079faf345e`. This checkout did not contain the PR #36 commit object or its booking source files; no PR #36 patch was copied into tracked files. PR #36 source is a verified remote dependency reference, not a local worktree overlay. The changes here are incremental to the actual local base and still require an exact-PR36 integration build before merge.
- The prior lifecycle plan at `d3d6af69f5e36fb326487966b42adbaae8118d13` identifies `RequestRound1Booking` and `RecordBookingOutcome` as proposals and preserves separate manual scheduling. Its unresolved decisions remain unresolved; the offline implementation does not approve or enable them.

## Local implementation

`DataverseStore.CreateBookingPersistenceStore` creates an internal SDK-backed persistence boundary that composes the existing `IOperationStore` transaction and Candidate-read checks. It does not change `IOperationStore`, `ActionRequest`, the Candidate action allowlist, or the PR #36 coordinator.

The boundary:

1. Requires an in-transaction plug-in context with matching `UserId` and `InitiatingUserId`.
2. Gets the Candidate through the existing guarded store, checks `Waiting Manual Scheduling` and the supplied row version, and asks a server-side `IBookingContextResolver` for Candidate, TA, room, career, CV, and optional scope. It validates active references, mode/location consistency, email syntax, and HTTPS CV URL.
3. Creates a Proposed `os_sr_intv` intent using the stable operation GUID and creates an append-only `os_sr_oprc` receipt in the same Dataverse plug-in transaction. Candidate remains unchanged. Exact replay returns the persisted intent; a changed fingerprint conflicts.
4. Uses `UpdateRequest` with `IfRowVersionMatches` to persist `ProviderAttemptStarted` before any external create is allowed. A stale claim faults; an already-started or indeterminate attempt cannot be claimed again. Event ID is write-once.
5. Accepts confirmed and non-confirmed outcomes only through an injected `ITrustedBookingOutcomeVerifier`. Confirmation re-resolves references and checks the Candidate row version and event correlation, then writes schedule, Candidate status, Status History, and receipt in the same Dataverse plug-in transaction. Terminal receipts support exact replay. Non-confirmed terminal outcomes preserve the Candidate status and have their own receipt.

Replay checks bind the current actor to the persisted intent owner and compare the stored request fingerprint, schedule time/mode, Candidate, and reference IDs with the original request. A mismatch fails as a correlation conflict. This intentionally does not allow another actor to take over an operation GUID.

There is deliberately no resolver implementation, runtime settings source, trusted-outcome producer, or plug-in action binding here. The current Candidate model has no approved linked-career field/API binding for this workstream. The default settings object is disabled and lacks state mappings; until schema, API identity, reference binding, and outcome provenance are approved and supplied, the boundary fails closed. The internal test verifier is synthetic only.

## Proposed metadata contract — not registered

The implementation maps the existing Slice 2B proposal on `os_sr_intv`: `os_sr_intv_mod`, `os_sr_intv_bkst`, `os_sr_intv_idem`, `os_sr_intv_evt`, `os_sr_intv_err`, `os_sr_intv_lsync`, and `os_sr_intv_bkat`. The state Choice integer values are configuration inputs; the code does not invent or register them. The stable operation ID requires the proposed unique key on `os_sr_intv_idem`.

The following additional fields are required by this offline request/claim contract but are **new proposals only**: `os_sr_intv_bkhsh` (request fingerprint), `os_sr_intv_cvrv` (Candidate version at intent creation), `os_sr_intv_careid` (server-resolved Career correlation), and `os_sr_intv_scop` (optional synthetic scope). No metadata write, export, package rebuild, registration, or deployment is claimed. Candidate email and CV URL are validated in memory and are not copied into the intent, fingerprint, or diagnostics.

`os_sr_oprc` stores a receipt for the initial intent and a separate receipt for a terminal outcome. The latter uses a distinct correlation GUID; reusing the intent GUID would collide with the existing Active unique key `os_sr_oprc_ak_corid`. No receipt fields are added by this implementation.

## PR #36 bridge required for follow-up

The pinned PR #36 `ICalendarBookingLifecycle` currently exposes `BeginOrRead`, `IsCurrent`, `RecordExternalEvent`, `RecordNonConfirmedOutcome`, and `TryCommitConfirmedOutcome`. Its current shape cannot atomically claim the provider attempt before create or distinguish terminal replay from a conflicting terminal request. Follow-up integration should add:

- an atomic `TryBeginProviderAttempt` operation that persists the attempt state with optimistic concurrency before the coordinator calls the provider;
- immutable intent fields for the server-resolved actor/scope, request fingerprint, receipt correlation, schedule row version, and existing Candidate row version;
- explicit terminal outcomes (`Committed`, exact `Replay`, `Conflict`) and outcome correlation so a receipt can be read without repeating Candidate writes; and
- an immutable, concurrency-protected external-event correlation write.

These are proposed bridge additions, not changes to PR #36. The coordinator and existing interface remain untouched in Workstream A.

## Validation and limitations

Run the focused synthetic SDK harness:

```text
dotnet run --project tests/BookingPersistence/BookingPersistence.Tests.csproj
```

Latest result: **33 assertions passed**. Coverage includes duplicate/replayed GUIDs and changed fingerprints, persisted intent tampering, concurrent optimistic claim, competing reservation, stale Candidate status/version, reference drift, indeterminate no-retry, forged confirmed and non-confirmed outcome rejection, atomic outcome/replay, simulated rollback on receipt fault, and the unchanged manual-scheduling action.

The harness compiles the Candidate Core source with the existing Dataverse SDK package and an in-memory `IOrganizationService` fixture. Its transaction wrapper models rollback for fault injection; it is **not** evidence of live Dataverse transaction behavior, metadata compatibility, plug-in registration, or provider acceptance. The .NET 8 harness suppresses the SDK package's `NU1701` target-framework warning and nullable diagnostics emitted by the existing .NET Framework plug-in sources when linked into this harness. No current state, integration design, shared test README, historical pin, or PR #36 file was changed.
