# Worker recovery source: offline qualification only

The worker and store originate from PR54 pin
`047bc0a34ba9ef6db5fff08272fd6fac1b2f4514`. The pinned `Recovery.cs` and
`OutcomeEvidence.cs` are included as `WorkRecovery.cs` and
`WorkOutcomeEvidence.cs`, respectively. CandidateCore compiles its local work
model and store; AvailabilityQuery compiles the worker and source-links the
shared work model and evidence. These separate assemblies contain distinct CLR
copies of the linked types; future cross-assembly composition requires an
explicit contract or authenticated proxy rather than assuming type identity.
Source inclusion does not register or enable a runtime entrypoint.

Run `dotnet run --project tests/RuntimeRecovery/RuntimeRecovery.Tests.csproj`.
The tests use synthetic stores, identities, outcomes and SDK responses. They do
not prove live Dataverse concurrency, external quiescence, provider behavior,
authorization, or reservation enforcement.

The transition lease is rechecked after the authorization hook and immediately
before its conditional work-row update. This incorporates the corresponding
guard from PR54 `9caba7016a90fe0eaacbcc03e374d46aeaddcb24`; it is not the
complete checkpoint integration or a commit-time lease guarantee. The remaining
PR54 delta requires reconciliation with the combined coordinator and its
transaction and evidence contracts. It has not been overlaid here.

## Required integration before activation

- Supply an authenticated host/proxy with one separate Dataverse transaction
  per store operation. The server policy must authorize the actual execution
  identity, enforce active metadata/key and UTC behavior, and bind enqueue to
  the original intent and receipt in the same transaction. The originating
  actor, worker, recovery operator, Dataverse writer, and calendar connector
  are distinct identities; request GUIDs are not authentication.
- Combine the work claim with the existing V2 provider-attempt claim and
  Candidate/Round and shared TA/room reservations in an approved atomic
  operation. Do not layer two independent claims or hold a Dataverse
  transaction across provider I/O. Preserve reservations and event checkpoints
  for uncertain outcomes, including timeout and process suspension.
- Provide independently authenticated evidence and a durable external
  fencing/idempotency mechanism or verified stop/drain protocol proving that
  every earlier dispatcher can neither begin nor complete a future write.
  Expired leases and negative event searches are not that proof. Without it,
  recovery must remain reconciliation-required.
- Implement a privileged write-once event checkpoint and an atomic fenced
  outcome transaction that revalidates current bindings and commits the
  applicable Candidate, schedule, History, distinct terminal receipt and work
  state together. `WorkItemDataverseStore.TryCommit` intentionally returns
  false. Its enqueue creates only a work row subject to a policy hook.
- Compose the worker and model into a separately approved host after resolving
  assembly identity, contracts, schema, security, transaction boundaries,
  operational ownership and end-to-end tests. No dispatcher or production
  verifier is provided here. No schema, registration, permission, deployment
  or external runtime behavior is established by these sources.

The PR48 synchronous coordinator still performs its own V2 attempt claim.
There is no proven atomic bridge to the work claim or resource reservations,
so invoking it from this worker would risk inconsistent claims or unsafe
external calls. It is intentionally not wired.
