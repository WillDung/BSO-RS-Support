# P0 Runtime C — offline worker and recovery

## Status and provenance

**Source-only prototype; not integrated or deployed.** The checkout starts at
`3f8c95fb7998cfbe03afae06e41e71c0fdb3e057`, without the booking coordinator.
The requested integration baseline is PR48
`3052cabcb032c3231e811e3e1fa083ebabd394e0`; the coordinating session read and
validated its exact detached worktree, and this workstream also inspected the
same commit's Git objects without copying its coordinator into this checkout.
PR46 review baseline is
`bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8`, and the issue identifies
`58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba` as main. No PR was merged.

The coordinator remains unchanged and is not linked into this standalone test
project. An SDK-backed work-item store is present as source, but no production
host, dispatcher, deployed Dataverse persistence, trusted identity
binding, provider integration, API registration, schema, or configuration is
implemented here. Booking must remain disabled and `IsOperational=false`;
manual scheduling and the [production rules](../MASTER_PRODUCTION_RULES.md)
are unchanged. These interfaces are proposals, not evidence that any required
tenant resource exists.

## Local implementation

The source in `solutions/AvailabilityQuery/BookingRuntime` and
`solutions/CandidateCore/BookingRuntime` supplies a bounded worker and an
explicit recovery path around abstract server-only dependencies. Its
`Requested → Leased → Claimed` path uses one compare-and-swap per step; an
expired *unclaimed* lease may be reacquired with a higher fence. A successful
durable claim must precede the single dispatch. An ambiguous dispatch, unknown
or mismatched evidence, expiry, or failed commit requires reconciliation.
The worker never retries dispatch after claim. Recovery handles expired
`Claimed`, `ExternalCreated`, and `Indeterminate` states, obtains a new fenced
lease, and performs server-side verification only; it never creates or patches
an external event. Both worker and recovery finalization require quiescence.

Evidence is fetched through `IServerOutcomeVerifier`, not accepted by either
entry point from a request. The worker compares operation/request correlation,
Candidate, initiating actor, optional scope, request fingerprint, intent row
version, request-receipt correlation, query correlation, reference fingerprint,
lease ID and fence. Confirmed evidence additionally requires an event ID;
verified failure requires no event ID. The verifier must independently
authenticate its data source and prove exact verified event readback, required
attendees, mode, time, Teams/room conditions, identity, correlation and current
reference/mailbox bindings. A failed result must definitively establish that no
event exists and no late write can occur, not merely that a search found none.
A DTO or the caller's claimed flags are not proof.
The reference fingerprint is an opaque server-derived digest; its exact
canonical construction and keyed treatment of potentially sensitive
low-entropy mailbox values remain an integration decision. Do not log mailbox
values, CV URLs, raw provider responses, or fingerprints of personal data.

`IRuntimeAuthority` separately authenticates the worker and authorizes an
explicit recovery operator; neither is the initiating Candidate actor nor a
substitute for the intended connector identity. Passing caller-supplied GUIDs
directly as authenticated identities would be unsafe. Production composition
must obtain both identities from trusted execution context and recheck
authorization inside the relevant Dataverse transactions.

## Candidate Core receipt recovery — source-only handoff for #58 / #57 / #60

`OutcomeReceiptRecovery` is a separate, read-only Candidate Core receipt
adapter; it does not recover the worker's provider outcome or modify booking.
Its exact source signatures are:

```csharp
bool IOutcomeReceiptRecoveryHost.TryBind(
    Guid correlation, out ActionRequest? request, out IOperationStore? store);
ReceiptRecoveryResult OutcomeReceiptRecovery.Read(Guid correlation);
// ReceiptRecoveryResult: ReceiptRecoveryStatus Status; Guid? CandidateId
// ReceiptRecoveryStatus: Unresolved, Recovered
```

The adapter uses the existing `IOperationStore.RequireTransaction`,
`FindReceipt(Guid)` and `GetCandidate(Guid)` methods and the actual
`ActionRequest`, `Receipt`, and Candidate Core replay fingerprints. It checks
receipt action, version `"1"`, fingerprint (including the existing legacy
`UpdateCandidate` alternative), and Candidate match before the authorized
Candidate read. Create has no request Candidate: it uses the receipt's
Candidate and still requires the read. The only recovered data returned is the
authorized Candidate ID; no status, history, call, Candidate number, hash or
payload is exposed. Missing, mismatched and malformed evidence is unresolved,
not proof that no execution occurred. Recovery performs no mutation or retry.

