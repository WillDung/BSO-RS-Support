# Candidate Console PR60 release profile

**Status:** source-pinned, deployment-ineligible. This profile targets only the
PR60 Candidate Console HTML, CSS, and JavaScript. The environment, policy, and
availability resources are validated as read-only dependencies. No schema,
role, Flow, API, registration, preview, or booking-runtime component is in this
release.

The versioned pins are in
[CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json](CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json).
It is a release-candidate contract, not evidence that these bytes are installed,
published, served, approved, or deployable. Do not edit historical release
manifests to make this profile pass.

## Exact source and offline stage

The selected source is PR60 commit
`79e32669e73135484a4b0c81bb78d195f6821bd7`. Its stage generator is
`scripts/New-BsoRsCandidateConsoleOfflineStage.ps1`, SHA-256
`cc6044cc6b89e456ec248d17c842fee901936c2b0bfb59cd23d2bd0298ab99da`.
The generated stage contains exactly six files: HTML, CSS, JavaScript,
environment, policy, availability, and `inventory.json`. It is classified
`OFFLINE_PROTOTYPE_NOT_IMPORTABLE`; it is not a solution export or package.

To create and verify a fresh stage from a detached checkout of that exact
source, use paths outside both repositories:

```powershell
$pr60Root = '<verified detached PR60 source checkout>'
$stage = '<new external path>\ux-c05-staging-pr60'
$expectedHead = '79e32669e73135484a4b0c81bb78d195f6821bd7'
$expectedGeneratorHash = 'cc6044cc6b89e456ec248d17c842fee901936c2b0bfb59cd23d2bd0298ab99da'
$actualHead = (git -C $pr60Root rev-parse HEAD).Trim()
$generator = Join-Path $pr60Root 'scripts/New-BsoRsCandidateConsoleOfflineStage.ps1'
$actualGeneratorHash = (Get-FileHash -LiteralPath $generator -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualHead -cne $expectedHead -or $actualGeneratorHash -cne $expectedGeneratorHash) {
    throw 'PR60 source or stage-generator provenance mismatch.'
}
& $generator -Mode Create -OutputDirectory $stage
if ($LASTEXITCODE -ne 0) { throw 'PR60 stage creation failed.' }
& $generator -Mode Verify -OutputDirectory $stage
if ($LASTEXITCODE -ne 0) { throw 'PR60 stage verification failed.' }
```

The generator is part of the pinned PR60 source tree and is not copied into
this branch. The current checkout was validated against an external six-file
stage with inventory SHA-256
`14f47e81882b5c888ac09dcf84ab1c7634f717ebae7da501e418d7d9bfa9d8d8`.
The validator rejects a missing, extra, linked, or hash-mismatched file and
checks the four HTML cache bindings and disabled booking/manual-scheduling
signatures. The expected six file hashes and inventory hash are independently
pinned in the validator as well as in the profile, so changing only the staged
files and their manifest does not qualify different bytes.

## Read-only target preflight

The following is an operator template and was **not run** for this change. It
performs target reads and writes only local evidence files. Run it only after
the target URL and identity are independently approved and confirmed. Supply
the exact environment and organization IDs from that approval; do not infer
them from a remembered or prior session. Keep the evidence directory outside
the repository and restrict access because the journal contains target
metadata and concurrency evidence.

```powershell
$repo = '<this repository checkout>'
$stage = '<verified external PR60 stage>'
$evidenceRoot = '<existing external evidence directory>'
$target = @{
    EnvironmentName = '<approved target name>'
    OrganizationUrl = '<approved target URL>'
    ExpectedEnvironmentId = '<approved environment ID>'
    ExpectedOrganizationId = '<approved organization ID>'
}
$evidence = Join-Path $evidenceRoot 'pr60-console-preflight.json'
$snapshot = Join-Path $evidenceRoot 'pr60-console-baseline.json'
$rollback = Join-Path $evidenceRoot 'pr60-console-rollback'
if (Test-Path -LiteralPath $evidence -or
    Test-Path -LiteralPath $snapshot -or
    Test-Path -LiteralPath $rollback) {
    throw 'Use new, empty evidence paths.'
}
$parameters = @{
    DevelopmentSourceAhead = $true
    RefreshExisting = $true
    CandidateConsolePr60ReleaseManifestPath = Join-Path $repo 'docs/CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json'
    Pr60StagePath = $stage
    RefreshResourceNames = @(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    )
    BaselineSnapshotPath = $snapshot
    RecoveryBackupOutputDirectoryPath = $rollback
    EvidencePath = $evidence
}
foreach ($key in $target.Keys) { $parameters[$key] = $target[$key] }
& (Join-Path $repo 'scripts/Deploy-BsoRsCandidateConsole.ps1') @parameters
if ($LASTEXITCODE -ne 0) { throw 'Read-only PR60 preflight failed; stop for review.' }
```

Do not add `-Apply`, `-ExclusivePublishingWindowConfirmed`, `-Continue`,
`-PublishOnly`, or `-ReconcilePublishOnly` to this preflight. The deployer
checks the exact three static WebResource identities and Solution membership,
fresh current/published/served hashes and versions, ETags, the three unchanged
dependencies, and source/cache bindings. It records a new external baseline
snapshot and byte-verified rollback package; these are not live rollback
tests. Any ambiguity or drift is a stop condition, not a reason to retry.

The current profile intentionally fails the apply gate: there is no verified
installed baseline, owner deployment approval, active publishing-window
evidence, or captured rollback-manifest hash in the checked-in profile. The
owner must provide and review those evidence inputs separately before the
profile can be made eligible. Capturing a rollback package or passing
read-only preflight does not authorize writes. No apply command is provided
while the checked-in profile remains blocked.

## Validation record

- `pwsh -NoProfile -File /tmp/bso-rs-pr60/scripts/New-BsoRsCandidateConsoleOfflineStage.ps1 -Mode Verify -OutputDirectory /tmp/bso-rs-candidate-stage/ux-c05-staging-pr60` — exit 0; six staged resources verified.
- `pwsh -NoProfile -File tests/CandidateConsolePr60Release.Tests.ps1` — exit 0; 15 synthetic checks passed.
- `node --test tests/CandidateConsoleScheduling.test.cjs` — exit 0; 41/41 passed.
- Offline profile validation returned three write targets, three read-only dependencies, and the inventory hash above. It made no target requests.
- `TEMP=/tmp pwsh -NoProfile -File tests/CandidateConsoleReleaseManifest.Tests.ps1` — exit 1 at the existing `CANDIDATE_CONSOLE_PHASE_2_2C_SOURCE_HASH_MISMATCH:os_/bso/candidate-console.css` assertion.
- `TEMP=/tmp pwsh -NoProfile -File tests/CandidateConsole.Tests.ps1` — exit 1 at the existing NORMAL-only release source/pin assertion, before the remainder of that suite. These failures are from the non-integrated source/pin baseline and are not represented as passes.
