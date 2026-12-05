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

The following is an operator template and was **not run against a target** for
this change. It performs target reads and writes only local evidence files.
Run it only after the target URL and identity are independently approved and
confirmed. Supply a detached-CMS-signed installed-baseline evidence file and
its signature from the approved evidence process, plus that process's
independently trusted signer thumbprint. The baseline binds the profile hash,
stage inventory, target environment/app/solution identity, exact six resource
identities, current/published/served hashes and versions, component states,
and solution membership. It records configured environment identity and the
cache contract `QUERY_STRING_IS_CACHE_BUSTER_RESOURCE_NAME_IS_AUTHORITATIVE`.
The source stage's UNCONFIGURED environment JavaScript is validated only as a
source/cache-binding input; its hash is not an expected installed target hash
and it is never selected for refresh.

The read-only preflight compares the signed evidence with fresh target reads
and the exact historical three-resource baseline. The signed evidence is not
proof that the current target still matches it; any byte, identity, version,
ETag, membership, or cache-contract mismatch must stop. The checked-in
historical manifest remains immutable and is not treated as a live snapshot.
Keep all evidence outside the repository and restrict access because the
journal contains target metadata and concurrency evidence.

The signed installed-baseline JSON uses schema version `1` and this contract:

```json
{
  "schemaVersion": 1,
  "purpose": "CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE",
  "sourceProfileSha256": "<profile file SHA-256>",
  "stageInventorySha256": "<verified inventory SHA-256>",
  "cacheSemantics": "QUERY_STRING_IS_CACHE_BUSTER_RESOURCE_NAME_IS_AUTHORITATIVE",
  "target": {
    "environmentName": "<approved name>",
    "environmentId": "<approved environment GUID>",
    "organizationUrl": "<approved organization URL>",
    "organizationId": "<approved organization GUID>",
    "appUniqueName": "<approved app unique name>",
    "solutionUniqueName": "<approved solution unique name>"
  },
  "resources": [
    {
      "name": "<one of the three release resources or three read-only dependencies>",
      "webResourceId": "<target resource GUID>",
      "webResourceIdUnique": "<target unique GUID>",
      "currentSha256": "<64 lowercase hex characters>",
      "publishedSha256": "<64 lowercase hex characters>",
      "servedSha256": "<64 lowercase hex characters>",
      "currentVersionNumber": "<exact current version>",
      "publishedVersionNumber": "<exact published version>",
      "currentComponentState": 0,
      "publishedComponentState": 0,
      "solutionMembershipCount": 1,
      "configuration": {
        "mode": "DEV, TEST, or PROD",
        "environmentId": "<same approved environment GUID>",
        "organizationId": "<same approved organization GUID>",
        "organizationUrl": "<same approved organization URL>",
        "candidateCoreEnabled": "<boolean extracted from installed config>",
        "syntheticDataOnly": "<boolean extracted from installed config>",
        "normalModeEnabled": "<boolean extracted from installed config>",
        "devDirectWriteFallbackEnabled": "<boolean extracted from installed config>",
        "diagnosticsMode": "<OFF or SAFE from installed config>"
      }
    }
  ]
}
```

`configuration` is required only on the environment JavaScript resource; its
values must be extracted from the signed installed resource, not copied from
the source template; replace the placeholders with correctly typed JSON
values. The other five resource rows must omit that property.
The three release-resource hashes and published versions must equal the
historical pins; all three dependency hashes and layers must match their
signed target rows exactly. The evidence process must sign the exact JSON
bytes using detached CMS; both the JSON and `.p7s` are external inputs.

Apply authorization is a separate detached-CMS-signed JSON with schema version
`1` and purpose `CANDIDATE_CONSOLE_PR60_APPLY_AUTHORIZATION`. It must contain
the same `target` object and exact source/profile, inventory, and installed-baseline hashes,
`rollbackManifestSha256`, `authorizedResources` (the three release names only),
and `approval` fields `deploymentApproved`, `exclusivePublishingWindowConfirmed`,
`windowStartUtc`, `windowEndUtc`, and
`publisherCoordinationReceiptSha256`. The signer thumbprint must come from an
independently approved trust source; placing a thumbprint in either JSON file
does not establish trust.

## CMS-preserving operator handoff

The owner selected Option A: retain detached-CMS verification and all existing
deployment/apply gates. The owner-reported Windows qualification fixed the
target-bound HTML bytes at SHA-256
`cd97ecd9b7c80b0cd3437904eb1ac32480d0eeb5ab33d4a75c9d4143835985c5`, its
manifest at
`e0901638e0353b1815d38cfc70eeb7c7ae59f9e0230d341b7f601acdcee14522`,
discovery evidence at
`57e3eb134c8fa5c4c717d989240b8bcdeeaab0e7fa50d1ff9d36461d2519566e`, and
stage inventory at
`91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59`.
Treat these as the reported external handoff hashes, not as a newly installed
repository release pin. Reuse those captured bytes; do not regenerate or
rewrite them.

