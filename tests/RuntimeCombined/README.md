# Combined runtime boundary tests

Run `dotnet run --project tests/RuntimeCombined/RuntimeCombined.Tests.csproj`.
This source-links the actual API and command dispatchers, capability grant,
booking persistence, reservation store, and worker/store. The SDK service,
authorization, context, and transaction rollback are synthetic. One request
crosses API dispatch, persisted grant consumption, and intent persistence to
the disabled real reservation store; it verifies rollback and re-entry with
the same grant. A separate command-dispatcher path uses the enabled real
reservation store, synthetic lock rows, and persisted schedule bindings to
create three claims and verify replay. A failing synthetic work hook checks
rollback after claim creation. The disabled work store separately prevents
worker dispatch.

**This is not a successful combined runtime E2E.** The API intent adapter is
test-only and deliberately fails at the reservation boundary; the positive
command path uses a no-op synthetic work hook, not a work item. No work-item
enqueue, atomic reservation/work/provider claim, worker-to-coordinator
dispatch, trusted outcome/quiescence, or real connector invocation is tested.
The existing synchronous booking harness is source-linked only for fixtures;
its standalone tests are not run or counted here. Synthetic rollback does not
prove Dataverse transactional behavior or reservation concurrency; the
synthetic service is not a complete Dataverse query implementation. Production entrypoints remain
disabled and this harness does not authorize activation or tenant access.
