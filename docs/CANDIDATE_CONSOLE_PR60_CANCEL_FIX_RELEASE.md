# Candidate Console PR60 cancellation-fix release candidate

**Status:** source-pinned and deployment-ineligible. This is a new immutable
version of the PR60 Console-only profile. The historical
[PR60 profile](CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json) and all earlier
release manifests remain unchanged.

The source is `e75622c71884de8386ed30add8f5d0ba1f80b8bd`. The six staged source
resources were independently hashed at both `40fcada9809a6813b52e3c44a94d155506d502a9`
and `e75622c71884de8386ed30add8f5d0ba1f80b8bd`; those six hashes are identical.
The new profile pins those bytes and stage inventory SHA-256
`91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59`.
Only `candidate-console.html`, `candidate-console.css`, and
`candidate-console.js` are write resources. The environment template, policy,
and availability resources are pinned read-only dependencies. Preview and
booking-runtime resources are excluded. The profile does not make an export,
managed package, or importable deployment artifact.

## Recreate and verify the exact stage

Use a clean detached checkout of the exact source commit. The output must be
outside the repository and have the generator's required
`ux-c05-staging-*` directory name:

```powershell
$sourceRoot = '<clean detached source checkout>'
$stage = '<external path>\ux-c05-staging-pr60-cancel-fix'
$expectedHead = 'e75622c71884de8386ed30add8f5d0ba1f80b8bd'
$expectedGeneratorHash = 'cc6044cc6b89e456ec248d17c842fee901936c2b0bfb59cd23d2bd0298ab99da'
$actualHead = (git -C $sourceRoot rev-parse HEAD).Trim()
$generator = Join-Path $sourceRoot 'scripts/New-BsoRsCandidateConsoleOfflineStage.ps1'
$actualGeneratorHash = (Get-FileHash -LiteralPath $generator -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualHead -cne $expectedHead -or $actualGeneratorHash -cne $expectedGeneratorHash) {
    throw 'PR60 cancel-fix source or stage-generator provenance mismatch.'
}
& $generator -Mode Create -OutputDirectory $stage
if ($LASTEXITCODE -ne 0) { throw 'PR60 cancel-fix stage creation failed.' }
& $generator -Mode Verify -OutputDirectory $stage
if ($LASTEXITCODE -ne 0) { throw 'PR60 cancel-fix stage verification failed.' }
```

The verified stage contains six files plus `inventory.json`. Resource hashes:

| Resource | SHA-256 |
|---|---|
| `candidate-console.html` | `24921d55fdd69a3737d115a9cdbe0ff0f0566807d70fe68728b5ffc7bb61cd08` |
| `candidate-console.css` | `28815d060d8db4037a8751b71ffc21adcd2f9248212e3ba51545860ce695e14b` |
| `candidate-console.js` | `01941061f1edecd3e30cee45ed7df09ca9f30cb8b429fd450c0a765354c07f9a` |
| `candidate-console-environment.js` | `bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab` |
| `candidate-console-policy.js` | `7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4` |
| `candidate-console-availability.js` | `a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a` |

These are source and cache-binding inputs, not evidence that corresponding
bytes are installed, published, served, approved, or deployable. In
particular, the staged environment JavaScript is the UNCONFIGURED template:
its hash is not an expected installed target hash and it is not a write target.
The configured installed environment resource must be independently read and
verified against target-bound evidence.

## Offline synthetic preflight

After creating and verifying the external stage, run the synthetic preflight:

```powershell
pwsh -NoProfile -File tests/CandidateConsolePr60CancelFixPreflight.Tests.ps1 `
  -StagePath '<external path>\ux-c05-staging-pr60-cancel-fix'
