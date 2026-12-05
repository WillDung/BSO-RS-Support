# P0 Runtime E — schema proposal and release-candidate packaging

**Status:** source-only proposal and offline release guard. No booking schema,
Custom API, plug-in step, Flow, worker, connection reference, role, key, or
environment binding is created, registered, activated, or deployed here.
Production booking remains disabled, `IsOperational=false`, Manual Scheduling
is unchanged, and B1/B2 remain unresolved.

## Provenance and source boundaries

This workstream is incremental to the PR57 `main` base
`58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`. The source contract it depends on
is the detached PR48 baseline
`3052cabcb032c3231e811e3e1fa083ebabd394e0` and its exact PR46 dependency
`bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8`; PR48 remains a separate draft and
is not merged or copied into this patch. The pinned source-candidate manifest
and selected source hashes are in
[P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json](P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json).
The PR48 source tree was validated in a detached worktree because the task
branch is based on `main` and does not contain its booking additions.

The PR48 review and workstreams A–D report executable synthetic source and
typed interfaces, but no production dispatcher, registered booking API,
approved schema, connector binding, or worker host. In particular, PR48's
SDK-backed persistence bridge is test infrastructure, not a production
dispatcher or proof of a live Dataverse transaction. The new builder consumes
explicit input handoffs; it does not copy, recreate, or claim the PR48 patch.

## Proposed metadata and integration contract

The exact names, types, ownership, keys, API/step names, transaction boundaries,
privilege boundary, configuration dependencies, migration, and rollback
proposals are machine-readable in
[P0_RUNTIME_SCHEMA_PROPOSAL.json](P0_RUNTIME_SCHEMA_PROPOSAL.json). The
solution-folder note at
[`solutions/BookingRuntimeMetadata/README.md`](../solutions/BookingRuntimeMetadata/README.md)
explicitly is not unpacked/exported Solution metadata and adds no active
registration.

The proposal reuses PR48's `os_sr_bkgr` grant and additive `os_sr_intv` intent
fields as unapproved proposals. It adds proposals for stable
Candidate/Round and shared TA/room slot locks (`os_sr_bkrs`) and a unique
operation-keyed worker outbox (`os_sr_bkow`). New abbreviations remain proposals
pending the shared naming-dictionary review. Candidate/Round and resource
bucket locks must be committed with stage-1 intent creation; their existence
does not make Graph calendar availability atomic or prevent unrelated external
actors from booking.

The typed proposal separates the synchronous transactional APIs
`os_sr_bkreq` (`RequestRound1Booking`) and `os_sr_bkout`
(`RecordBookingOutcome`) from read-only capability/status APIs and external
orchestration. The provider call occurs outside a Dataverse transaction.
Server-derived actor, scope, references, Career, CV, writer and connector
identity are not client inputs. Exact API parameters, worker identity, key
values, Choice integers, connector binding and role privileges remain
unresolved; nothing here authorizes changing the existing manual operation.

## Integration checkpoint E-02: recovery, provenance and console stage

The incremental pins are PR54 B-02
`c38d81bbc56f623ca04cf0ee971786c14a1d2681`, PR58 C-02/C-03
`28a9071c8d21c537605436c1d7d74b12a2f199bf`, and PR60 A-02
`b7e167cf60e8de3959d429e520f9873c25a2f1c5`. Their exact source file hashes,
unversioned peer-contract declarations, and the PR60 staging script/test hashes
are recorded in the release-candidate manifest. The source pin is not a claim
that these peer changes are merged or approved.

The pinned B-02 recovery adapter consumes receipt format `"1"` and can return
only `Unresolved` or `Recovered`. Its source does not provide a durable request
snapshot/handle and does not itself persist organization, actor or scope.
Runtime E therefore proposes its own recovery-binding contract version `"1"`
without assigning a version to B-02. A trusted host must authenticate the
actor/organization, derive scope, resolve an immutable server-side binding,
check Candidate access and bind the original action/fingerprint before
recovery. A missing receipt is `Unresolved`, never permission to retry.

