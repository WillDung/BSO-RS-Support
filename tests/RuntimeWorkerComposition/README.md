# Worker/coordinator composition tests

Run `dotnet run --project tests/RuntimeWorkerComposition/RuntimeWorkerComposition.Tests.csproj`.
This is an isolated source test using synthetic work, intent and Graph transport
boundaries; it is not an end-to-end integration or deployment test.

The public and internal prepared coordinator dispatches are disabled; a worker
lease or an in-process flag cannot authorize provider creation. The synthetic
tests exercise that denial, independent event readback with keyed reference
provenance and explicit quiescence, missing attendee and changed-reference
rejection, and lease expiration during outcome verification. The verifier emits
transient evidence only; it does not persist a proof or commit an outcome.

An executable deployment requires a separately reviewed host with authenticated
worker identity distinct from the original actor, a complete keyed provenance
binding including current mailbox and CV references, a real matching availability
query, an authenticated durable proof issuer/store, transaction-scoped checkpoint
and atomic outcome operations, and enforceable external-write quiescence.
Persisted V2 claim integration is required before dispatch can be enabled.
A lease or local lock does not establish quiescence. No trusted host, protected
provenance key, provider connection, Dataverse registration, or tenant
configuration is established by this test.

The enqueue fingerprint binds the intent row version, but the persisted V2
provider claim updates that intent and advances its row version. A fresh
resolver using the current row version will therefore reject the original
fingerprint after the claim. The synthetic readback test does not model this
update and does not resolve that incompatibility. Dispatch, checkpoint and
outcome must remain disabled until a reviewed design binds an immutable intent
snapshot or safely transitions the binding while independently validating
current mutable references and claim/fence state. Reusing an old row version as
if it were current is not a solution.
