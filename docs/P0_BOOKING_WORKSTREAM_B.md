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

Before a new event create, `CalendarBookingCoordinator` requires the versioned `IDurableProviderAttemptClaimV2` contract to accept a structurally complete `DurableProviderAttemptClaim`, after the existing fresh availability recheck and current-selection check. The claim DTO carries actor, optional scope, operation, intent/Candidate versions, request fingerprint, receipt correlation, Career, TA, room, mode, and interval. The legacy operation-ID-only interface remains for source compatibility but is never used to authorize an event create. A missing binding, malformed claim, failed claim, or uncertain claim result never creates an event. When claim acquisition is false or uncertain, the coordinator performs a correlation lookup; an absent or ambiguous match returns `ReconciliationRequired` without writing a terminal outcome or blindly retrying. A persisted terminal receipt is replayed without provider calls. Existing correlated events continue through the existing readback, room/Teams, attendee, and candidate-transition gates.

The claim interface is intentionally separate from Candidate Core persistence. Follow-up integration must make its implementation a durable, exclusive, one-time operation compatible with PR #40's `BookingPersistenceStore.TryBeginProviderAttempt`, then return before making Graph calls; do not hold a Dataverse transaction across network I/O. If the operation may already have been claimed, absence of an event is reconciliation, not permission to create again.

## Integration seams and open decisions

- **Connector binding — dependency/open decision:** approve a booking-only connection reference, effective connector identity, and server-side invocation source. The transport does not establish that the configured identity is the intended BSO or authorize impersonation.
- **Timeout/redirect enforcement — dependency:** the invocation implementation must honor the bounded timeout and no-redirect contract and expose its final URL and bounded response. The repository does not yet contain that implementation.
- **Durable claim binding — dependency:** validate every V2 claim field against the persisted intent and atomically commit the one-time claim. The DTO and coordinator gate are implemented, but no adapter calls Candidate Core's GUID-only persistence method, and the fields are not yet checked against stored rows.
- **Workstream C status DTO — integration seam:** map `CalendarBookingResult` to the proposed status/capability DTO without changing the existing coordinator result or shared interfaces. This code does not add C's DTO or expose availability as an enabled capability.
- **Attendee PATCH concurrency — fail-closed seam:** the adapter now requires an event entity tag and `If-Match` through `IGraphCalendarConditionalUpdateTransport`, and treats HTTP 412 as a reconciliation conflict without retry. The checked-in `ServerGraphCalendarTransport` does not implement that interface; it cannot safely update attendees and therefore fails closed. The synthetic SDK transport exercises conditional request serialization only; this does not verify Graph service support or establish a production connector binding.
- **Cancellation — unimplemented:** there is no cancellation transport/coordinator flow here. Any future cancellation requires a separately approved idempotency, authorization, and reconciliation contract.
- **Pagination — fail closed:** correlation lookup requests at most two matches and rejects duplicate or paginated results; the transport only permits the adapter's first-page query.
- **Partial outcomes:** uncertain create and attendee-update outcomes remain subject to the existing coordinator's reconciliation/readback behavior. Missing Teams link, room acceptance, and verified attendee state do not authorize a candidate invitation or confirmation.

## Validation and non-claims

Focused synthetic invocation and claim-gate cases are in [`tests/BookingTransport/ServerGraphCalendarTransportTests.cs`](../tests/BookingTransport/ServerGraphCalendarTransportTests.cs) and [`tests/AvailabilityQuerySdk/CalendarBookingIntegrationTests.cs`](../tests/AvailabilityQuerySdk/CalendarBookingIntegrationTests.cs). The net48 SDK project builds with zero warnings and errors, but this Linux sandbox has no .NET Framework runtime or Mono, so the updated executable harness is **NOT EXECUTED** and no booking assertion count is claimed. The standalone PR40 persistence harness passed 33 assertions. These are separate harness results, not an end-to-end integration pass.

No Graph/Outlook/Teams calls, connector setup, tenant or Dataverse access, invitations, permission grants, deployment, or production booking occurred. Existing display-only availability Flow remains OFF. `IsOperational` remains false, B1/B2 remain unresolved, and manual scheduling is unchanged. See [Master Production Rules](../MASTER_PRODUCTION_RULES.md) and the separate [Workstream A](https://github.com/WillDung/BSO-RS-Support/pull/40) / [Workstream C](https://github.com/WillDung/BSO-RS-Support/pull/43) integration proposals.
