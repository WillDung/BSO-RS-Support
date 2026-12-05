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

Use separate clean checkouts: this repository checkout contains the versioned
generator, while a second detached checkout/worktree is pinned to the exact
source commit. Keep both untouched. Report and verify their paths and HEADs
independently. The portable generator reads Git blobs from the detached source
directly, avoiding worktree autocrlf conversion. The output must be outside
the repository and have the generator's required `ux-c05-staging-*` directory
name:

```powershell
$sourceRoot = '<clean detached source checkout>'
$stage = '<external path>\ux-c05-staging-pr60-cancel-fix'
$repo = '<this clean repository checkout containing this runbook and generator>'
$expectedHead = 'e75622c71884de8386ed30add8f5d0ba1f80b8bd'
$expectedGeneratorHash = '73b89c65133a97c06fe69441fae969fc7a6eff338fb22599915d2ede03eb69ac'
$toolHead = (git -C $repo rev-parse HEAD).Trim()
$toolStatus = git -C $repo status --porcelain --untracked-files=all
$actualHead = (git -C $sourceRoot rev-parse HEAD).Trim()
$generator = Join-Path $repo 'scripts/New-BsoRsCandidateConsoleOfflineStageV2.ps1'
$actualGeneratorHash = (Get-FileHash -LiteralPath $generator -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output "Generator checkout: $repo @ $toolHead"
Write-Output "Source checkout: $sourceRoot @ $actualHead"
if ($toolStatus -or $actualHead -cne $expectedHead -or $actualGeneratorHash -cne $expectedGeneratorHash) {
    throw 'PR60 cancel-fix source or stage-generator provenance mismatch.'
}
& $generator -Mode Create -SourceRoot $sourceRoot -OutputDirectory $stage
if ($LASTEXITCODE -ne 0) { throw 'PR60 cancel-fix stage creation failed.' }
& $generator -Mode Verify -SourceRoot $sourceRoot -OutputDirectory $stage
if ($LASTEXITCODE -ne 0) { throw 'PR60 cancel-fix stage verification failed.' }
```

The V2 generator pins detached HEAD `e75622c71884de8386ed30add8f5d0ba1f80b8bd`,
reads only the six named Git blobs, and serializes inventory as UTF-8 without
BOM with LF newlines. Create and Verify must use the same untouched stage.
The inventory remains SHA-256
`91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59`; no
historical profile or source pin is rewritten.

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

There is no approved target-specific baseline, target identity, or evidence
signer supplied with this source change. Before collection, an authorized
operator must independently establish the exact organization URL,
environment/app/solution identity, and six resource IDs from approved target
evidence. Do not copy synthetic test values or infer live configuration from
the checked-in profile. A read-only collection does not require an active
publishing window; a current exclusive window and separate signed
authorization remain required for any later apply.

### First-pass collector

The collector validates an independently approved target-identity file with
the existing detached-CMS verifier, PAC's already-authenticated selected
organization, and the matching existing Az delegated user context. It does not
sign baseline evidence before collection. It makes same-origin HTTPS GETs only:
the six exact WebResource identities, unpublished and published bytes,
published-served bytes, versions/ETags, app/solution identity, membership, and
the configured installed environment resource. It re-reads all six resources
and served URLs before writing evidence, refusing changes during collection.
It validates the existing installed HTML cache references by requesting those
exact URLs and comparing returned bytes. The staged UNCONFIGURED environment
template is never treated as the installed environment hash.

The target identity is a detached-CMS-signed JSON document outside the
repository with purpose `CANDIDATE_CONSOLE_PR60_APPROVED_TARGET_IDENTITY`,
`schemaVersion: 1`, and a `target` object containing exactly:
`environmentName`, `environmentId`, `organizationUrl`, `organizationId`,
`appUniqueName`, `appId`, `solutionUniqueName`, and `resources`. Each resource
row contains `name`, `webResourceId`, and `webResourceIdUnique`, for exactly
the six names listed in the profile. Obtain the trusted signer thumbprint from
the approved trust policy; an editable thumbprint or self-signed identity is
not approval. Keep the identity, signature, and target details in a protected
external location.