The existing Dataverse receipt stores correlation, action, hash, version,
Candidate, previous/new status and optional call/history references. It has no
independent organization, actor or scope columns: actor and the submitted
scope are bound only through the actual request fingerprint. Organization
binding depends on the trusted host and the service/context it chooses.
`DataverseStore.FindReceipt` applies its configured synthetic isolation and
`GetCandidate` checks initiating-caller read access and isolation; the adapter
does not independently implement either check. Raw correlation and a
client-supplied fingerprint are never authorization or proof.

**Required host contract, not implemented:** `TryBind` must derive authenticated
actor and organization from the server execution context, authorize the exact
operation and scope before any receipt lookup, ensure the store uses that same
organization, initiating actor, isolation and transaction, and supply the
actual validated request using trusted server-controlled inputs. It must not
trust client identity, hash, validation time, receipt handle, or a mutable
request object. It must prevent mutable/concurrent changes to the request and
its values throughout binding and recovery. No production host, trusted
receipt-handle issuer, durable original-request snapshot or authentication
implementation is supplied by this change. A missing host fails closed.
To prevent enumeration, the external endpoint must map all denial, missing,
conflict, inaccessible-Candidate and internal-fault cases to the same
unresolved response; it must not expose exception details. Store/policy
exceptions deliberately propagate out of the transaction so it aborts; perform
that sanitizing translation only outside the transaction. A generic unresolved
result cannot distinguish pending, rollback, missing or unavailable storage.

`ActionRequest` performs time-sensitive validation. For example, a manual
schedule whose start has passed cannot be reconstructed with the current
clock. An earlier client-provided timestamp does not fix that safely. Recovery
after restart requires sufficient authenticated original payload plus a
trustworthy server-side means of reconstructing the original validated
request, or an independently authenticated and authorized server-side receipt
handle with an approved contract. Neither is currently implemented or stored
by the existing receipt. Without it, report unresolved rather than claiming
recovery; no backdating or unverified payload/hash acceptance is authorized.
The host must also retain the existing action-specific scope restrictions.

For #58, #57 and #60: consume only the signatures above, not the illustrative
booking terminal-receipt proposal below. This adapter does not provide a
booking terminal receipt, provider evidence, event quiescence, a registered
API or client integration. Wiring, transactional identity checks, security
review, durable recovery inputs, external response handling and production
validation remain explicit blockers; no deployed behavior is asserted.

## Required atomic contracts and external boundary

`WorkItemDataverseStore` implements the work-row portion of `IWorkItemStore`
using SDK reads, a unique-key-backed create and `UpdateRequest` with
`IfRowVersionMatches`. Every call requires a synchronous transactional
`IPluginExecutionContext`, the configured integration writer, a nonempty
initiating identity, explicit state mappings, and server-policy checks. It
retrieves published metadata and requires optimistic concurrency and an Active
alternate key on exactly `os_sr_bkw_corid`, rather than treating a configuration
flag as proof. Its public constructor uses `DateTime.UtcNow`; the test-only
internal clock seam is not a request argument. Lease expiry and fence
predicates use server time, not the caller's claimed clock. A trusted policy
must authorize each operation, verify same-transaction intent and receipt
before enqueue, verify the proposed lease-expiry column has the intended UTC
behavior, and independently establish durable external quiescence from a
trusted source for recovery, not from a caller assertion; these policy
implementations do not yet exist.

The store is **transaction-scoped server source**, not a worker-side durable
proxy. A must provide an authenticated remote command proxy implementing
`IWorkItemStore`, with a fresh SDK execution context and transaction for each
operation. The worker's outer exception handling belongs outside the server
transaction: all SDK and policy faults must escape the plug-in entry point so
Dataverse aborts that transaction; do not catch a fault inside the transaction
and return success. No proxy or registration is provided. Metadata checks and
SDK calls have been exercised only with a synthetic fake, not live Dataverse.
Schema, UTC DateTime behavior, key readiness, policy, identity and transaction
semantics remain deployment gates.

Workstream A must implement and validate the missing atomic business
transactions:

1. Atomically enqueue one work item with the original intent and request
   receipt, enforcing unique operation/correlation and conflicting-payload
   rejection. Duplicate requests must replay only after full actor/scope,
   intent, receipt and reference-binding authorization.
2. `TryLease(expected, leaseId, nowUtc, untilUtc)` must atomically match exact
   row version and state, require expiry for takeover, preserve the original
   binding and advance a non-wrapping fence exactly once. `TryReserve(leased,
   nowUtc)` atomically checks row version, lease ID, fence and unexpired
   server time before recording the permanent one-attempt claim.
3. `TryMarkUncertain(reserved, nowUtc)` must match that same current lease and
   never erase an external-event checkpoint. An ambiguous transaction result
   is reconciled, never retried blindly.
