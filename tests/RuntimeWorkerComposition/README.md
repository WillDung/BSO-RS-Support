# Worker/coordinator composition tests

Run `dotnet run --project tests/RuntimeWorkerComposition/RuntimeWorkerComposition.Tests.csproj`.
This is an isolated source test using synthetic work, intent and Graph transport
boundaries; it is not an end-to-end integration or deployment test.

The public coordinator dispatch is deliberately disabled. The test-only adapter
invokes the internal prepared composition to exercise binding checks, the
single preclaimed create, and failure behavior without enabling a runtime host.
The lifecycle does not persist or commit outcomes; unavailable outcome operations
fail explicitly and require reconciliation.

An executable deployment requires a separately reviewed host with authenticated
worker identity distinct from the original actor, a complete keyed provenance
binding including current mailbox and CV references, a real matching availability
query, authenticated transaction-scoped checkpoint and outcome operations,
independent provider readback, and enforceable external-write quiescence. The
current ID-only reference digest and a lease or local lock do not establish these
properties. No policy implementation, provider connection, Dataverse registration,
or tenant configuration is established by this test.
