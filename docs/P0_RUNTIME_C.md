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
The SDK claim now requires a host policy that enlists every required shared
resource reservation in the same transaction. The policy contract is not a
reservation implementation; unknown outcomes retain those reservations.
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
The worker requires a trusted checkpoint readiness preflight before claiming
and again before dispatch; absent interfaces, policies or readiness fail closed.
The SDK claim also requires the checkpoint policy and checks readiness inside
its transaction. This preflight is a point-in-time capability check, not proof
that a future checkpoint will remain available or commit. A confirmed event is
checkpointed only when the authenticated event equals the worker's expected
event, then read back before terminal commit; a checkpoint exception or
ambiguous response is reconciled, not retried blindly. Status and verification
readers require separate authorization and expose minimal results without
changing state. Verification reports evidence only; it is not a terminal
decision or a guarantee of quiescence.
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

`OutcomeReceiptRecovery` extends the existing Candidate Core receipt adapter;
it uses the existing operation and receipt engine, not a second receipt engine.
Capture executes the operation; recovery is read-only. Neither recovers the
worker's provider outcome or establishes booking quiescence. Exact source
signatures for #58:

```csharp
public interface IOutcomeReceiptRecoveryHost {
    bool TryBind(Guid correlation, out ActionRequest? request, out IOperationStore? store);
}
public interface IOutcomeReceiptRecoveryAttemptProofHost : IOutcomeReceiptRecoveryHost {
    bool ProvesReceiptForCurrentAttempt(Guid correlation, ActionRequest request, Receipt receipt);
}
public interface IOutcomeReceiptRecoveryDurableHost : IOutcomeReceiptRecoveryHost {
    bool TryOpen(out IOutcomeReceiptRecoverySession? session);
}
public interface IOutcomeReceiptRecoverySession {
    Guid OrganizationId { get; }
    Guid ActorId { get; }
    Guid? ScopeId { get; }
    IOperationStore Store { get; }
    ActionRequest? GetValidatedRequest();
    Guid GetAttemptKey();
    bool VerifyPreboundAttempt(Guid attemptKey, ActionRequest request);
    bool VerifyOutcomePrebinding(OutcomeRequestBinding binding);
    bool AuthorizeCapture(ActionRequest request);
    bool AuthorizeRecovery(OutcomeRequestBinding binding);
    bool TryCapture(Guid handle, OutcomeRequestBinding binding);
    OutcomeRequestBinding? FindBinding(Guid handle);
}
public OutcomeReceiptRecovery(IOutcomeReceiptRecoveryHost? host = null);
public OutcomeCaptureResult CaptureAndExecute();
public ReceiptRecoveryResult Read(Guid correlation);
public ReceiptRecoveryResult ReadHandle(Guid attemptKey);
public static ReceiptRecoveryResult ReadExternal(Func<ReceiptRecoveryResult> completedTransaction);
public enum ReceiptRecoveryStatus { Unresolved, Recovered }
// OutcomeCaptureResult: Guid Handle; ActionResult Result
// ReceiptRecoveryResult: ReceiptRecoveryStatus Status; Guid? CandidateId
public OutcomeRequestBinding(Guid handle, Guid organizationId, Guid actorId, Guid? scopeId,
    string action, Guid correlation, string fingerprint, string legacyFingerprint,
    Guid? requestCandidateId, Guid resultCandidateId);
// OutcomeRequestBinding exposes corresponding get-only properties.
```

The adapter uses the existing `CandidateOperation.Execute`, `IOperationStore.RequireTransaction`,
`FindReceipt(Guid)` and `GetCandidate(Guid)` methods and the actual
validated `ActionRequest`, `Receipt`, and Candidate Core replay fingerprints.
Before submission the host securely issues a distinct opaque attempt key; this
is the handle returned on successful capture. Before mutation, a trusted
server must independently commit an immutable binding of that key to the exact
validated request and attempt. Capture verifies that prebinding, then snapshots
the outcome binding in the same transaction as the mutation and receipt.
An exact engine replay with the same attempt key may
reuse its existing verified handle; an existing receipt without that binding
returns the successful replay with `Guid.Empty` (no recovery handle).
No new handle is issued for a mismatching request. Recovery checks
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

