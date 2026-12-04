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
