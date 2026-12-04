# Worker/coordinator composition tests

Run `dotnet run --project tests/RuntimeWorkerComposition/RuntimeWorkerComposition.Tests.csproj`.
This source-linked synthetic test exercises the real worker, coordinator and
Graph adapter with synthetic persistence, provider and authority boundaries.
It is not a deployment or end-to-end Dataverse integration test.

The public and prepared coordinator dispatch paths remain disabled. The tests
cover that denial, independent event readback with keyed reference provenance
and explicit quiescence, missing attendee and changed-reference rejection, and
lease expiry during verification. They also check that the bound original
intent version survives a claim row-version change. Test fakes are not evidence
of production authorization, durability, transaction isolation or external-write
quiescence.

No host or registration is enabled here. An authenticated evidence handoff and
an SDK-backed worker/provider adapter are not implemented. Production requires separately reviewed
authenticated worker and issuer identities, short transaction-bound claim,
checkpoint and outcome operations, protected signing and provenance keys,
independent provider readback, and enforceable external-write quiescence. The
v2 provenance binds the original enqueue intent version while separately
checking current mutable state. A lease, process lock or empty provider lookup
does not prove quiescence. No provider connection, schema, tenant configuration,
or deployment is established by these tests.