The original `IOutcomeReceiptRecoveryHost.TryBind` and
`OutcomeReceiptRecovery.Read(Guid correlation)` remain source-compatible.
However, a legacy host implementing only `TryBind` now returns unresolved:
correlation plus a previously committed request is not proof of the **current
attempt**, which may have conflicted after its response was lost. To enable
the compatibility path, a trusted host must additionally implement
`IOutcomeReceiptRecoveryAttemptProofHost` and independently prove in the same
transaction that the exact current attempt, with authenticated actor,
organization, scope and authorization, is linked to **this committed receipt**.
That requires trusted immutable linkage created atomically with the original
receipt, not merely matching payload, action, actor, correlation or receipt
fields: a different attempt can have identical fields. Merely looking up the
earlier request by correlation, trusting client hashes, or asserting a flag is
not proof. Existing receipts without such linkage remain unresolved. The host
must establish receipt identity from its authenticated same-transaction store;
the projected `Receipt` has no attempt ID. With valid proof, the original receipt/fingerprint/access checks still
apply. This is an intentional fail-closed behavioral change for unupgraded
hosts; existing implementations compile unchanged, but must be upgraded before
their correlation read can recover an outcome.

**Required host contract, not implemented:** `TryOpen` authenticates the
current server execution context and authorizes its organization/scope
namespace before any binding lookup. It derives actor and organization from
that context, not client identifiers, and uses the same organization,
initiating actor, isolation and transaction for both stores. `GetValidatedRequest`
returns the actual server-validated request owned exclusively by the host;
the host must freeze its mutable values from validation through transaction
completion, including concurrent callers. It must not accept client hashes,
identities, timestamps, or binding objects as proof. `AuthorizeCapture` and
`AuthorizeRecovery` enforce current access and action-specific restrictions;
recovery authorization precedes receipt lookup, and Candidate read access is
checked again. A handle is only an untrusted lookup key, never authorization.
The host must authenticate and integrity-protect the exact handle and fields
in a server-controlled, organization-scoped store; a public binding constructor
is for trusted rehydration only, not client input.

The host must issue each high-entropy key before submission, to the
authenticated actor and organization/scope, and protect issuance and transport.
A key is unique to one submission attempt; never permit a client to select,
replace or adopt a key belonging to another attempt, even with the same
correlation. After receiving the request, the trusted server validates it and
**independently commits** a write-once prebinding of the key to that exact
server-owned validated request and attempt, before starting the mutation
transaction. This must use server-derived current and legacy fingerprints and
authenticated org/actor/scope, action, correlation and request Candidate as
needed; never accept a browser hash, timestamp or identity as proof and never
persist the raw payload, personal contact attributes or validation time in the
prebinding. Identifiers and fingerprints remain sensitive and need protection. It is an
independent durable insert-if-absent with integrity protection and isolation,
not part of the mutation transaction. Preserve it across mutation failure and
rollback; reject any attempted reassignment, including after failure. Protect
keys and sensitive linkable fingerprints, prevent reuse after retention expiry,
and define retention, tombstoning and cleanup under approved policy.

`GetAttemptKey` returns only the server-verified issuance for this invocation.
`VerifyPreboundAttempt` checks the already committed trusted binding against
the frozen server-owned request and current context, and must fail closed if
absent, uncommitted, altered, revoked or mismatched; it must not insert, update,
or reconstruct a binding inside the mutation transaction.
`VerifyOutcomePrebinding` separately verifies that the outcome binding still
matches the committed, unrevoked prebinding before returning a replay or
reading the receipt. An exact retry is
allowed only for that same attempt. The host must carry the actual validated
request securely through the independent prebinding commit and execution,
without concurrent mutation. If that cannot be done after an interruption,
execution is unavailable until an approved safe revalidation path; recovery
never reconstructs an `ActionRequest`.

Separately, `TryCapture` is immutable insert-if-absent, uniquely indexed by
handle and appropriately scoped operation/correlation, and enlisted in the
**same** transaction as mutation and receipt; failure or collision rolls those
writes back, but not the independently committed prebinding. `FindBinding`
reads the trusted outcome store and returns only the binding authenticated
for the exact key. The frontend already has the pre-issued key, but it does not
prove a commit; release the operation result only after commit. The issuer,
independent prebinding transaction, immutable storage, proof host and their
orchestration are all **unimplemented production dependencies**, not proof of
durable persistence or transaction guarantees. Null host and absent binding
fail closed.

`ReadHandle` uses the attempt key and current authorization, never correlation
alone, and never re-executes. A new key for a changed-payload attempt with the
same correlation has no committed binding when the operation conflicts, so a
lost conflict response cannot recover the earlier success. A pre-existing
receipt or an exact replay with a different key also cannot create an
after-the-fact binding. The host must prevent enumeration using scoped access,
high-entropy keys, rate limiting and uniform responses, including
non-disclosing logs and timing/error handling.
To prevent enumeration, the external endpoint must map all denial, missing,
conflict, inaccessible-Candidate and internal-fault cases to the same
unresolved response; it must not expose exception details. `ReadExternal`
is executable translation only when its delegate completes or rolls back and
disposes the entire transaction before returning or throwing. Store/policy
exceptions deliberately propagate out of the transaction so it aborts; perform
that sanitizing translation only outside the transaction, never inside its
callback. A generic unresolved
result cannot distinguish pending, rollback, missing or unavailable storage.

