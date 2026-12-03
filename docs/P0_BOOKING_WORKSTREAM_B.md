# P0 Booking Workstream B — Offline Transport and Claim Gate

**Status:** Offline implementation added; connector binding and durable claim implementation remain unbound. This does not enable production booking.

## Baseline and scope

- Stacked implementation base: PR #36 head `02d14878582b0cc04e3703a5e5573a5681848fc0`.
- PR #16 15-minute availability dependency reference: `d27f1297f3607382605bf113bbd9cc3cfaa6882c` (verified as a reference only; no shared adapter overlay is included here).
- Scope: a booking-only server connector invocation contract, strict Graph request/response validation, and a fail-closed durable-attempt-claim seam in the existing coordinator.
- No PR #36 files are duplicated. The existing booking adapter and coordinator remain the engine.

## Implemented offline contract

`ServerGraphCalendarTransport` maps the existing `IGraphCalendarTransport` request to the `shared_webcontents` / `InvokeHttp` connector action using a separately configured booking connection-reference name. It accepts only the configured organizer and the booking-specific Graph v1.0 methods and paths used for availability, correlation lookup, event readback, create, and attendee update. It rejects caller-supplied authorization or arbitrary headers, arbitrary hosts and paths, unsupported methods, redirects, mismatched final URLs, and responses over 1 MiB. The invocation contract sets a maximum 120-second timeout and zero retries; it requires the invoker to attest bounded timeout and response-size enforcement, guarantee no redirects, and report the effective URL.

There is no concrete Flow, connection reference, token acquisition, tenant configuration, connector permission, or network implementation in this change. `IHttpWithEntraIdActionInvoker` is an injection seam for an approved server-side binding. Missing/disabled binding, a wrong configured host, or an invoker that cannot guarantee no redirects fails closed. The action contract accepts no browser token or caller identity, and the Graph host is fixed to `graph.microsoft.com`.

Before a new event create, `CalendarBookingCoordinator` now requires `IDurableProviderAttemptClaim.TryBeginProviderAttempt` to return true, after the existing fresh availability recheck and current-selection check. A missing binding, failed claim, or uncertain claim result never creates an event. When claim acquisition is false or uncertain, the coordinator performs a correlation lookup; an absent or ambiguous match returns `ReconciliationRequired` without writing a terminal outcome or blindly retrying. Existing correlated events continue through the existing readback, room/Teams, attendee, and candidate-transition gates.

The claim interface is intentionally separate from Candidate Core persistence. Follow-up integration must make its implementation a durable, exclusive, one-time operation compatible with PR #40's `BookingPersistenceStore.TryBeginProviderAttempt`, then return before making Graph calls; do not hold a Dataverse transaction across network I/O. If the operation may already have been claimed, absence of an event is reconciliation, not permission to create again.

## Integration seams and open decisions

- **Connector binding — dependency/open decision:** approve a booking-only connection reference, effective connector identity, and server-side invocation source. The transport does not establish that the configured identity is the intended BSO or authorize impersonation.
- **Timeout/redirect enforcement — dependency:** the invocation implementation must honor the bounded timeout and no-redirect contract and expose its final URL and bounded response. The repository does not yet contain that implementation.
- **Durable claim binding — dependency:** provide the new interface using the approved one-time durable claim operation. This interface is not wired to Candidate Core or any live store.
- **Workstream C status DTO — integration seam:** map `CalendarBookingResult` to the proposed status/capability DTO without changing the existing coordinator result or shared interfaces. This code does not add C's DTO or expose availability as an enabled capability.
- **Attendee PATCH concurrency — unresolved:** the existing adapter sends a full attendee list without an ETag/`If-Match` precondition. Do not treat this implementation as protection from concurrent edits.
- **Cancellation — unimplemented:** there is no cancellation transport/coordinator flow here. Any future cancellation requires a separately approved idempotency, authorization, and reconciliation contract.
- **Pagination — fail closed:** correlation lookup requests at most two matches and rejects duplicate or paginated results; the transport only permits the adapter's first-page query.
- **Partial outcomes:** uncertain create and attendee-update outcomes remain subject to the existing coordinator's reconciliation/readback behavior. Missing Teams link, room acceptance, and verified attendee state do not authorize a candidate invitation or confirmation.

## Validation and non-claims

Focused synthetic invocation and claim-gate cases are in [`tests/BookingTransport/ServerGraphCalendarTransportTests.cs`](../tests/BookingTransport/ServerGraphCalendarTransportTests.cs) and [`tests/AvailabilityQuerySdk/CalendarBookingIntegrationTests.cs`](../tests/AvailabilityQuerySdk/CalendarBookingIntegrationTests.cs). The test project compiles with package generation disabled; the standard package-on-build path currently fails on `NU5128` for the existing `net462` package layout. This sandbox does not have a .NET Framework runtime or Mono, so the executable `net48` harness could not be run here; no runtime test count is claimed.

No Graph/Outlook/Teams calls, connector setup, tenant or Dataverse access, invitations, permission grants, deployment, or production booking occurred. Existing display-only availability Flow remains OFF. `IsOperational` remains false, B1/B2 remain unresolved, and manual scheduling is unchanged. See [Master Production Rules](../MASTER_PRODUCTION_RULES.md) and the separate [Workstream A](https://github.com/WillDung/BSO-RS-Support/pull/40) / [Workstream C](https://github.com/WillDung/BSO-RS-Support/pull/43) integration proposals.
