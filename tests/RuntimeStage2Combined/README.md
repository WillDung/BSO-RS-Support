# Stage2 synthetic integration checks

Run:

```sh
dotnet run --project tests/RuntimeStage2Combined/RuntimeStage2Combined.Tests.csproj
node --test tests/RuntimeStage2Console.test.cjs
```

The project links the actual runtime sources and the existing synthetic SDK
transaction fixture; it does not modify `RuntimeCombined`. The first command
checks the combined submit boundary plus persisted work-item lease, fence,
claim and stale-snapshot rejection for Online and Onsite. The Console tests
execute the actual booking handlers against the actual API dispatcher and SDK
transaction boundary. Synthetic DOM and slot inputs are not an availability
test. The tests verify bounded status polling, no duplicate submit, durable
intent/work/reservations, and no Candidate transition or history when no
worker outcome is available. They also check that the Console submits the
selected mode and exact UTC interval, then polls the same candidate and
operation identifier on every attempt.

These are **not Console-to-Graph or full Stage2 end-to-end successes**. They
do not dispatch a worker, call Graph, independently verify provider evidence,
or commit a terminal outcome. The concrete host transaction bridge, trusted
reference resolver and key, independent readback/quiescence evidence, and
worker-to-coordinator outcome composition are dependencies; an unimplemented
or disabled path must not be represented by a successful test verifier. The
SDK fixture models transactions and identity but does not prove live Dataverse
isolation, keys, authorization, external-provider behavior, deployment, or
registration. No tenant or real provider is contacted.

The separate `tests/CandidateConsoleBookingApi.test.cjs` exercises both modes
through the older synchronous `BookingPersistence` bridge, intercepted
provider and synthetic SDK. It verifies Candidate and schedule readback,
history, receipts and no duplicate provider create after a lost response. It
does not compose the Stage 2 worker, durable reservations/outbox, or trusted
evidence, and must not be presented as the requested automatic-booking
vertical slice.

## Release preparation boundary

The minimum automatic-booking inventory is not yet a release artifact:
Candidate Core and Availability Query source, their approved plug-in/API
registrations and metadata, the grant (`os_sr_bkgr`), reservation
(`os_sr_bkrs`) and work (`os_sr_bkw`) proposals, intent/receipt changes, and
the six Console web resources must be reconciled with an approved solution
export. See the [schema proposal](../../docs/P0_RUNTIME_SCHEMA_PROPOSAL.json)
and [candidate manifest](../../docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json)
for proposed names and missing handoffs; no key, API or table is asserted to
exist. The current Candidate Core package project explicitly links selected
files and does not include `BookingRuntime` source.

Before any target-specific release, the technical lead must verify approved
schema and active unique keys, concurrency and write-fence metadata, API and
worker privileges, separate initiating actor/writer/connector identities,
protected signing and provenance keys, DLP, provider identity and quiescence,
and transaction rollback. Build the approved signed sources with the protected
signing key outside Git; the local `dotnet build
solutions/CandidateCore/CandidateCore.csproj` requires `CandidateSigningKey`.
The existing offline candidate validator is not an importable solution builder.
Independently releasing UI/manual or Free/Busy requires its own compatible
inventory, authorization checks and target acceptance; this test does not
establish that separation.

Rollback must disable new booking/worker paths first, retain uncertain
reservations and operation receipts, and reconcile external events before any
release or reversal; do not delete manual schedules or presume a provider call
was cancelled. A target smoke plan must independently check authorized
Create/Call/manual scheduling, Free/Busy coverage, Online Teams and Offline
room readback, invitation, Candidate/history, denied access, and uncertain
outcome reconciliation. These are future target checks, not results from
synthetic tests.