`ActionRequest` performs time-sensitive validation. For example, a manual
schedule whose start has passed cannot be reconstructed with the current clock.
Recovery uses the persisted binding, never reconstructs or revalidates the
request, and stores neither payload nor validation time. No client-supplied
timestamp or fingerprint is accepted. Fingerprints are sensitive and linkable:
protect them and the binding with least privilege, encryption and audit under
approved policies; determine retention and deletion together with receipt and
recovery requirements. Do not log handles, fingerprints, personal data or raw
payloads.

For #57, **proposed metadata only**, not a tenant schema: a separately committed,
protected immutable prebinding contains attempt key, organization, actor,
optional scope, action, correlation, current and legacy fingerprints and
optional request Candidate. A distinct transactionally committed outcome
binding additionally includes the result Candidate. Enforce authenticated
exact-key lookup, scoped correlation uniqueness, integrity, separate prebinding
and atomic outcome insert, and retention controls as above. Physical table/column names, publisher, storage choice, keys, access,
retention, migration and deployment remain approval and implementation
dependencies; no resources are provisioned.

Frontend: obtain and retain the issued attempt key securely **before** sending
the exact operation, and pass it only to the authenticated host for that
attempt. If its response is lost, use that same key with the authenticated
`ReadHandle` integration; show unresolved as pending/unknown rather than
success or failure. A changed payload requires a newly issued key, even when
reusing a correlation; never use the prior key to infer the new attempt's
outcome. An issuance/submit protocol, endpoint and secure client integration
remain unimplemented. Never invent a key or send a hash as proof.
Do not replay a mutation merely because recovery is unresolved; follow the
existing idempotent retry contract and preserve the original correlation.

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
The store resamples its server clock immediately after the potentially blocking
reservation and evidence hooks and throws on lease expiry so the host can roll
back all enlisted writes. This check is not atomic with the subsequent update
or transaction commit: the clock can advance during either. Enforce and
validate actual lease validity at commit in the integrated host, or keep these
mutations disabled; this source alone does not establish that guarantee.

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
   server time before recording the permanent one-attempt claim and all
   required shared resource reservations in that same transaction.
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
`ExternalCreated` exists as a recoverable state. The SDK store now contains a
row-version-fenced, write-once checkpoint primitive, but its trusted policy,
evidence issuer, remote proxy, transaction host and schema remain unimplemented.
The host must authenticate independently verified evidence for the complete
work binding and current lease/fence; uncertain outcomes retain the event and
reservations and cannot overwrite a different event. PR48's
`ICandidateCoreBookingCommands.RecordExternalEvent(CalendarBookingIntent,
string)` lacks this explicit complete binding and must not be used as proof
without A's hardening. The PR48 coordinator's synchronous `Book` calls and
its own provider-attempt claim also require an integration adapter: it must
not acquire a second incompatible claim or open a Dataverse transaction over
provider I/O. There is no adapter or executable coordinator overlay in this
change.

### Current source signatures and PR58 seam

These are source contracts, not registered operations or deployed resources:

```csharp
bool IWorkItemStore.TryReserve(WorkItem leased, DateTime nowUtc);
bool IWorkItemCheckpointStore.IsCheckpointReady(WorkItem expected);
bool IWorkItemCheckpointStore.TryCheckpoint(WorkItem expected, string evidenceHandle, string expectedEventId, DateTime nowUtc);
void IWorkItemReservationPolicy.RequireAtomicReservations(IPluginExecutionContext context, WorkItem item);
void IWorkItemCheckpointPolicy.RequireCheckpointReady(IPluginExecutionContext context, WorkItem item);
string IWorkItemCheckpointPolicy.RequireVerifiedEvent(IPluginExecutionContext context, WorkItem item, string evidenceHandle);
string IServerCheckpointEvidenceSource.GetCheckpointHandle(WorkItem reserved, OutcomeEvidence evidence);
RecoveryStatus RecoveryStatusReader.Read(Guid operatorId, Guid operationId);
RecoveryVerification RecoveryVerificationReader.Read(Guid operatorId, Guid operationId);
```

