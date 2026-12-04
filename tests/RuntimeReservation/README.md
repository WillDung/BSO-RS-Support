# Reservation source handoff

This is offline source and a synthetic harness, not a registered operation,
schema, or production-ready booking service. Baseline B
`1e9d7995e5aa00cf50254bf5a01d3685d2d5059d` supplies the original binding,
release-proof, and SDK patterns; its 15-minute resource bucket exclusivity is
not used here. Automatic bookings require 15-minute UTC boundaries; manual
schedules retain exact off-grid times. Resource overlap is `[start, end)`, and
Candidate/Round remains exclusive regardless of time.

## Composition contract

In the same assembly and synchronous transaction, construct
`os_sr_cact.BookingRuntime.DataverseReservationStore(IOrganizationService,
IPluginExecutionContext, ReservationStoreSettings)`. After the schedule is
persisted and before the enclosing operation commits, call
`Acquire(ReservationRequest)` for a new operation or `Verify(ReservationRequest)`
for an existing operation. `Verify` never creates reservation claims; both
methods perform lock-row CAS updates. `Release(ReservationReleaseRequest)`
requires the persisted cancellation or no-event proof in that transaction.
Propagate every error so the entire transaction rolls back. The request binds
the schedule, operation, actor, optional scope, Candidate, Round, TA, room,
mode, UTC interval and request fingerprint; callers must derive these from
authoritative persisted state. Both manual and automatic scheduling must use
this same boundary before either is enabled. Provider calls must never occur
inside this transaction.
Every state change relevant to release proof, including a provider-attempt
claim, must also verify under the same locks in the same transaction as its
state change; otherwise release could race an external attempt. No such
production-wide wiring is asserted here.

All settings are opt-in. The proposed `os_sr_bkrs` reservation schema needs a
unique active-key constraint, required and protected binding/interval columns,
optimistic concurrency, and access controlled so all writers use this boundary.
The proposed `os_sr_bklk` lock schema requires a unique `os_sr_bklk_key`,
`os_sr_bklk_tok`, optimistic concurrency, and pre-existing lock rows for each
Candidate/Round (`CAND-{candidate:D}-R01`), TA (`TA-{id:D}`) and room
(`ROOM-{id:D}`). Identifiers are canonical lowercase GUID strings. Keys are
locked in ordinal order by SDK `UpdateRequest` with
`ConcurrencyBehavior.IfRowVersionMatches`; absent, duplicated, or unversioned
rows fail closed. Lock creation, lifecycle, authorization, schema, uniqueness
and deployment remain separate approval and implementation dependencies.

Correctness depends on actual Dataverse transaction isolation holding each
successful lock update through the enclosing transaction and on subsequent
queries seeing the committed winner. This has **not** been established by the
synthetic service. Do not enable the composition without supported-platform
verification of those semantics and the required schema, registration,
privileges, and migration. These tests cannot prove Dataverse guarantees,
provider availability, external event state, or deployment.

Run the synthetic suite with:

```sh
dotnet run --project tests/RuntimeReservation/RuntimeReservation.Tests.csproj
```