```powershell
$repo = '<this repository checkout>'
$stage = '<verified external PR60 cancel-fix stage>'
$evidenceRoot = '<existing protected discovery output directory>'
$artifactDirectory = '<external directory holding the frozen target-bound artifact>'
$artifactManifest = Join-Path $artifactDirectory 'artifact-manifest.json'
$expectedFiles = [ordered]@{
    Html = @{ Path = (Join-Path $artifactDirectory 'candidate-console.html'); Sha256 = 'cd97ecd9b7c80b0cd3437904eb1ac32480d0eeb5ab33d4a75c9d4143835985c5' }
    Manifest = @{ Path = $artifactManifest; Sha256 = 'e0901638e0353b1815d38cfc70eeb7c7ae59f9e0230d341b7f601acdcee14522' }
    Discovery = @{ Path = (Join-Path $evidenceRoot 'discovery-evidence.json'); Sha256 = '57e3eb134c8fa5c4c717d989240b8bcdeeaab0e7fa50d1ff9d36461d2519566e' }
    Inventory = @{ Path = (Join-Path $stage 'inventory.json'); Sha256 = '91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59' }
}
foreach ($file in $expectedFiles.GetEnumerator()) {
    if (-not (Test-Path -LiteralPath $file.Value.Path -PathType Leaf) -or
        (Get-FileHash -LiteralPath $file.Value.Path -Algorithm SHA256).Hash.ToLowerInvariant() -cne
            $file.Value.Sha256) {
        throw "Frozen PR60 handoff hash mismatch: $($file.Key)"
    }
}
```

The only signer identifier accepted by the existing verifier is the
independently approved 40-hex thumbprint supplied out-of-band by the
organization's authorized trust source. This checks that the already-approved
certificate is present in the current-user personal store and has a usable
private key; it does not establish organizational permission, validate a
certificate chain, or authorize signing. Do not select by subject/name, create
or install a certificate, export a key, or sign either production evidence
document with this command:

```powershell
$approvedSignerThumbprint = '<40-hex thumbprint from the authorized trust source>'
$approvedSignerThumbprint = ($approvedSignerThumbprint -replace '\s', '').ToUpperInvariant()
if ($approvedSignerThumbprint -cnotmatch '^[0-9A-F]{40}$') {
    throw 'An independently approved CMS signer thumbprint is required.'
}
$signerMatches = @(
    Get-ChildItem -LiteralPath 'Cert:\CurrentUser\My' -ErrorAction Stop |
        Where-Object {
            (($_.Thumbprint -replace '\s', '').ToUpperInvariant()) -ceq
                $approvedSignerThumbprint
        }
)
if ($signerMatches.Count -ne 1) {
    throw 'The approved signer must resolve to exactly one current-user certificate.'
}
$signer = $signerMatches[0]
$now = [DateTime]::UtcNow
if (-not $signer.HasPrivateKey -or $now -lt $signer.NotBefore.ToUniversalTime() -or
    $now -ge $signer.NotAfter.ToUniversalTime()) {
    throw 'The approved signer certificate is unavailable, expired, or not yet valid.'
}
$signer | Format-List Subject, Thumbprint, NotBefore, NotAfter, HasPrivateKey
```

Exercise detached signing and the existing PR60 verifier only with the
repository's synthetic fixture. It creates a transient self-signed test
certificate in memory and verifies synthetic bytes; it does not use or install
the approved certificate:

```powershell
pwsh -NoProfile -File (Join-Path $repo 'tests/CandidateConsolePr60Release.Tests.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Synthetic CMS verification test failed; stop.' }
```

For independent review, verify the four reported SHA-256 values above against
the protected external files, review the target identity and all six captured
resource observations, then review the installed-baseline JSON against the
schema and provenance contract in this document. The reviewer must obtain the
trusted thumbprint independently, not from either JSON document or the
discovery bundle. The existing CMS verifier checks the detached signature and
thumbprint; it does not establish the signer's organizational authority.

There is deliberately no repository command to turn unsigned discovery into
an installed baseline, or to sign the baseline or apply authorization.
`Test-BsoRsCandidateConsolePr60OfflineCompatibility.ps1` explicitly produces
no baseline. The supported canonical preparation path remains the separately
approved evidence process: it must assemble the exact installed-baseline
schema above from the already captured target evidence, preserve the original
JSON bytes, have them independently reviewed, and provide that JSON and its
detached `.p7s` externally. Do not copy, rename, or sign
`discovery-evidence.json` as an installed baseline. Do not create an
apply-authorization document or signature for this read-only handoff.
Absence of the approved evidence process or signer is a stop condition, not
permission to invent one. No repeat discovery is requested here; the existing
read-only preflight below performs the fresh target reads and row-ETag checks
required by the deployer contract.