`RequireAtomicReservations` must validate and reserve all relevant resources
within the claim transaction; on conflict or unavailable reservation hooks the
claim fails, and transaction faults must propagate. The fake reservation set
only models retention: it is not an atomic shared-resource implementation.
`IsCheckpointReady` calls the trusted, read-only `RequireCheckpointReady`
against the current work snapshot. The remote host must implement that
preflight and deny unavailable checkpoint dependencies; interface presence
alone is insufficient, and readiness does not guarantee future success.
`RequireVerifiedEvent` resolves an already persisted, independently
authenticated handle, validates exact work/lease/actor/intent/reference and
event bindings and returns the event ID without provider I/O or writes in the
transaction. The store compares the resolved event ordinally with the expected
event before the checkpoint write; neither the handle nor the expected ID is
itself trusted proof. The verifier and verification reader run outside that
transaction; their host must authenticate the operator before any work or
evidence read, and enforce least privilege. Their identities must come from
trusted context, not client-supplied GUIDs. `TryCommit` here remains disabled.

The supplied read-only review of PR58 at `a36344e7` identifies
`CoordinatorBookingDispatch.ReadClaimedIntent(WorkItem)`,
`IsCurrent(WorkItem, CalendarBookingIntent)` and
`TryCheckpoint(WorkItem, CalendarBookingIntent, string)`; its `Dispatch` and
`DispatchPrepared` are disabled. `Stage2BookingTransaction.TryClaim(WorkItem,
BookingProviderAttemptClaim)`, `TryCheckpoint(WorkItem, BookingProviderOutcome,
Guid proofId)`, and `TryCommit(WorkItem, Guid outcomeId, BookingProviderOutcome,
EvidenceDisposition, Guid proofId)` also presently fail closed. These are
review-reported signatures, not components present or tested in this checkout.
Integration must map the current string evidence handle to the Stage2 proof ID
only via a trusted issuer and exact transactional revalidation, and map the
provider outcome and complete claimed intent without accepting DTOs or event
strings as proof. A successful Stage2 transaction must atomically compose the
work-row checkpoint/terminal writes and all associated business state; avoid
separate commits or duplicate implementations. Unify the coordinator's
`TryBeginProviderAttempt` with the one Stage2/work claim and shared resource
reservation boundary before enabling dispatch; never acquire a second claim
or introduce another dispatcher. Proving compatible lifetimes, atomicity and
external quiescence remains a P0 integration blocker. Direct retrieval of PR58
and the comment failed in this session; no combined build is claimed.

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

Latest local result: **266 assertions passed, exit 0**. The previously recorded
receipt-recovery baseline was 206 assertions (previous run: 181; original
documented baseline: 156); those receipt tests remain in the suite.
`dotnet test tests/RuntimeRecovery/RuntimeRecovery.Tests.csproj --no-restore
--verbosity normal` also exited 0, but this executable project has no test
adapter and that command executed **0 tests**; the `dotnet run` command above
executes the assertions. The receipt cases exercise the actual
`CandidateOperation` and `IOperationStore` types across all ten mutation
actions with synthetic storage, including pre-issued-key lost-response
recovery, changed-payload conflict, legacy-host compatibility, exact replay,
independently committed prebinding across rollback, refused reassignment,
identical old receipts from another attempt, competing capture, simulated rollback, handle substitution,
authorization denials and recovery after manual-schedule time has passed.
The fake host and rollback are not proof of production authentication,
Dataverse transaction behavior, or deployment.
The suite also links the actual SDK store against Microsoft.CrmSdk.CoreAssemblies
9.0.2.60 and a synthetic `IOrganizationService` and plug-in-context fake.
It exercises SDK metadata readiness, row-version requests, race, rollback
modeling, server clock, policy denial, quiescence, stale leases and fault
propagation. It is not a deployed Dataverse transaction or provider test.
Additional cases cover missing hooks, checkpoint response loss and event
retention, modeled reservation retention on ambiguous provider and checkpoint
responses, independently verified binding mismatches, read authorization and
read-only verification, missing checkpoint-policy readiness, exact event
mismatch, and simulated lease expiry inside the reservation and evidence
hooks. The synthetic rollback enlists a fake reservation set; it does not
prove real resource reservation atomicity or lease validity at commit.
The suite exercises lease
contention, expiry equality, stale internal commits,
blocked recovery during in-flight I/O, explicit authorization, unknown and
forged evidence, rollback simulation, and no retry. In-memory locking and
rollback simulation are not Dataverse, provider, or identity acceptance.

The coordinator still needs A's trusted enqueue/claim/checkpoint/outcome and
authorized terminal replay, B's shared resource reservations, and D's verified
transport, trusted evidence, and external fencing/quiescence. The current
work does not implement duplicate-correlation enqueue, a production-ready
checkpoint host, request status/replay routing, pending-room handling, or live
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