4. `TryCommit(reserved, evidence, nowUtc)` must atomically revalidate the
   current row/lease/fence, trusted server evidence and current Candidate,
   reference and receipt bindings, then persist outcome, schedule, Candidate,
   History and distinct terminal receipt together. Failure must roll back all
   writes. A worker-produced DTO by itself is not a trusted authorization
   predicate. Exact terminal replay must be authorized and transactionally
   bound before returning its receipt.

The SDK store's `EnqueueRequested` creates only the work row, subject to the
same-transaction policy hook; A must compose it with real intent/receipt
creation. Its `TryCommit` deliberately returns false: this source cannot commit
Candidate, History and receipt on A's behalf. These are requirements on A,
not guarantees of either synthetic test store.
`ExternalCreated` exists as a recoverable state, but no production-safe
event-checkpoint implementation exists here. A must supply an atomic,
authenticated checkpoint hook taking the complete work binding, current
lease/fence, and independently verified event ID; it must retain the event
across uncertain results and never overwrite a different event. PR48's
`ICandidateCoreBookingCommands.RecordExternalEvent(CalendarBookingIntent,
string)` lacks this explicit complete binding and must not be used as proof
without A's hardening. The PR48 coordinator's synchronous `Book` calls and
its own provider-attempt claim also require an integration adapter: it must
not acquire a second incompatible claim or open a Dataverse transaction over
provider I/O. There is no adapter or executable coordinator overlay in this
change.

### Proposed A integration signatures — not implemented

The following illustrative C# signatures are an **integration proposal**, not
existing API declarations, authorization grants, or an approved product design.
The host constructs `TrustedContext` from authenticated execution context;
it is never accepted from client payload. `BookingRequestBinding` contains
operation, Candidate, original actor, scope, Candidate and intent row versions,
request fingerprint, request-receipt and query correlations, reference digest,
mode and exact selected interval. `LeaseBinding` contains operation, work-row
version, lease ID, fence and expiry. `VerifiedEvidenceHandle` is an opaque,
server-authenticated, expiring, single-purpose evidence reference bound to all
those fields and the event/readback; it is not the public `OutcomeEvidence`
DTO. The exact evidence issuer and transactional validation protocol remain
open design and security gates.

```csharp
EnqueueResult Enqueue(
    TrustedContext context, BookingRequestBinding request);
CheckpointResult CheckpointExternalEvent(
    TrustedContext context, BookingRequestBinding request,
    LeaseBinding lease, VerifiedEvidenceHandle eventEvidence);
ReplayResult ReadAuthorizedTerminalReceipt(
    TrustedContext context, BookingRequestBinding request);
CommitResult CommitVerifiedOutcome(
    TrustedContext context, BookingRequestBinding request,
    LeaseBinding lease, VerifiedEvidenceHandle outcomeEvidence,
    Guid terminalReceiptCorrelationId);
```

Enqueue creates intent, initial receipt and work atomically, or returns an
authorized exact replay/conflict; it must not treat a changed request as new.
Checkpoint is privileged and transactionally authenticates the handle and
lease before write-once event persistence. Replay authenticates and rechecks
the entire binding before returning a minimal terminal receipt. Commit
authenticates and consumes the correct handle, rechecks the lease and current
business/reference versions, requires a distinct unique terminal correlation,
and atomically commits the outcome and applicable Candidate, schedule, History
and receipt. Uncertain outcomes never become confirmed or failed by assertion.
No provider network I/O may occur inside a Dataverse transaction; a defensible
authenticated evidence handoff with freshness and transactional drift checks
must bridge the readback and transaction. If that cannot be implemented, these
hooks must remain unavailable.

**A lease fences internal commits only, not in-flight external calls.** A
worker may be suspended after its last lease check and issue a provider call
later. Recovery requires `IServerOutcomeVerifier.IsDispatchQuiescent` to
prove that no prior dispatcher can initiate *or complete* a future external
write for the operation; the guarantee must remain valid after the check.
Workstream D must provide an enforceable external fencing/idempotency and
quiescence mechanism, or an equivalent verified stop/drain protocol, plus
trusted provider readback. A timeout, an expired lease, a missing event or a
local process lock does not prove quiescence. Without such evidence recovery
returns `ReconciliationRequired`. Neither the test fake nor an interface
provides a provider-side fence, and this work does not establish end-to-end
stale-worker prevention.

### Proposed metadata and configuration — not provisioned

For A/E discussion only, the following are proposed full logical names on
`os_sr_bkw` (booking work), not approved dictionary additions or deployed
objects. All new tokens require review against the
[naming dictionary](DATA_MODEL.md). The existing intent and receipts remain
authoritative; duplicated binding values are immutable comparisons, not a
replacement for those records.

