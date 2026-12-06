# P0 Runtime E-03 — offline release qualification and component deltas

**Status:** source-based qualification plan only; no release is qualified and
`deploymentEligible=false`. This is additive to the E-02 handoff in
[P0_RUNTIME_E.md](P0_RUNTIME_E.md). It does not change the E-02 manifest,
historical release pins, shared state/model documents, or peer-owned source.
No target, PAC, Dataverse, provider, merge, publish, or deployment operation
was performed.

## Current source facts and blockers

The candidate evidence is pinned in
[P0_RUNTIME_RELEASE_QUALIFICATION_E03.json](P0_RUNTIME_RELEASE_QUALIFICATION_E03.json).
It records PR48 `3052cabcb032c3231e811e3e1fa083ebabd394e0`, its PR46 dependency
`bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8`, and the separately fetched current
heads PR54 `225b1388d48f0e1a5c0e8809b6901cb34f255e6d`, PR58
`a36344e7deeee0c3e9a3c8135db2afdfe298ad84`, and PR60
`ba24276ca551d12daeb8058140b091a7a892a251`. These heads are not represented
as an integrated tree. In particular, PR54 recovery changes do not become
part of PR58 merely because both are pinned here. Reconcile contracts and
regenerate a *new* candidate manifest after a separately authorized
integration; preserve the historical manifest pins.

The checked-in [release updater contract](RELEASE_UPDATER_CONTRACT.json)
currently sets both `dispatch.signingAllowed` and
`dispatch.signingKeyPathAllowed` to `false`. No approved signer, signing
service, or signed build procedure is present in the reviewed source. The
offline verifier can cryptographically check detached CMS signatures only
when the operator supplies a separately authorized signer thumbprint; it
never signs, creates artifacts, grants trust, or changes the release policy.
That verification capability does not override the current signing prohibition.
There is therefore **no approved signed build path** and no track can be
qualified for release by this work.

Current-state records continue to distinguish source from deployment:
`IsOperational=false`, the `os_sr_avchk` Flow is Draft/OFF with effective
connector identity unverified, and full booking schema/identity/registration
remain unapproved. See [Current State](CURRENT_STATE.md) and the existing
[schema proposal](P0_RUNTIME_SCHEMA_PROPOSAL.json). The E-02 synthetic bundle
is not an importable solution or runtime package.

## Minimal source component deltas

The hashes below compare PR60 source with the pinned `main` source baseline,
not with an installed environment. The exact installed target may have a
different version, identity, draft, or served state; that must be established
by fresh external evidence before any release decision.

| Track | Minimal source delta | Component boundary and current disposition |
|---|---|---|
| Manual Scheduling / Console | `os_/bso/candidate-console.html`, `os_/bso/candidate-console.css`, `os_/bso/candidate-console.js` | The PR60 offline stage contains six resources, including CSS, and validates all six hashes. Only these three resources differ from the pinned `main` source. The stage script labels its output `OFFLINE_PROTOTYPE_NOT_IMPORTABLE`; there is no approved importable Console builder or signing route. It is the only independently bounded source delta, **not an independently releasable artifact today**. No schema, API, role, Flow, or Candidate Core delta is included. |
| Read-only Free/Busy | Flow `os_sr_avchk`, Custom API `os_sr_avq_complete`, package `os_sr_avqg_pkg` version `1.0.3` | The existing Phase 2.2D build script defines a two-root unmanaged solution delta (Flow type 29 and Custom API type 10036) and consumes a separate Availability Query package. The API adds optional String input `ProviderResponse` to the nine-input source contract; the Flow candidate uses `InvokeHttp`, not the legacy `FindMeetingTimes_V2` action. A fresh unpacked baseline, package, exact target identities, trusted-result handoff, connector identity, and signed build path are dependencies. The source boundary is separate, but the track is **blocked**. |
| Full Booking Runtime | Proposed tables `os_sr_bkrs` / `os_sr_bkow`, APIs `os_sr_bkreq` / `os_sr_bkout`, package `os_sr_cact_pkg`, worker/outbox | These are proposed metadata/interfaces, not approved or registered components. Exact columns, keys, API parameters, worker identity, privileges, retention, migrations, and rollback remain unresolved in the E-02 schema proposal. PR54 and PR58 are separate source heads. The track is **blocked** until source integration, product/security approval, and a signed build path exist. |

