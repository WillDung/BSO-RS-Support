# P0 Runtime E-04 — independent release qualification

**Status:** offline source review only. No track is qualified, no target was
accessed, and `deploymentEligible=false`. This is a new evidence version; it
does not rewrite E-02/E-03, the Phase 2.2D local manifest, or historical
release pins. Exact hashes and head provenance are in
[P0_RUNTIME_RELEASE_QUALIFICATION_E04.json](P0_RUNTIME_RELEASE_QUALIFICATION_E04.json).

## Selected heads and scope

This review uses the requested independent heads:

| Peer | Pinned head | Selected use |
|---|---|---|
| PR54 | `9caba7016a90fe0eaacbcc03e374d46aeaddcb24` | Excluded recovery/checkpoint delta; not a dependency of the UI or read-only availability proposal. |
| PR58 | `eebe79b14212fa4887f05f43c823a985cafdd9dd` | Candidate read-only Free/Busy API, Flow, and package source. |
| PR60 | `79e32669e73135484a4b0c81bb78d195f6821bd7` | Candidate Console source hashes; the latest incremental commit adds isolated preview tooling, which is not a release component. |

These are not a combined tree. The three changed Console WebResources in PR60
are the HTML, CSS, and JavaScript. The six-file offline stage also includes
availability, environment, and policy resources, but its label is
`OFFLINE_PROTOTYPE_NOT_IMPORTABLE`; the preview tools are excluded. The source
delta is bounded and does not change the Manual Scheduling server operation,
schema, roles, Flow, or Candidate Core. It is **not releasable from the current
tooling**: the existing guarded Console deployer does not accept an E-04/PR60
source profile or manifest. Its accepted historical profiles are not a
substitute for a new approved source pin.

The read-only availability boundary is Flow `os_sr_avchk`, Custom API
`os_sr_avq_complete`, and package `os_sr_avqg_pkg` version `1.0.3`. The
candidate API has ten request parameters, including optional String
`ProviderResponse`, and a String response. The Flow uses the `InvokeHttp`
transport rather than `FindMeetingTimes_V2`. This is source evidence, not proof
of current target metadata. The last recorded state in
[CURRENT_STATE.md](CURRENT_STATE.md) says the Flow is Draft/OFF, its effective
connector identity is unverified, `IsOperational=false`, and the BSO synthetic
acceptance gate is not satisfied. No such state was rechecked in this task.

The Availability Query SDK project uses default compile items for its
`BookingRuntime` folder and explicitly links Candidate Core work-item/evidence
files. That package source composition is not demonstrably Free/Busy-only.
The existing [Phase 2.2D builder](../scripts/Build-BsoRsAvailabilityPhase22D.ps1)
requires a fresh unpacked baseline and an externally supplied 1.0.3 package;
it packs the Flow and Custom API roots and performs a PAC round trip. It does
not build or sign the package. Verify package contents and a clean component
boundary before considering an independently releasable read-only track.

PR54's recovery/checkpoint code is not selected for either candidate track.
The PR54, PR58, and PR60 changes remain unintegrated, and full Booking Runtime
remains blocked on integrated source, schema and identity approval, disabled
gates, and a valid signed-build/release policy. No runtime gate was changed.

## Candidate Console test failure and current-source evidence

The PR58 publication-integrity failure is a test defect, not weakened
publication protection: the test extracted a source block using literal
CRLF delimiters while the committed PowerShell deployer is stored with LF.
That made `IndexOf` return `-1`, leaving the assertion's inspected block
empty. Commit `6f5b5cc771a255c939d4cabd42d5bd24d766e26a` normalizes only the
in-memory source text to LF before computing offsets. It retains all existing
integrity assertions. The exact PR58 test variant with this fix passed that
source assertion for both LF and CRLF deployer input. The full script then
stopped at its missing historical `os_sr_cact_pkg.1.0.10.nupkg` prerequisite;
this is not a passing suite or a package build.

The prior Phase 2.2D local manifest refers to a historical source snapshot.
The current PR60 hashes differ; editing that manifest to match current files
would falsify history. The scheduling test now checks the historical
manifest's immutable ancestry and deployment-ineligible state, then separately
checks the three PR60 pins in E-04. It no longer compares historical hashes
with whichever source tree happens to be checked out. This evidence does not
prove that those bytes are installed, published, served, or accepted by the
existing deployer.

GitHub Actions run `47337878535` was `action_required` with zero jobs, so it
provides no failed-job logs and no CI verdict. The local PR57 checkout's
`CandidateConsole.Tests.ps1` also stops earlier on a source/pin assertion from
the non-integrated tree; no complete assertion count is claimed. Exact
commands and exits from this task are recorded below.

## Signing contract distinction

The repository documents different facts, not an approved signing exception:

- The existing-package updater contract sets `signingAllowed=false` and
  `signingKeyPathAllowed=false`.
- The prior Candidate Core 1.0.13 manifest records `publicKeyToken: null`.
- The standalone Candidate Core project has strong-name signing enabled and
  requires a protected key; the Candidate Core package and Availability Query
  projects currently set `SignAssembly=false`.
