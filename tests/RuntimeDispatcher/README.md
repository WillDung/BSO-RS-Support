# Runtime dispatcher tests

Run `dotnet run --project tests/RuntimeDispatcher/RuntimeDispatcher.Tests.csproj`.
These tests use synthetic SDK boundaries; they do not prove Dataverse transaction
isolation, registration, schema approval, backfill, or deployment readiness.

The concrete reservation and work-item adapters require trusted host policies and
settings. No production implementation of those policies or enabled entrypoint is
provided. The shared-boundary policy must cover competing manual scheduling and
safe, schedule-linked cancellation proof. Work may be enqueued only while provider
dispatch is disabled. The stored reference fingerprint binds identifiers and
interval only: it is **not** complete mailbox, candidate-address, or CV provenance.
Provider/outcome mutations are disabled until complete trusted provenance and a
distinct worker identity policy exist; initiating-user context is never replaced.

Exact replay verifies existing reservations and work without creating either.
Replay after a legitimate reservation release currently fails closed because a
schedule-linked terminal release proof is unavailable. It is not supported by
these adapters, and must not be enabled by bypassing that verification.

## Candidate Core receipt recovery

The adapter `OutcomeReceiptRecovery.cs` matches PR #54 B-02
`225b1388d48f0e1a5c0e8809b6901cb34f255e6d`. The source-only dispatcher
accepts an opaque handle, obtains a server-owned original validated request
through `ITrustedRecoverySnapshotSource`, checks the synchronous caller context
and requires `IRecoveryAuthorization` before reading. The outer
`ReceiptRecoveryApi` converts faults to unresolved only after the transaction
boundary. A missing receipt is not evidence that an action did not execute.
There is no automatic retry.

Neither a durable snapshot source nor a current authorization implementation is
provided or registered. The future source must authenticate the handle and
bind organization, actor, scope, action, correlation, fingerprint and original
validated request; it must not reconstruct the request from browser data or
backdate validation. Its retention, protected storage and migration require
approval. The caller-service `DataverseStore` factory is unscoped only; it
requires receipt read privileges and rejects synthetic scopes. A scoped host
must separately enforce existing isolation and current access. No endpoint is
enabled, and the proposed seam must be reconciled with PR #54 B-02 before
integration. B-02 requires independent prebinding to the exact submission
attempt; the current dispatcher does not implement that proof and its legacy
`Read` therefore returns unresolved even for a matching receipt. A matching
fingerprint alone cannot distinguish an identical earlier attempt. The
test-only proof host is not an issuer or production binding. Tests use synthetic requests and an SDK double, not live security,
transaction isolation or evidence of deployed storage.