**Status and provenance of this identity-signature gate:** the first-pass
collector introduced this requirement in source commit `e541ade`. The
repository security model and Master Production Rules do not specify a signed
target-identity file or identify its issuer. The existing Console release
procedure and verifier separately require independently verified target scope
and detached-CMS signatures for the installed baseline and later apply
authorization; those are release-tool safeguards, not evidence of an
organization-wide signed-identity mandate. The additional signed identity
input is therefore a tool-level gate, not a confirmed organizational
requirement. No approved target identity, issuer, or trusted signer policy
was provided for this collector. Do not select a certificate from a local
store, sign the file with a self-signed certificate, or weaken this gate by
editing the collector.

**Open owner decision before first collection:** either identify the approved
issuer and provide the exact signed identity file/trust pin, or explicitly
authorize a separate *discovery-only* mode. The proposed minimum for that mode
is: an authorized operator independently confirms the exact organization URL
and environment/app/solution scope; existing `pac org who --environment
<confirmed-url>` and the existing delegated-user/Az context must agree with
that scope and `WhoAmI`; GET only the six named WebResources, their published
and unpublished rows, exact served URLs, app/solution identity and six
solution memberships; persist only those bytes, IDs, hashes, versions, ETags
and configuration needed by the installed-baseline schema to a new protected
external directory. No business rows, candidate data, writes, retries,
publication, deployment eligibility, or apply authority are in scope. The
result remains unsigned/review-required; after independent review, the
existing approved signing process still signs the exact installed baseline,
and existing fresh verification, rollback, signed apply-authorization and
exclusive-window gates remain unchanged. This proposal is not implemented
until the owner selects and authorizes it.

With the required PAC/Az modules already installed and authenticated, use new,
empty external evidence paths:

```powershell
$repo = '<this clean repository checkout>'
$stage = '<verified external PR60 cancel-fix stage>'
$identity = '<external approved target-identity.json>'
$identitySignature = '<external detached signature for target-identity.json>'
$identitySignerThumbprint = '<thumbprint verified from approved trust policy>'
$output = '<new external path>\pr60-cancel-fix-baseline-review'
if (Test-Path -LiteralPath $output) { throw 'Use a new evidence output path.' }
pwsh -NoProfile -File (Join-Path $repo 'scripts/Collect-BsoRsCandidateConsolePr60Baseline.ps1') `
    -RepositoryRoot $repo `
    -StagePath $stage `
    -TargetIdentityPath $identity `
    -TargetIdentitySignaturePath $identitySignature `
    -TrustedIdentitySignerThumbprint $identitySignerThumbprint `
    -OutputDirectory $output
if ($LASTEXITCODE -ne 0) { throw 'Baseline collection failed; stop for review.' }
```

The collector writes `installed-baseline-review-required.json`,
`collection-record.json`, and 18 exact layer-byte captures only after every
check succeeds. The baseline binds the profile hash, stage inventory hash, and
exact target. The supplemental record binds capture hashes, current/published
ETags and versions, served ETags, collection time, target-identity hash, and
cache references. The served-resource endpoint does not expose a WebResource
version; the record marks that field unavailable and separately identifies the
matching published version as correlation evidence rather than a served
version claim. Both documents are explicitly unsigned/review-required and
`deploymentEligible: false`.
Transport failure, missing/ambiguous identity, draft/published/served drift,
configuration mismatch, profile-baseline mismatch, cache incompatibility,
read denial, or ETag/version change is a stop condition; failure leaves no
output directory. No target writes, retries, publish, package, or live rollback
are performed.

Independently review the baseline and supplemental record against the captured
bytes and approved target identity. Only then may the approved detached-CMS
signing process sign the exact `installed-baseline-review-required.json` bytes
for purpose `CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE`; retain its detached
signature with the collection record and captures, outside the repository.
Do not alter or normalize the evidence JSON after signing. The signed baseline
is not deployment authorization. The existing deployer must independently
perform fresh target verification and rollback capture; apply additionally
requires the separate signed authorization, active exclusive window, and fresh
ETags. The checked-in profile remains `deploymentEligible: false`.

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