- The key ACL remains `SIGNING_KEY_ACL_NOT_APPROVED`. No key bytes were read
  or used.
- E-03 detached CMS signatures authenticate evidence files only; they do not
  sign an assembly or authorize signing.

An unsigned historical package does not approve an unsigned rebuild. A
protected-key project setting does not approve key use. Do not disable signing,
use an unapproved key, or treat CMS evidence signing as assembly signing.
Console WebResources are not strong-name assemblies, but their new source
profile is still unsupported by the guarded deployer.

## Read-only operator preflight templates

These commands are **not run** here. Use only after separate authorization and
confirmation of the exact target. Replace placeholders with approved values;
keep all exports and evidence outside the repository. `pac org who` identity
must match the independently approved target and a Dataverse `WhoAmI` result.

```powershell
$environment = '<approved-environment-url>'
$evidenceRoot = '<external-evidence-root>'
$baselineZip = Join-Path $evidenceRoot 'baseline.zip'
$baselineFolder = Join-Path $evidenceRoot 'baseline-unpacked'

pac org who --environment $environment
if ($LASTEXITCODE -ne 0) { throw 'PAC target identity check failed.' }

pac solution export --name os_sr_bso_rs_support `
  --environment $environment `
  --path $baselineZip --managed false
if ($LASTEXITCODE -ne 0) { throw 'Read-only baseline export failed.' }

pac solution unpack --zipfile $baselineZip `
  --folder $baselineFolder --packagetype Unmanaged
if ($LASTEXITCODE -ne 0) { throw 'Baseline unpack failed.' }
```

The export/unpack is necessary but insufficient. Record exact solution and
component membership, publisher/version/managed state, WebResource IDs,
current/unpublished/published/served hashes, ETags, versions, and draft state.
For Free/Busy, also reconcile exact API definitions, Flow state, connection
reference and effective connector principal, and trusted-result provenance.
Keep target IDs, URLs, credentials, data, and exports outside tracked files.

The existing Console deployer cannot currently qualify the new PR60 source.
Do not pass the E-04 manifest as if it were an accepted release profile, and
do not use a historical profile to stand in for it. Baseline export alone
cannot establish served resource bytes or make the unsupported candidate
deployable. No existing command here is authorized to publish, import, or
modify metadata.

## Qualification order and bounded smoke

For an independently scoped Console candidate:

1. Integrate and review the exact PR60 source/profile without rewriting old
   manifests; decide the exact three-resource release inventory and add
   guarded support for its versioned evidence.
2. Obtain and reconcile a fresh installed baseline and resource identity/state
   evidence using an approved read-only path.
3. Use a reviewed artifact path, exact rollback bytes, fresh ETags, scoped
   publication, and separate owner authorization. Stop on any drift or
   ambiguous write; never retry blindly or use Publish All.
4. Only after separate acceptance approval, exercise the existing manual
   scheduling path with synthetic data. Keep automatic scheduling, Confirm
   Booking, provider calls, email, and invitations out of scope.

For read-only Free/Busy, first resolve the package composition and signing
policy; verify trusted-result handoff and actor-versus-connector identity;
reconcile the current Flow/API/package and connection-reference identities;
and retain Flow OFF until those gates and a scoped artifact path are
independently approved. A later bounded smoke would use one approved synthetic
availability query and assert no Candidate/Schedule writes, booking, email,
or invitation. No provider or Graph operation is authorized here.

The signed installed baseline, approval and target evidence, rollback
readiness, and bounded business smoke remain outstanding for both tracks. No
artifact, package, target snapshot, signature, or deployment eligibility was
created by this work.

## Validation record

Commands were run from the repository root unless a temporary PR58 worktree is
shown. Exit code `1` means the script stopped at the stated blocker; it is not
reported as a pass.

| Command | Result |
|---|---|
| `TEMP=/tmp pwsh -NoProfile -File tests/RuntimeRelease/ReleaseQualification.Tests.ps1` | Exit `0`; 17 checks passed. |
| `node --test tests/CandidateConsoleScheduling.test.cjs` | Exit `0`; 41/41 passed. The test validates the preserved historical 2.2D evidence separately from the exact PR60 pins in E-04. |
| `node --check solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js` | Exit `0`. |
| `TEMP=/tmp pwsh -NoProfile -File tests/CandidateConsole.Tests.ps1` | Exit `1` before the fixed source-slice assertion, at the stale `Pin the NORMAL-only two-resource release...` assertion in this non-integrated PR57 tree; no complete count. |
| `TEMP=/tmp pwsh -NoProfile -File /tmp/bso-rs-pr58-eebe/tests/CandidateConsole.Tests.ps1` with the fixed test in the isolated PR58 tree | Exit `1` after the source-slice assertion passed; the historical 1.0.10 package file is absent. |

The CRLF validation used an isolated copy of the PR58 deployer and reached the
same missing-package blocker. No temporary line-ending change was retained.
The focused suite does not establish a release, installed behavior, or live
runtime safety.
