# P0 Booking Workstream C — Candidate Console adapter

## Status and scope

**Offline source composition; no server booking API is registered.** The
Candidate Console consumes the versioned `BsoRsCandidateBookingContract`
bridge, and `CandidateBookingContractService` implements its v1 capability,
submit, and status DTOs. An offline .NET host composes those handlers with the
SDK-backed Candidate Core persistence, coordinator, and intercepted synthetic
Graph transport. If the bridge is absent, invalid, expired, or reports the
capability disabled, booking remains unavailable. This source contract is not
a deployed API or approved Dataverse action registration.

Workstream C is limited to:

- Reading a scoped, expiring server capability for the selected Candidate.
- Submitting a typed booking command containing a stable operation GUID, Candidate ID, expected Candidate row version, mode, and selected UTC interval.
- Re-reading status by the same operation ID with bounded polling; an uncertain result is reconciled, never resubmitted as a new operation.
- Updating the visible Candidate state only after a committed server outcome and Candidate plus active Schedule readback verify the result.

The UI does not write Dataverse, call Graph/Outlook/Teams, send invitations, resolve authoritative TA/Room references, or choose a fixed connector identity. It sends no TA or Room identifiers. Manual Scheduling is unchanged and cannot submit through this booking control. Existing Candidate scope and synthetic-data gates remain in force.

## Baseline and dependency references

- Main baseline: `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`.
- Implementation worktree base: `7dda90ee9295da7cfc613770f8e444e3e99c1bc8`.
- PR36 booking-engine reference: `02d14878582b0cc04e3703a5e5573a5681848fc0`.
- PR20 Candidate-scope reference: `f8397ea9e5cbb9d6cfb59dcb6a7d49da2df56bd7`.
- PR30 Candidate Console reference: `daa6917da582a9cca6c7ddf32de459574f079eb7`.
- PR12 lifecycle-plan reference: `d3d6af69f5e36fb326487966b42adbaae8118d13`.

The branch began at the main baseline plus its existing task commit; PR36 is an exact dependency/reference snapshot, not a patch copied into this workstream. PR20's scope filter and the existing Console UI are preserved. No historical pins or release manifests were changed.

For dependency validation, the owned change set from commit `b50d3af` was copied into a temporary worktree checked out at PR36 `02d14878582b0cc04e3703a5e5573a5681848fc0`. This is the actual validation overlay; no PR36 files were merged into the submitted change set.

## Versioned client contract and offline composition

The v1 bridge exposes `getCapability({ CandidateId })`, `submit(command)`, and
`getStatus({ CandidateId, OperationId })`. The offline service reauthorizes each
request and scopes capability grants to actor, Candidate, scope, row version,
allowed modes, duration, and expiry. It reads active operations and returns
durable status; exact terminal replay is returned before eligibility or
capability-expiry checks. Results echo Candidate and operation IDs and
distinguish `Pending`, `Confirmed`, `Failed`, `Indeterminate`, and
`ReconciliationRequired`. A confirmed result reports a committed Candidate
transition, event reference, and selected UTC interval.

The Console validates response shape, scope, expiry, interval, and current UI context. It permits only a single submission per operation ID, reads status for that same ID, and bounds a polling pass to five status reads. A capability's active operation is reconciled before the UI can offer a new submission. Reconciliation-required states do not permit a new booking.

The offline host uses synthetic identities and records and is not a live
endpoint or service guarantee. Its capability grants are process-local and
must be replaced by an approved shared runtime store before multi-instance
use. No production runtime binding or deployed-resource claim is introduced.

## Required follow-up integration seams and decisions

The PR36 snapshot supplies `CalendarBookingCommand`,
`CalendarBookingCoordinator`, `GraphCalendarBookingAdapter`,
`IGraphCalendarTransport`, and `ICalendarBookingLifecycle`. The offline
composition preserves those shared interfaces and uses versioned DTOs and
`CandidateCoreCalendarBookingLifecycle` for the additional command boundary.

Before production binding, the server/API workstream must:

1. Implement and register the server dispatcher that supplies authenticated caller context, authoritative authorization, operation status, and supported command operations without client-side Graph or Dataverse writes.
2. Replace process-local capability grants with an approved shared server store and bind expiry/replay to persisted operations.
3. Approve metadata, settings, server-resolved reference mappings, connector identity, and integration-writer authorization; verify conditional-header and timeout/redirect guarantees with the actual connector before enablement.
4. Preserve readback-before-confirmation, exact terminal replay, and manual-scheduling separation under runtime acceptance.

B1/B2 and BSO privilege acceptance remain unresolved. Until separately
approved and verified, registration and binding remain absent, `IsOperational`
remains false, and production booking remains disabled. No business decision
is inferred here.

## Validation

`tests/CandidateConsoleBookingApi.test.cjs` exercises the actual Console
handlers through the .NET offline host and SDK-backed synthetic persistence.
The suite passed **9/9**, including typed request handling, readback before
confirmation, failed/uncertain operations without resubmission, stale UI
context, and manual/synthetic scope denial. The BookingPersistence suite passed
**73 assertions** and CheckCalendar passed **13/13**. These are offline
synthetic results, not browser deployment, live Dataverse, Graph, Outlook,
Teams, invitation, or production-readiness evidence.
