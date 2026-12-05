# Combined runtime boundary tests

Run `dotnet run --project tests/RuntimeCombined/RuntimeCombined.Tests.csproj`.
The harness source-links the actual API composition and dispatcher, capability
grant store, command dispatcher, intent and receipt persistence, reservation
composition/store, and work-item composition/store. A synthetic SDK boundary
routes the nested command in the same simulated transaction and models identity,
metadata and rollback. Synthetic settings and policy assume that competing
manual paths and provider dispatch are disabled; they are not a trusted host
or evidence that those guarantees hold in an environment.

Online and Onsite submissions each exercise grant consumption, persisted intent
and receipt, two or three reservation claims, and one real work row. Exact
replay verifies existing claims and work without recreating them; changed
requests and missing work or claims fail closed. A work-row creation fault,
inactive work key, disabled reservation, and missing boundary guarantees test
rollback; the same grant and operation can be retried after rollback. Invalid
transaction context, missing caller write access, and an unconfigured worker
store are also rejected. The work query correlation is reserved for a future
query, not proof of availability. Its identifier-only reference digest does not
establish mailbox, address or CV provenance.

**This is not a successful combined booking E2E.** Candidate state remains
waiting and no provider call, verified outcome, Candidate transition, or
worker-to-coordinator execution is tested here. The public coordinator bridge
and provider mutations remain disabled. A trusted scope resolver, shared manual
reservation boundary, worker identity, complete keyed reference provenance,
independent outcome verification, quiescence and commit bridge remain
dependencies. The caller-write-access requirement is not proven compatible with
the documented BSO role. Synthetic SDK metadata and rollback do not establish
live Dataverse keys, permissions, transaction isolation, or concurrency.
The standalone booking-persistence harness is source-linked for fixtures; its
own tests are not run or counted here. No tenant access, registration,
deployment, or activation is implied.
