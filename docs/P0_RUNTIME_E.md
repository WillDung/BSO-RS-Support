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
The quoted historical validation was performed on the PR48 source tree in a
detached worktree. The current checkout contains a separate, changing source
overlay; it is not assumed byte-identical to PR48.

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
Candidate/Round and shared TA/room claims (`os_sr_bkrs`), serialization rows
(`os_sr_bklk`), and a unique operation-keyed worker outbox (`os_sr_bkw`).
The lock and claim field proposals follow the current
`solutions/CandidateCore/BookingRuntime/ReservationStore.cs`; their schema,
key names, activation and lifecycle are not approved or deployed. The latter name, fields, state
labels and `os_sr_bkw_ak_corid` are reconciled against the exact PR54 source
`047bc0a34ba9ef6db5fff08272fd5fac1b2f4514`, specifically
`solutions/CandidateCore/BookingRuntime/WorkItemDataverseStore.cs` and
`WorkItem.cs`; they remain source proposals with no provisioning evidence. The
earlier E name `os_sr_bkow` was only proposed in this source and is not a
rename/migration instruction. Naming and schema approval remain outstanding.

The owner-approved design uses **exact half-open UTC intervals**, not
15-minute bucket reservations. The current source checks that booking endpoints
are 15-minute aligned, but stores exact intervals and compares overlaps;
manual claims are not subject to that alignment check. It uses pre-existing
`os_sr_bklk_key` rows and conditional `os_sr_bklk_tok` updates to serialize
Candidate/Round and resource checks; this remains a source-only mechanism
pending live validation. The intended boundary puts overlap checks and
exact interval reservation writes in the same intent transaction;
Candidate/Round exclusion, grant consumption, receipt and work item belong to
that transaction. A resource conflict exists when `existingStart < newEnd`
and `newStart < existingEnd`; adjacent endpoints do not overlap. Onsite needs
both TA and room; Online needs TA. The mutex/overlap model is a source proposal,
not a verified or wired Dataverse lock. Before enabling, verify live
concurrent conditional updates, transaction isolation and overlap visibility,
rollback, key activation and manual-scheduling participation. Unknown provider
outcomes retain reservations until reconciled; timeout or lease expiry is not
proof of non-creation. Confirmed intervals remain committed until authorized
cancellation or rescheduling durably frees them. Even a verified local lock
cannot make Graph atomic or block outside calendar actors.

Live release gates also include trusted-writer and actor authorization,
approved connector identity and transport behavior (including timeout,
redirect and header handling), provider-side outcome reconciliation, audit and
privacy controls, and approved deployment/rollback evidence. These are
dependencies, not claims that a tenant or provider was tested.

The typed proposal separates the synchronous transactional APIs
`os_sr_bkreq` (`RequestRound1Booking`) and `os_sr_bkout`
(`RecordBookingOutcome`) from read-only capability/status APIs and external
orchestration. The provider call occurs outside a Dataverse transaction.
Server-derived actor, scope, references, Career, CV, writer and connector
identity are not client inputs. Exact API parameters, worker identity, key
values, Choice integers, connector binding and role privileges remain
unresolved; nothing here authorizes changing the existing manual operation.

## Deterministic offline candidate builder

Run the standalone guard suite with:

```powershell
pwsh -NoProfile -File tests/RuntimeRelease/RuntimeRelease.Tests.ps1
```

The source validator checks exact PR48 dependency and historical hashes,
proposal schema-name collisions, fail-closed feature values, allowed path
roots, input identities, approval-evidence file integrity and SHA-256 values.
Evidence hashes do not authenticate an approver; the responsible human
approval process must verify identity and authority. The builder requires a
new output path outside the repository and refuses to create any bundle when a
required approved export/schema/API-step/worker/connector/configuration input
is missing or inconsistent. If a complete approved handoff is later supplied,
the builder creates only a deterministic **non-importable source-candidate
bundle**; it never creates or claims a Dataverse solution export, managed
package, PAC pack, deployment package, or activation-ready artifact.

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

On the detached PR48 baseline, before this workstream's edits, these offline
commands all exited `0`:

| Command | Result |
|---|---:|
| `dotnet run --project tests/BookingPersistence/BookingPersistence.Tests.csproj` | 80 assertions |
| `node --test tests/CandidateConsoleBookingApi.test.cjs tests/CandidateConsoleBookingContext.test.cjs` | 12/12 |
| `node --test tests/CheckCalendar.Integration.test.cjs` | 13/13 |
| `node --test tests/CandidateConsoleScheduling.test.cjs` | 40/40 |

After overlaying only this workstream's owned files onto the detached PR48
tree at the exact pinned commit, all five offline commands exited `0`:

| Command | Result |
|---|---:|
| `dotnet run --project tests/BookingPersistence/BookingPersistence.Tests.csproj` | 80 assertions |
| `node --test tests/CandidateConsoleBookingApi.test.cjs tests/CandidateConsoleBookingContext.test.cjs` | 12/12 |
| `node --test tests/CheckCalendar.Integration.test.cjs` | 13/13 |
| `node --test tests/CandidateConsoleScheduling.test.cjs` | 40/40 |
| `pwsh -NoProfile -File tests/RuntimeRelease/RuntimeRelease.Tests.ps1` | 15 checks |

Before the later lock-metadata reconciliation and fixture relocation, the
Runtime E suite passed 19 synthetic checks. The
current checkout validator remained blocked with `INPUT_HANDOFF_MISSING`,
`PR48_INCREMENTAL_SOURCE_HASH_MISMATCH` and `SOURCE_DEPENDENCY_HASH_MISMATCH`.
No candidate bundle was built.

These are synthetic offline checks, not runtime acceptance. The
validator pins exact PR48 bytes, so it must report any source-overlay drift
rather than quietly accepting this combined checkout; approved handoff inputs
remain missing and no bundle was built. The
Windows combined-source CI run is approval-gated (`action_required`) with zero
jobs and no failed-job logs; it was not waited on or bypassed.

See [Master Production Rules](../MASTER_PRODUCTION_RULES.md),
[Security Model](SECURITY_MODEL.md), [Dataverse Audit Policy](DATAVERSE_AUDIT_POLICY.md),
and [Rollback Plan](ROLLBACK_PLAN.md).