| Full logical name | Proposed content |
|---|---|
| `os_sr_bkw_nm` | Required nonpersonal name derived from operation correlation |
| `os_sr_bkw_corid` | Operation GUID in canonical text; proposed unique key `os_sr_bkw_ak_corid` |
| `os_sr_bkw_cand` / `os_sr_bkw_usr` / `os_sr_bkw_scop` | Candidate, initiating actor, optional scope bindings |
| `os_sr_bkw_intv` / `os_sr_bkw_inrv` | Proposed intent reference and immutable initial intent version; the current store persists only the version |
| `os_sr_bkw_cvrv` | Proposed Candidate row version; not persisted by the current store |
| `os_sr_bkw_rchsh` / `os_sr_bkw_rfhsh` | Request fingerprint and server-derived reference digest |
| `os_sr_bkw_rccorid` / `os_sr_bkw_qcorid` | Request-receipt and query correlation GUIDs |
| `os_sr_bkw_stat` | Work state; Choice mappings require approval |
| `os_sr_bkw_lsid` / `os_sr_bkw_fenc` / `os_sr_bkw_lsexp` | Lease ID, monotonic fence, UTC expiry |
| `os_sr_bkw_evt` | Write-once, privileged external event checkpoint |
| `os_sr_bkw_tcorid` | Distinct terminal receipt correlation, unique where present |

Use the platform row-version concurrency token, not a caller-controlled custom
row-version column. Proposed environment-variable names are `os_sr_bkwen`
(worker enable, default disabled), `os_sr_bkwlsec` (lease seconds, bounded by
300 and verified against server time), and `os_sr_bkwrecen` (explicit recovery
enable, default disabled). Authorized worker, recovery operator, integration
writer and verifier identities/roles must come from separately approved
protected server configuration; do not encode invented tenant IDs or secrets
in these variables. Keys, requiredness, types, permissions, audit/retention,
Choice values and these abbreviations require review. Maker fields that add
publisher `os` automatically require only the `sr_...` stem; elsewhere use
the full name exactly once. No metadata or configuration was created.

## Validation and open blockers

The standalone .NET test links the actual new worker, recovery and Candidate
Core source and uses synthetic in-memory dependencies:

```text
dotnet run --project tests/RuntimeRecovery/RuntimeRecovery.Tests.csproj
```

Latest local result after receipt recovery: **156 assertions passed, exit 0**.
`dotnet test tests/RuntimeRecovery/RuntimeRecovery.Tests.csproj --no-restore
--verbosity normal` also exited 0, but this executable project has no test
adapter and that command executed **0 tests**; the `dotnet run` command above
executes the assertions. The receipt cases exercise the actual
`CandidateOperation` and `IOperationStore` types across all ten mutation
actions with synthetic storage, including a simulated rollback, pending read
then commit, authorization denials and expired manual-schedule revalidation.
The fake host and rollback are not proof of production authentication,
Dataverse transaction behavior, or deployment.
The suite also links the actual SDK store against Microsoft.CrmSdk.CoreAssemblies
9.0.2.60 and a synthetic `IOrganizationService` and plug-in-context fake.
It exercises SDK metadata readiness, row-version requests, race, rollback
modeling, server clock, policy denial, quiescence, stale leases and fault
propagation. It is not a deployed Dataverse transaction or provider test.
The suite exercises lease
contention, expiry equality, stale internal commits,
blocked recovery during in-flight I/O, explicit authorization, unknown and
forged evidence, rollback simulation, and no retry. In-memory locking and
rollback simulation are not Dataverse, provider, or identity acceptance.

The coordinator still needs A's trusted enqueue/claim/checkpoint/outcome and
authorized terminal replay, B's shared resource reservations, and D's verified
transport, trusted evidence, and external fencing/quiescence. The current
work does not implement duplicate-correlation enqueue, actual checkpoint
creation, request status/replay routing, pending-room handling, or live
reference re-resolution; it must not be activated as a complete booking
runtime. Registration, host composition, schema, least privilege, DLP,
operational recovery and runtime validation remain separate gates.

The coordinating session reported PR48 baseline persistence **80 assertions**,
Node API/CheckCalendar/scheduling **9/13/40** and context **3** tests passing,
all exit 0. Those are the coordinator's separate baseline runs, not tests run
by this workstream and not evidence for the new source. Windows CI remains
pending; it was not approved or bypassed here. No tenant, PAC, provider or real
data was used. This standalone project does
not link PR48, and no combined PR48/C integration build or coordinator
adaptation is claimed.