`P0_RUNTIME_RELEASE_QUALIFICATION_E03.json` contains the exact Console six-file
inventory and three source hashes, and selected current PR54/PR58 source hashes.
Those source pins are versioned evidence, not proof of installation,
registration, or runtime behavior. The prior
[E-02 candidate manifest](P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json) and PR58
combined-source manifest are not rewritten to make the newer refs appear
historical or integrated.

## Installed-baseline evidence and target preflight

Before any later, separately approved target operation, collect evidence
outside the repository and reconcile all of the following:

- The exact target URL, environment ID, organization ID, environment type,
  active operator, and approved release mode. `pac org who` and Dataverse
  `WhoAmI` must agree with the independently approved target; stop on mismatch.
- The exact existing solution unique name, publisher identity/prefix, version,
  managed state, and component membership. Capture the full component
  inventory and reconcile API, plug-in package/assembly/steps, Flow, connection
  references, tables, keys, roles, and app identity relevant to the selected
  track.
- For Console, capture each of the six staged resources' exact existing IDs
  where applicable and current/unpublished, published, and independently
  served hashes, versions, ETags, and draft state. The three historical
  resource IDs or hashes in old release manifests are not current-target proof.
- For Free/Busy, reconcile the exact Flow/API/plugin identities, all API
  request/response definitions, Flow state, connection-reference identities
  and effective connector principal. Record only nonsecret binding metadata.
- For Booking Runtime, additionally prove schema/alternate-key state, API and
  plug-in registration state, privilege assignments, audit settings, worker
  host identity, and every enablement gate. No source test substitutes for
  these observations.
- Export the exact existing solution and retain the untouched package, unpacked
  baseline, component hashes, and external evidence journal. Keep identifiers,
  URLs, credentials, candidate data, and target-bound exports outside this
  repository.

The following are **operator command templates only**. They were not run for
this task and require separate authorization for the named target:

```powershell
pac org who --environment <approved-environment-url>
pac solution export --name os_sr_bso_rs_support `
  --environment <approved-environment-url> `
  --path <external-evidence-root>/baseline.zip --managed false
pac solution unpack --zipfile <external-evidence-root>/baseline.zip `
  --folder <external-evidence-root>/baseline-unpacked `
  --packagetype Unmanaged
```

Reconcile the PAC identity with Dataverse `WhoAmI` and the approved target
before accepting this evidence. Never store the real URL or IDs in the
candidate manifest.

## Build, dependency order, and release boundary

No artifact builder in this branch produces an approved signed release for
these three tracks:

1. **Console:** use PR60's
   `scripts/New-BsoRsCandidateConsoleOfflineStage.ps1` only to create/verify
   its six-file offline stage outside the repository. Example commands from
   the PR60 source tree:

   ```powershell
   pwsh -NoProfile -File scripts/New-BsoRsCandidateConsoleOfflineStage.ps1 `
     -Mode Create -OutputDirectory <external-root>/ux-c05-staging-<unique>
   pwsh -NoProfile -File scripts/New-BsoRsCandidateConsoleOfflineStage.ps1 `
     -Mode Verify -OutputDirectory <external-root>/ux-c05-staging-<unique>
   ```

   This stage is explicitly non-importable. Do not pack or publish it as a
   solution. An approved artifact builder and signer are required before
   proceeding.
2. **Read-only Free/Busy:** the existing
   `scripts/Build-BsoRsAvailabilityPhase22D.ps1` requires an externally
   supplied fresh unpacked solution, an Availability Query package, and PAC.
   It stages only the Flow and Custom API roots and performs PAC pack/unpack
   round-trip validation. This is not a signing procedure, and this task did
   not invoke it. A future order is: verify signed plugin package and exact
   target baseline; construct the two-root solution delta; reconcile API,
   Flow, and connection-reference identities; retain Flow OFF until trusted
   result handoff and actor/connector separation are verified; then request
   separate read-only smoke approval.
3. **Booking Runtime:** the E-02 builder's synthetic mode remains
   non-importable. The old portable-solution builder is pinned to a different
   root composition and is not a valid Runtime E build path. Proposed order:
   reconcile PR48/54/58 source and contract versions; approve schema, keys,
   APIs, identity, privileges, audit, retention, migration, and rollback;
   approve a signed plugin/solution build path; verify the exact target
   baseline; stage metadata and registrations with all dispatch gates off;
   only then request a separate bounded smoke approval. No schema, key,
   registration, package, or worker is created here.