An opaque short-lived handle resolving to the minimum nonpersonal binding is
preferred. If the existing adapter requires `ActionRequest` values, exact
snapshot fields/storage remain an explicit dependency: retain only what the
approved adapter strictly needs, protect it server-side, and fail closed if a
valid binding would require disallowed data. Do not mutate historical/fenced
receipts or invent missing identity values. No recovery table, column, key,
retention value, or migration is approved. Audit must record a nonpersonal
lookup/binding/authorization/outcome trail; TTL, key ownership, legal hold and
deletion remain open decisions.

The pinned C-02/C-03 provenance contract uses
`bso-reference-provenance-url-v3` and CV reference version
`candidate-url-v1`. Its scope is an HTTPS URL reference only; it is not CV
bytes/content or permission to fetch it. Raw URLs, CV content, provider
payloads, credentials and unnecessary PII must not enter recovery snapshots,
audit or outbox payloads. Stage 2, terminal dispatch, recovery, schema
approval, identity binding and API registration remain disabled/unapproved.

Runtime E consumes—not rebuilds—PR60's verified offline stage inventory. The
exact six-resource set includes `candidate-console.css`; inventory, file set,
paths and SHA-256 values are validated, with missing, extra, tampered, or unsafe
files rejected. The pinned inventory SHA-256 is
`14f47e81882b5c888ac09dcf84ab1c7634f717ebae7da501e418d7d9bfa9d8d8`.

## Deterministic offline candidate builder

Run the standalone guard suite with:

```powershell
pwsh -NoProfile -File tests/RuntimeRelease/RuntimeRelease.Tests.ps1
```

For an explicitly non-production validation/build, use
`-Mode SYNTHETIC_OFFLINE` and an external handoff containing only the exact
pinned B-02/C-02/C-03 source files, verified PR60 stage, and sanitized recovery
fixture:

```powershell
pwsh -NoProfile -File scripts/Test-BsoRsBookingRuntimeCandidate.ps1 `
  -Mode SYNTHETIC_OFFLINE -InputManifestPath <synthetic-handoff.json>
pwsh -NoProfile -File scripts/Build-BsoRsBookingRuntimeCandidate.ps1 `
  -Mode SYNTHETIC_OFFLINE -InputManifestPath <synthetic-handoff.json> `
  -OutputPath <external-output.zip>