```

The test validates the exact pinned stage against a signed synthetic baseline
and exercises target identity, dependency separation, signer rejection, stale
ETag refusal, rollback capture/hash binding, and expired-window rejection.
The signing certificate and target rows are generated in a temporary directory
for tests only. No target, PAC, provider, or deployment request is made; test
success is not target evidence or a runtime/deployment claim.

## Collect target-specific evidence read-only

There is no approved target-specific baseline or evidence signer supplied with
this source change. Before collecting target evidence, an authorized operator
must independently confirm the organization URL, environment/app/solution
identity, resource IDs, and the active publishing-window process. Do not copy
the synthetic test values below or infer live configuration from the checked-in
profile.

The existing deployer’s PR60 preflight requires detached-CMS-signed installed
baseline evidence before it starts fresh target reads. An independently
approved, read-only evidence process must first capture the target baseline and
sign the exact JSON bytes. Required evidence includes the six resource IDs and
unique IDs, current/published/served hashes and versions, component states,
solution membership, configured environment identity, and compatible cache
semantics. The environment values must be parsed from the installed configured
resource, not copied from the UNCONFIGURED template. The signed document must
bind this profile file hash, the verified stage inventory hash, and the exact
target identity. Keep both evidence and signatures outside the repository.

The approved read-only signer/trust arrangement is a prerequisite, not part of
this change. The signing private key must remain in an approved managed
signing service or protected hardware/software key store and must never be
exported into the repository or test fixtures. The thumbprint passed to the
deployer must be obtained independently from the approved trust policy; a
thumbprint included in editable evidence does not establish trust. The
deployer verifies detached CMS signature integrity and exact signer thumbprint,
but does not provision certificates or decide signer policy.

Once that signed baseline exists, the following is the exact read-only
deployer template. It reads target state and writes only new local evidence,
snapshot, and rollback files. It does not publish or PATCH; do not add `-Apply`,
`-ExclusivePublishingWindowConfirmed`, `-Continue`, `-PublishOnly`, or
`-ReconcilePublishOnly`.

```powershell
$repo = '<this clean repository checkout>'
$stage = '<verified external PR60 cancel-fix stage>'
$evidenceRoot = '<existing external evidence directory>'
$installedBaseline = Join-Path $evidenceRoot 'pr60-cancel-fix-installed-baseline.json'
$installedBaselineSignature = Join-Path $evidenceRoot 'pr60-cancel-fix-installed-baseline.p7s'
$trustedSignerThumbprint = '<thumbprint verified from the approved trust policy>'
$target = @{
    EnvironmentName = '<independently approved target name>'
    OrganizationUrl = '<independently approved target URL>'
    ExpectedEnvironmentId = '<independently approved environment ID>'
    ExpectedOrganizationId = '<independently approved organization ID>'
}
$evidence = Join-Path $evidenceRoot 'pr60-cancel-fix-preflight.json'
$snapshot = Join-Path $evidenceRoot 'pr60-cancel-fix-target-snapshot.json'
$rollback = Join-Path $evidenceRoot 'pr60-cancel-fix-rollback'
if ((Test-Path -LiteralPath $evidence) -or
    (Test-Path -LiteralPath $snapshot) -or
    (Test-Path -LiteralPath $rollback)) {
    throw 'Use new, empty evidence paths.'
}
$parameters = @{
    DevelopmentSourceAhead = $true
    RefreshExisting = $true
    CandidateConsolePr60ReleaseManifestPath = Join-Path $repo 'docs/CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
    Pr60StagePath = $stage
    Pr60InstalledBaselinePath = $installedBaseline
    Pr60InstalledBaselineSignaturePath = $installedBaselineSignature
    Pr60TrustedSignerThumbprint = $trustedSignerThumbprint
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
if ($LASTEXITCODE -ne 0) { throw 'Read-only PR60 cancel-fix preflight failed; stop for review.' }
```

Fresh target reads must match the signed evidence, exact historical baseline,
three intended WebResource identities, configured environment identity, all
three dependencies, HTML cache bindings, and current/published/served bytes.
The script captures a local rollback package only after read-only reconciliation;
that package is not proof of a live rollback. Any missing, stale, ambiguous, or
drifted evidence is a stop condition. Apply additionally requires a separate
detached-CMS-signed authorization bound to this profile, stage, target,
rollback-manifest hash, exact three-resource allowlist, and current approved
publishing window. No such authorization is present, and this checked-in
profile stays `deploymentEligible: false`.

## Existing source-pin test failures

The earlier Phase 2.2C test compares the active CSS bytes to its historical
`5a70ee…` pin; the checked-out CSS is `c6a22d…`, while the selected PR60
source CSS is `28815d…`. The older NORMAL-only release test pins JavaScript to
`e75deb…`; the checked-out JavaScript is `e1bf08…`, while the selected PR60
source JavaScript is `019410…`. These are source/profile mismatches across
distinct source tips, not reasons to edit historical pins or suppress
integrity checks. The new versioned profile pins the selected PR60 bytes; full
integration of the UI branch and any corresponding historical-test adjustment
remain with the integration lead.