For every future track, the order is: source/provenance lock; artifact build
and cryptographic signature under an approved policy; offline hash/inventory
verification; exact target/baseline preflight; backup and rollback readiness;
explicit target approval; scoped component operation; independent readback;
then bounded business smoke. Signing failures, stale target evidence, drift,
unexpected drafts, or an ambiguous write outcome stop the process. Do not
retry an ambiguous operation.

## Rollback and bounded business smoke

Rollback preparation is not rollback authorization. Before any future write,
retain a fresh external copy of the exact prior artifact and target component
bytes, IDs, current/published/served hashes, versions, ETags, and component
membership. Rehearse the track-specific restore in an approved test target
using fresh concurrency tokens; define stop/owner escalation and verify
readback. Console rollback is limited to the exact changed WebResources with
scoped publication. Free/Busy rollback must account for Flow state and API/
plug-in compatibility. Runtime rollback cannot delete business receipts,
reservations, or outbox history; preserve additive data and keep dispatch
disabled until a separately reviewed recovery path is established. The
existing [Rollback Plan](ROLLBACK_PLAN.md) remains authoritative.

Proposed smoke limits, to be approved separately:

- **Console:** one isolated synthetic Candidate; verify display and the
  existing manual-scheduling path only. No automatic scheduling, booking
  dispatch, invitations, or provider call. If synthetic isolation is not
  proven, do not read candidate data.
- **Free/Busy:** one authorized test availability request using synthetic,
  nonpersonal context. Assert that unknown/failed provider results remain
  unavailable and no Candidate/schedule write, invitation, or booking occurs.
  No live provider call was made in this task.
- **Booking Runtime:** not runnable under current gates. After schema,
  registration, identity, signer, and isolated-target approvals, define an
  exact synthetic request count, terminal/recovery outcomes, and no-email/no-
  invitation boundary before scheduling any acceptance smoke. No live booking
  smoke is authorized here.

Do not treat synthetic unit tests, a signed evidence envelope, or a staged
source inventory as business acceptance.

## Offline verifier and evidence format

Print the plan without external evidence:

```powershell
pwsh -NoProfile -File scripts/Test-BsoRsReleaseQualification.ps1 -PlanOnly
```

The verifier is read-only. For a later evidence review, the external root must
contain a signed `qualification.json`, its detached CMS `.p7s`, each track's
proof files and signed artifact/signature pairs, and no unreferenced files.
The signed JSON must pin all six source revisions, declare all runtime gates
false, and contain exactly the three tracks. Each track supplies `PASS`,
one hash-pinned component inventory, and its required proof kinds:

- all tracks: `installedBaseline`, `componentInventory`, `targetPreflight`,
  `rollback`, `businessSmoke`;
- Free/Busy: also `trustedIdentity` and `apiDiff`;
- Booking Runtime: also `schemaApproval`, `authorizationApproval`, and
  `registrationInventory`.

The inventory JSON has exactly the planned `components` array and
`stagedResources` array listed in the versioned manifest. Evidence file paths
must be relative, remain inside the external root, contain no symlinks, and
match SHA-256. The evidence manifest and each artifact are independently
checked as detached CMS signatures against `-TrustedSignerThumbprint`. Obtain
that pin from an independent authorized signing authority; do not copy it
from the evidence bundle. The verifier checks the cryptographic signature and
certificate thumbprint, not the PKI chain or the authority's business
approval.

```powershell
pwsh -NoProfile -File scripts/Test-BsoRsReleaseQualification.ps1 `
  -EvidencePath <external-evidence-root>/qualification.json `
  -EvidenceSignaturePath <external-evidence-root>/qualification.p7s `
  -TrustedSignerThumbprint <independently-approved-certificate-thumbprint>
```

An evidence-complete result still exits nonzero and reports
`OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED` while the source heads are
unintegrated and the checked-in signing policy forbids signing. The tool
cannot authorize deployment, turn gates on, create an artifact, or replace
target approval. A changed signing contract or source pin requires a new
versioned candidate and review, not an edit to historical evidence.

Focused synthetic regression:

```powershell
pwsh -NoProfile -File tests/RuntimeRelease/ReleaseQualification.Tests.ps1
```

The suite generates a local self-signed certificate only to test CMS
verification. That certificate and its artifacts are synthetic fixtures, not
an approved signer or build. Tests cover the six-resource/CSS inventory,
three-resource Console delta, exact source pins, signed evidence, missing
trusted inputs, stale provenance, accidental gate enablement, component
inventory mismatch, unsafe paths, tampering, unexpected files, and signer
mismatch. No PAC, tenant, Dataverse, Graph, or external provider action is
performed.