```

This mode does not satisfy or impersonate any approved release handoff. Its
bundle is marked synthetic-only/non-importable, retains the checked-in
production blockers, and always reports `deploymentEligible=false`,
`sourceBundleBuilt=false`, `IsOperational=false`, and booking/dispatch gates
disabled. The ordinary `APPROVED_RELEASE` mode still requires every approved
handoff and its evidence files; absent or incomplete inputs block it.

The source validator checks exact PR48 dependency and historical hashes,
proposal schema-name collisions, pinned B-02/C-02/C-03/A-02 provenance and
contract versions, fail-closed runtime gates, allowed roots, approval-evidence
integrity, and the exact six-resource stage inventory including CSS. Evidence
hashes do not authenticate an approver; the responsible human approval
process must verify identity and authority. Both modes require a new output
path outside the repository. Neither creates or claims a Dataverse solution
export, managed package, PAC pack, deployment package, or activation-ready
artifact.

The checked-in manifest is deliberately incomplete:
`deploymentEligible=false`, `packageBuilt=false`, no binding/tenant values,
and explicit missing-input statuses. It is distinct from PR48's source
candidate manifest and from any eventual integrated release manifest.
No hash of an absent export is invented. Source tests cannot establish
runtime behavior or deployment eligibility.

## Proposed security, audit and ALM gates

- Candidate business state remains authoritative in Dataverse. All critical
  transitions require the approved server operation and append-only receipts.
- No new BSO native table mutation privilege, role assignment, or direct
  grant/reservation/outbox access is proposed. Exact API and worker identities
  and least-privilege execute/read/write privileges require separate review.
- The initiating BSO identity, Dataverse worker identity and Microsoft 365
  connector identity stay separate. A fixed Flow-owner connection must not
  impersonate the BSO.
- New table auditing is proposed only. The audit assessment records
  organization auditing OFF and the configured retention value as unapproved;
  neither that value nor another workflow's retention is adopted as policy.
- Alternate-key activation, migration, audit retention, cleanup, worker
  registration, connector configuration, rollback rehearsal and production
  enablement remain dependencies/open decisions. No new key is activated.
- Do not change existing historical release manifests/pins. Preserve
  `os_sr_intv` manual/legacy rows, `os_sr_oprc` evidence and Candidate Core
  controls. Never fabricate exports, environment bindings, or package hashes.

## Validation record

The exact PR48 baseline was validated in a detached worktree, with only
Runtime E-owned files overlaid. These protected regression commands exited `0`:

| Command | Result |
|---|---:|
| `dotnet run --project tests/BookingPersistence/BookingPersistence.Tests.csproj` | 80 assertions |
| `node --test tests/CandidateConsoleBookingApi.test.cjs tests/CandidateConsoleBookingContext.test.cjs` | 12/12 |
| `node --test tests/CheckCalendar.Integration.test.cjs` | 13/13 |
| `node --test tests/CandidateConsoleScheduling.test.cjs` | 40/40 |

For E-02, the standalone Runtime E suite reported 25 checks passed. The local
synthetic-only handoff used 12 exact pinned peer source files, the six PR60
resources plus inventory, and one sanitized nonpersonal recovery fixture. On
the detached PR48 overlay:

| Command | Result |
|---|---:|
| `pwsh -NoProfile -File tests/RuntimeRelease/RuntimeRelease.Tests.ps1` | 25 checks; exit 0 |
| `pwsh -NoProfile -File scripts/Test-BsoRsBookingRuntimeCandidate.ps1 -Mode SYNTHETIC_OFFLINE -InputManifestPath /tmp/bso-rs-synthetic-e02-handoff.json` | `SYNTHETIC_OFFLINE_VALIDATION_PASSED`; 21 verified inputs; exit 0 |
| `pwsh -NoProfile -File scripts/Build-BsoRsBookingRuntimeCandidate.ps1 -Mode SYNTHETIC_OFFLINE -InputManifestPath /tmp/bso-rs-synthetic-e02-handoff.json -OutputPath /tmp/bso-rs-runtime-e-synthetic-candidate.zip` | synthetic-only non-importable bundle; 21 verified payloads; exit 0 |

Bundle SHA-256: `581cd1c2d0046683776292ec40022556be9e615e5cdf1a07d2c22ec0a9868f79`.
The archive contained 21 verified payloads plus its bundle manifest; inspection
confirmed the six stage resources including CSS, the source inventory, nine
unresolved production handoffs, and false export/package/deployment flags. It
is a local synthetic artifact outside the repository, not a release package.

The incomplete-stage proof removed `candidate-console.css` from an otherwise
verified synthetic input root. The validator exited `1` with
`CONSOLE_STAGE_RESOURCE_MISSING`; the builder exited `1` and did not create its
requested output archive. The standalone tests also cover missing inputs,
tampered hashes, unsafe roots, accidental enablement, schema collisions,
historical pins, incompatible receipt/CV-reference versions, and missing/extra
stage files. On the main-based PR57 branch, default validation remains blocked
because PR48 source dependencies and all approved exports/configuration are
absent; that is an expected provenance/input blocker, not a synthetic
validation failure.

These synthetic offline checks are not runtime acceptance. No tenant, PAC,
Dataverse, Graph, registration, deployment, merge or publication operation was
performed. The Windows combined-source CI run remains approval-gated and was
not waited on or bypassed.

See [Master Production Rules](../MASTER_PRODUCTION_RULES.md),
[Security Model](SECURITY_MODEL.md), [Dataverse Audit Policy](DATAVERSE_AUDIT_POLICY.md),
and [Rollback Plan](ROLLBACK_PLAN.md).
