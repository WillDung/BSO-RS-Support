# P0 Booking Workstream C — Candidate Console adapter

## Status and scope

**Offline client implementation only; no server booking API is bound.** The Candidate Console now recognizes a proposed, versioned parent-window bridge named `BsoRsCandidateBookingContract`. If that bridge is absent, invalid, expired, or reports the capability disabled, booking remains unavailable. This is a JavaScript integration seam, not an approved Dataverse action name or deployed API.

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

## Proposed client contract (unbound)

The proposed bridge is version 1 and exposes `getCapability({ CandidateId })`, `submit(command)`, and `getStatus({ CandidateId, OperationId })`. Capability data must be server-derived and scoped to the current Candidate, including an expiry, enabled flag, allowed modes, Candidate row version, and any active operation. Results must echo the Candidate and operation IDs and distinguish `Pending`, `Confirmed`, `Failed`, `Indeterminate`, and `ReconciliationRequired`. A confirmed result must explicitly report a committed Candidate transition, a nonempty event reference, and the server-selected UTC interval.

The Console validates response shape, scope, expiry, interval, and current UI context. It permits only a single submission per operation ID, reads status for that same ID, and bounds a polling pass to five status reads. A capability's active operation is reconciled before the UI can offer a new submission. Reconciliation-required states do not permit a new booking.

These shapes are proposed client requirements only. They are **not** a live endpoint or service guarantee. No runtime binding, configuration switch, fake provider, or deployed-resource claim is introduced.

## Required follow-up integration seams and decisions

The PR36 snapshot supplies `CalendarBookingCommand`, `CalendarBookingCoordinator`, `GraphCalendarBookingAdapter`, `IGraphCalendarTransport`, and `ICalendarBookingLifecycle`; the adapter/coordinator remain unbound. The current coordinator result enum has no `Pending` state, its result omits selected interval data, and there is no capability-query contract. Do not change those shared interfaces in this workstream.

Before binding the Console, the server/API workstream must define and approve:

1. A server-authoritative capability read and operation-status read, with authorization, Candidate scope, row-version semantics, and fail-closed behavior.
2. A supported API wrapper/operation for submitting `CalendarBookingCommand` through the lifecycle/coordinator, without client-side Graph or Dataverse writes.
3. An explicit response mapping for pending, terminal, indeterminate, and reconciliation outcomes, including the selected interval needed for independent UI readback. Add compatible interface members or a versioned DTO rather than silently changing existing shared contracts.
4. The authoritative source and resolution/validation rules for TA, Room, Candidate email, and other booking references, plus the approved connector identity and email/invitation idempotency controls.

B1/B2 and BSO privilege acceptance remain unresolved. Until the responsible owners approve and deliver the required server contract, the binding remains absent, `IsOperational` remains false, and production booking remains disabled. No business decision is inferred here.

## Validation

`tests/CandidateConsoleBookingApi.test.cjs` exercises the production button handler and capability/status functions in a Node DOM harness with intercepted synthetic responses. It covers missing/disabled capability, typed command contents, successful server commit plus readback, failure without Candidate advancement, mismatched intervals, bounded indeterminate polling without resubmission, stale capability/operation responses, and manual/synthetic scope denial.

Validation results: the focused suite passes **8/8** on both the implementation base and the exact PR36 validation overlay; existing booking-context tests pass **2/2**. The wider scheduling regression passes **39/40**, with the single failure the existing stale Phase 2.2D source-hash pin (the historical pin was intentionally not edited). The PowerShell static suite reaches an unchanged deployment-script assertion and fails at `tests/CandidateConsole.Tests.ps1:849`; no deployment tooling was changed. The Node harness validates client behavior only; it does not validate a browser deployment, real provider, server API, tenant, Dataverse, Graph, Outlook, Teams, invitations, or production readiness.
