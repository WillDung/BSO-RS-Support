# P0 Booking Workstream B — Offline Transport and Claim Gate

**Status (2026-12-04):** the offline transport, durable V2 claim adapter, and
synthetic service composition are implemented. The real connector binding,
production dispatcher, and runtime identity remain absent; production booking
is not enabled.

## Baseline and scope

- Stacked implementation base: PR #36 head `02d14878582b0cc04e3703a5e5573a5681848fc0`.
- PR #16 15-minute availability dependency reference: `d27f1297f3607382605bf113bbd9cc3cfaa6882c` (verified as a reference only; no shared adapter overlay is included here).
- Scope: a booking-only server connector invocation contract, strict Graph request/response validation, and a fail-closed durable-attempt-claim seam in the existing coordinator.
- No PR #36 files are duplicated. The existing booking adapter and coordinator remain the engine.

## Implemented offline contract

`ServerGraphCalendarTransport` maps the existing `IGraphCalendarTransport` request to the `shared_webcontents` / `InvokeHttp` connector action using a separately configured booking connection-reference name. It accepts only the configured organizer and the booking-specific Graph v1.0 methods and paths used for availability, correlation lookup, event readback, create, and attendee update. It rejects caller-supplied authorization or arbitrary headers, arbitrary hosts and paths, unsupported methods, redirects, mismatched final URLs, and responses over 1 MiB. The invocation contract sets a maximum 120-second timeout and zero retries; it requires the invoker to attest bounded timeout and response-size enforcement, guarantee no redirects, and report the effective URL.

There is no concrete Flow, connection reference, token acquisition, tenant configuration, connector permission, or real network implementation in this change. `IHttpWithEntraIdActionInvoker` is an injection seam; the offline harness supplies a synthetic invoker that intercepts every request. Missing/disabled binding, a wrong configured host, or an invoker that cannot guarantee no redirects fails closed. The action contract accepts no browser token or caller identity, and the Graph host is fixed to `graph.microsoft.com`.

Before a new event create, `CalendarBookingCoordinator` requires the versioned `IDurableProviderAttemptClaimV2` contract to accept a structurally complete `DurableProviderAttemptClaim`, after the existing fresh availability recheck and current-selection check. The claim DTO carries actor, optional scope, operation, intent/Candidate versions, request fingerprint, receipt correlation, Career, TA, room, mode, and interval. The legacy operation-ID-only interface remains for source compatibility but is never used to authorize an event create. A missing binding, malformed claim, failed claim, or uncertain claim result never creates an event. When claim acquisition is false or uncertain, the coordinator performs a correlation lookup; an absent or ambiguous match returns `ReconciliationRequired` without writing a terminal outcome or blindly retrying. A persisted terminal receipt is replayed without provider calls. Existing correlated events continue through the existing readback, room/Teams, attendee, and candidate-transition gates.

`CandidateCoreCalendarBookingLifecycle` now maps the coordinator's V2 claim
to the typed Candidate Core command boundary. The synthetic dispatcher calls
`BookingPersistenceStore.TryBeginProviderAttempt` in a short transaction and
returns before provider I/O; no transaction spans network work. The
coordinator treats an absent or ambiguous correlation after an uncertain
claim as reconciliation, never permission to create again. A registered
production dispatcher remains absent.

## Integration seams and open decisions

- **Connector binding — dependency/open decision:** approve a booking-only connection reference, effective connector identity, and server-side invocation source. The transport does not establish that the configured identity is the intended BSO or authorize impersonation.
- **Timeout/redirect enforcement — runtime dependency:** the transport requires bounded timeout, no redirects, effective URL, and bounded response evidence from its invoker. The synthetic invoker tests those contract fields; no real invocation implementation is present to prove them.
- **Durable claim binding — offline implemented, runtime disabled:** the adapter passes every V2 field to Candidate Core; the SDK store validates it against persisted intent and current context and commits the exclusive claim with row-version concurrency. The synthetic transaction dispatcher exercises this behavior. Production operation dispatch and registration remain absent.
- **Workstream C status DTO — offline implemented, runtime disabled:** `CandidateBookingContractService` maps the coordinator to the v1 capability, submit, and status DTOs. Its authorization and status interfaces still require production implementations and a registered server binding.
- **Attendee PATCH concurrency — offline implemented, live guarantee unverified:** the adapter requires an event entity tag and `If-Match` through `IGraphCalendarConditionalUpdateTransport`, and treats HTTP 412 as reconciliation without retry. `ServerGraphCalendarTransport` maps the exact conditional request and fails closed unless its invoker guarantees preservation. The synthetic invoker enforces the condition; this does not prove real Graph or connector support.
- **Cancellation — unimplemented:** there is no cancellation transport/coordinator flow here. Any future cancellation requires a separately approved idempotency, authorization, and reconciliation contract.
- **Pagination — fail closed:** correlation lookup requests at most two matches and rejects duplicate or paginated results; the transport only permits the adapter's first-page query.
- **Partial outcomes:** uncertain create and attendee-update outcomes remain subject to the existing coordinator's reconciliation/readback behavior. Missing Teams link, room acceptance, and verified attendee state do not authorize a candidate invitation or confirmation.

## Validation and non-claims

The portable integrated harness passed **73 assertions** using the Candidate
Core SDK store, booking coordinator, and intercepted synthetic connector. The
Console-to-service bridge passed **9/9**, and CheckCalendar passed **13/13**.
The separate net48 executable remains **NOT EXECUTED** on this Linux host.
These synthetic checks do not prove Graph support, live connector behavior,
registered operation dispatch, or production authorization.

No Graph/Outlook/Teams calls, connector setup, tenant or Dataverse access, invitations, permission grants, deployment, or production booking occurred. Existing display-only availability Flow remains OFF. `IsOperational` remains false, B1/B2 remain unresolved, and manual scheduling is unchanged. See [Master Production Rules](../MASTER_PRODUCTION_RULES.md) and the separate [Workstream A](https://github.com/WillDung/BSO-RS-Support/pull/40) / [Workstream C](https://github.com/WillDung/BSO-RS-Support/pull/43) integration proposals.