```powershell
$installedBaseline = Join-Path $evidenceRoot 'pr60-installed-baseline.json'
$installedBaselineSignature = Join-Path $evidenceRoot 'pr60-installed-baseline.p7s'
$trustedSignerThumbprint = '<independently verified trusted signer thumbprint>'
$target = @{
    EnvironmentName = '<approved target name>'
    OrganizationUrl = '<approved target URL>'
    ExpectedEnvironmentId = '<approved environment ID>'
    ExpectedOrganizationId = '<approved organization ID>'
}
$evidence = Join-Path $evidenceRoot 'pr60-console-preflight.json'
$snapshot = Join-Path $evidenceRoot 'pr60-console-baseline.json'
$rollback = Join-Path $evidenceRoot 'pr60-console-rollback'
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
    Pr60HtmlArtifactManifestPath = $artifactManifest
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
if ($LASTEXITCODE -ne 0) { throw 'Read-only PR60 preflight failed; stop for review.' }
```

Do not add `-Apply`, `-ExclusivePublishingWindowConfirmed`, `-Continue`,
`-PublishOnly`, or `-ReconcilePublishOnly` to this preflight. The deployer
checks the exact three static WebResource identities and Solution membership,
the signed historical-baseline match, fresh current/published/served hashes
and versions, ETags, the three unchanged dependencies, configured environment
identity, and source/cache bindings. Dependency hashes come from the signed
installed-baseline evidence, not from staged source files. A new HTML
cache-buster URL is compatible with a different configured environment
resource hash because the URL's resource name remains authoritative; fresh
reads still verify all installed layers and bytes. It records a new external
baseline snapshot and byte-verified rollback package; these are not live
rollback tests. Any ambiguity or drift is a stop condition, not a reason to
retry.

The current profile intentionally fails the apply gate: there is no verified
installed baseline, signed target-specific deployment authorization, active
publishing-window evidence, or captured rollback-manifest hash in the
checked-in profile. A future apply invocation must also provide detached-CMS
authorization evidence signed by the independently trusted signer. That
evidence must bind the exact profile SHA-256, stage inventory SHA-256,
installed-baseline SHA-256, target identities, the exact three-resource
allowlist, a current approved publishing window and coordination receipt, and
the freshly captured rollback-manifest SHA-256. The deployer rechecks the
rollback hash after capture and before any PATCH. Editable manifest flags and
`-ExclusivePublishingWindowConfirmed` alone do not authorize writes. No
authorization signer identity or evidence is approved or supplied here.
Capturing a rollback package or passing read-only preflight does not authorize
writes. No apply command is provided while the checked-in profile remains
blocked.

## Validation record

- `pwsh -NoProfile -File /tmp/bso-rs-pr60/scripts/New-BsoRsCandidateConsoleOfflineStage.ps1 -Mode Verify -OutputDirectory /tmp/bso-rs-candidate-stage/ux-c05-staging-pr60` — exit 0; six staged resources verified.
- `pwsh -NoProfile -File tests/CandidateConsolePr60Release.Tests.ps1` — exit 0; 25 synthetic checks passed, including detached-CMS tamper/missing-input rejection, signed-evidence binding, installed/staged environment hash separation, dependency drift/identity rejection, apply-resource allowlist, and the documented path guard executed against synthetic paths.
- `node --test tests/CandidateConsoleScheduling.test.cjs` — exit 0; 41/41 passed.
- PowerShell parser validation — exit 0; `Deploy-BsoRsCandidateConsole.ps1`, `CandidateConsoleReleaseManifest.psm1`, and `CandidateConsolePr60Release.Tests.ps1` parsed without errors.
- `git diff --check` — exit 0.
- Offline profile validation returned three write targets, three read-only dependencies, and the inventory hash above. It made no target requests.
- `TEMP=/tmp pwsh -NoProfile -File tests/CandidateConsoleReleaseManifest.Tests.ps1` — exit 1 at the existing `CANDIDATE_CONSOLE_PHASE_2_2C_SOURCE_HASH_MISMATCH:os_/bso/candidate-console.css` assertion.
- `TEMP=/tmp pwsh -NoProfile -File tests/CandidateConsole.Tests.ps1` — exit 1 at the existing NORMAL-only release source/pin assertion, before the remainder of that suite. These failures are from the non-integrated source/pin baseline and are not represented as passes.
