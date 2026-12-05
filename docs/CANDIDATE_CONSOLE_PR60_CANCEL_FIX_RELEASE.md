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
published-served bytes, versions and mandatory Dataverse row ETags,
app/solution identity, membership, and the configured installed environment
resource. A served HTTP ETag is optional; when present it must remain stable
through readback. The collector re-reads all six resources and served URLs
before writing evidence, refusing changes during collection.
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

**Owner decision (2026-12-05, PR57 review comment 7432542187):** Option B,
read-only discovery, is authorized as a separate path. It does not remove or
relax the signed target-identity gate in the existing collector, nor the
signed installed-baseline, fresh verification, rollback, signed apply
authorization, trusted signer, ETag, and exclusive-window gates. Discovery
requires no certificate and does not confer deployment or apply authority.

### Collect unsigned discovery evidence

The separate discovery command accepts only an external JSON scope with these
seven fields: `environmentName`, `environmentId`, `organizationUrl`,
`organizationId`, `appUniqueName`, `appId`, and `solutionUniqueName`. Obtain
the exact URL and IDs independently from the authorized operator's protected
target records. Do not copy them into the repository. The command checks the
scope against this profile, `pac org who --environment <scope URL>`, the
existing delegated Az user/tenant, the Dataverse audience and
`user_impersonation` scope, token validity, and a same-origin `WhoAmI` user
match. It uses no signed target-identity input and does not initiate
authentication.

The discovery collector queries only the six exact WebResource names, the
named app and solution, and verifies the app and each resource have exactly
one expected component membership in that solution. It captures
unpublished/current, published, and served bytes; ETags and row versions;
installed environment configuration and HTML cache bindings. It
re-reads each resource's current/published rows and served URL and stops on
missing/ambiguous rows, membership or identity mismatch, denied reads,
redirects, pagination, draft/served drift, missing Dataverse row ETags, or
row-version changes. A missing served HTTP ETag is recorded as unavailable;
if present, it must remain stable between reads. All requests are same-origin
HTTPS GETs with redirects and retries disabled; no business rows are queried.

The Dataverse Web API entity set is `webresourceset` (the metadata
`EntitySetName`), not the logical name `webresource` or collection label.
Both collectors use that entity set for identity and published-definition
reads. Current/unpublished bytes are read through the composable GET function
`webresourceset/Microsoft.Dynamics.CRM.RetrieveUnpublishedMultiple()`;
published bytes are never substituted if that function fails. HTTP failures
stop collection without retry or fallback. Diagnostics include request kind,
numeric HTTP status, a validated hexadecimal Dataverse error code when
present, and a GUID correlation ID when present. Response bodies, URLs, and
credentials are not included.

Use the exact clean detached source checkout at
`e75622c71884de8386ed30add8f5d0ba1f80b8bd` and the clean checkout containing
this runbook. First complete the stage-generator Create/Verify commands above
without changing or normalizing the stage. Then, in Windows PowerShell 7.4+
with the already authenticated PAC and Az user contexts:

```powershell
$repo = '<clean checkout containing this runbook and scripts>'
$stage = '<verified external path>\ux-c05-staging-pr60-cancel-fix'
$scopePath = '<protected external path>\pr60-target-scope.json'
$output = '<protected external path>\pr60-discovery-<new-run-name>'
$diagnostic = "${output}.served-diagnostic.json"

# Create this JSON outside the repository from independently confirmed target records.
$scope = [ordered]@{
    environmentName = 'VN LMV IT'
    environmentId = '<confirmed environment GUID>'
    organizationUrl = 'https://<confirmed organization host>'
    organizationId = '<confirmed organization GUID>'
    appUniqueName = 'srapp'
    appId = '<confirmed app GUID>'
    solutionUniqueName = 'os_sr_bso_rs_support'
}
$scope | ConvertTo-Json | Set-Content -LiteralPath $scopePath -Encoding utf8NoBOM
if (Test-Path -LiteralPath $output) { throw 'Use a new empty external output path.' }

pwsh -NoProfile -File (Join-Path $repo 'scripts/Discover-BsoRsCandidateConsolePr60Baseline.ps1') `
    -RepositoryRoot $repo -StagePath $stage -ScopePath $scopePath -OutputDirectory $output
if ($LASTEXITCODE -ne 0) {
    if (Test-Path -LiteralPath $diagnostic) {
        Write-Output "Failure-only served diagnostic: $diagnostic"
    }
    throw 'Read-only discovery failed; stop for review.'
}

pwsh -NoProfile -File (Join-Path $repo 'scripts/Test-BsoRsCandidateConsolePr60Discovery.ps1') `
    -RepositoryRoot $repo -StagePath $stage -EvidenceDirectory $output
if ($LASTEXITCODE -ne 0) { throw 'Discovery evidence validation failed; stop for review.' }
```

Replace every placeholder from authorized records before running; do not
guess a host or GUID. The output is a new protected external directory
containing `discovery-evidence.json` and exactly 18 layer-byte captures. The
evidence binds the raw scope-file hash, source-profile hash, stage inventory
hash, actual PAC/WhoAmI user IDs, Az tenant ID, a one-way delegated-account
identifier, audience/scope/token-expiry claims, resource IDs, current,
published and served hashes/ETags/versions, configuration, cache bindings,
and GET/readback counts. It contains no access token or delegated account
name. It explicitly states `UNSIGNED_DISCOVERY_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE`,
`deploymentEligible: false`, and `applyAuthorized: false`. Served WebResource
versions are recorded as unavailable, with the published row's version only
as correlation evidence.

For Windows execution of the collector entrypoints, use a clean tool checkout
and check out the tracked PowerShell files as LF without changing the external
stage:

```powershell
git -c core.autocrlf=false -c core.eol=lf checkout HEAD -- `
    scripts/CandidateConsolePr60BaselineCollector.psm1 `
    scripts/Collect-BsoRsCandidateConsolePr60Baseline.ps1 `
    scripts/Discover-BsoRsCandidateConsolePr60Baseline.ps1
git ls-files --eol -- `
    scripts/CandidateConsolePr60BaselineCollector.psm1 `
    scripts/Collect-BsoRsCandidateConsolePr60Baseline.ps1 `
    scripts/Discover-BsoRsCandidateConsolePr60Baseline.ps1
```

Confirm each file reports `i/lf` and `w/lf` before executing. The earlier
native-Windows verification covered stage Create/Verify using an LF checkout;
it did not execute these newer collector scripts on Windows.

The output uses the distinct purpose
`CANDIDATE_CONSOLE_PR60_READ_ONLY_DISCOVERY`; it does not contain
`installed-baseline-review-required.json` or a signed target identity. The
offline verifier checks exact file/resource sets, all capture hashes,
identity/version/ETag bindings, installed configuration, cache references,
GET-only request evidence, and disabled gates. The existing signed-evidence
reader rejects the discovery document as an installed baseline even if a
test signer signs its unchanged bytes. Do not change flags or repurpose the
discovery document as a baseline.

### Offline installed-evidence compatibility review

After discovery has already completed and its protected output has been
preserved, this separate offline check validates the existing 18 captures
against the pinned source without repeating discovery or contacting PAC,
Dataverse, or a provider:

```powershell
$repo = '<clean tool repository checkout>'
$stage = '<verified external PR60 cancel-fix stage>'
$evidence = '<existing protected discovery output directory>'
pwsh -NoProfile -File (Join-Path $repo 'scripts/Test-BsoRsCandidateConsolePr60OfflineCompatibility.ps1') `
    -RepositoryRoot $repo -StagePath $stage -EvidenceDirectory $evidence
if ($LASTEXITCODE -ne 0) { throw 'Offline compatibility review failed; stop for independent review.' }
```

The check reuses the strict discovery and stage validators, confirms the exact
three-resource installed write baseline and version pins, and verifies both
the installed HTML cache tokens against served dependency hashes and the
pinned-source HTML tokens against source hashes. It checks the Candidate Core
API contract on pinned JavaScript, the approved policy hash from the existing
NORMAL-mode release manifest, the target-bound environment configuration
against its actual captured bytes, and all disabled UI/runtime gates. The
three read-only dependencies are not compared to the unconfigured source
template or treated as write targets. Output contains review status, counts,
and hashes only; it does not print target or operator identifiers.

This command creates no file, baseline, signature, authorization, or
deployment artifact. Do not prepare an installed baseline from unsigned
discovery output: the discovery validator intentionally rejects a baseline
document in that directory. The existing approved detached-CMS process and
signed-baseline/apply checks remain in force.

**Remaining external policy decision:** the organization’s authorized
security-policy owner must confirm whether detached CMS signing is mandatory
for the installed baseline and apply authorization and, if mandatory, identify
the already-approved signer/trust policy. Until that decision and approved
trust material are supplied, retain the current detached-signature and
trusted-signer gates; no alternative trust mechanism is inferred.

### Target-bound HTML artifact

The offline compatibility review reports a legacy environment/policy cache
label that differs from the retained installed dependency hash as a finding,
not as dependency-byte drift. It permits artifact generation only when the
discovery validator accepts all captures and the environment and policy
current, published, and served bytes have identical hashes. The approved
installed policy pin, target-bound configuration, and the HTML CSS/JS cache
bindings are still checked. Any byte mismatch or invalid target/configuration
continues to fail closed.

To derive the separate HTML file from the verified stage and already-collected
protected evidence, choose a **new output path** under a protected external
parent directory; ensure the parent directory's access controls are
appropriately restricted, as the script does not inspect OS ACLs. The command
performs no PAC, Dataverse, provider, or URL request:

```powershell
$repo = '<clean tool repository checkout>'
$stage = '<verified external PR60 cancel-fix stage>'
$evidence = '<existing protected discovery output directory>'
$artifact = '<new directory under a protected external parent>'
pwsh -NoProfile -File (Join-Path $repo 'scripts/New-BsoRsCandidateConsolePr60TargetBoundHtml.ps1') `
    -RepositoryRoot $repo -StagePath $stage -EvidenceDirectory $evidence -OutputDirectory $artifact
if ($LASTEXITCODE -ne 0) { throw 'Target-bound HTML generation failed; stop for independent review.' }
```

The directory is created atomically and contains `candidate-console.html` plus
`artifact-manifest.json`. The generator changes only the unique environment
and policy query tokens, setting each to the prefix of its retained,
validated installed dependency bytes. It preserves the pinned CSS/JS tokens
and verifies the exact byte transformation in reverse. The version-1 manifest
binds the output hash and generation time to profile/stage hashes, target
identity, dependency current/published/served hashes, and the fixed
three-resource write allowlist. Discovery evidence is validated during
generation but is not copied into or represented by an unverifiable evidence
hash in the artifact manifest. The manifest contains target identifiers and
must remain in the protected external directory. The newly derived CSS/JS URLs are not
read as part of this offline command; their actual published/served
verification remains a guarded deployment readback.

For the PR60 V2 profile, the existing
[`Deploy-BsoRsCandidateConsole.ps1`](../scripts/Deploy-BsoRsCandidateConsole.ps1)
accepts `-Pr60HtmlArtifactManifestPath <artifact>\artifact-manifest.json`.
Before assigning the sibling HTML to the existing three-resource refresh, it
checks the manifest schema, exact target against the signed installed
baseline, source profile/stage, dependency hashes, byte-exact transformation,
and write allowlist. It does not accept a generic HTML path as a substitute.
The artifact remains unsigned and `deploymentEligible=false`; this parameter
does not authorize apply or weaken the existing signed baseline, separate
signed apply authorization, active exclusive window, recovery backup, fresh
ETag/CAS, scoped publish, or readback requirements. No profile pin, discovery
capture, dependency resource, or historical manifest is rewritten.

### Failure-only served-response diagnostic

If a served-resource GET fails, returns an empty body, or fails the existing
served-bytes check, the collector writes
`<OutputDirectory>.served-diagnostic.json` beside the requested output path.
Use a protected external parent directory for both paths. This bounded JSON
is explicitly `LOCAL_DIAGNOSTIC_ONLY_NOT_EVIDENCE`, has
`deploymentEligible: false` and `applyAuthorized: false`, and is not accepted
as discovery, signed-baseline, rollback, or apply evidence. It does not create
the requested evidence directory or contain resource bytes, raw ETag values,
URLs, target identifiers, response bodies, or credentials.

The report separates mandatory current/published Dataverse row-ETag presence
from the optional served HTTP ETag-presence indicator. It records current, published, and
served byte lengths and SHA-256 values, response status when received,
byte-match booleans, and allowlisted content-type/content-encoding
classifications. Missing HTTP ETag is represented as unavailable/null and is
not a stop condition when served bytes match and repeated reads remain stable.
If an HTTP ETag is supplied, changes remain a stop condition. No ETag is
inferred or fabricated. On transport failure, HTTP status and response
headers are reported as unavailable. Diagnostics do not cause retries or
additional requests, and a failure never produces successful evidence.
Dataverse row ETags remain mandatory and independent.

### Environment configuration contract

The strict collector accepts the generated
`const configuration = <JSON>` wrapper and the existing legacy
`Object.freeze({ ... })` literal wrapper. Both are parsed as bounded data; the
JavaScript wrapper is never evaluated. The parser rejects duplicate or
unknown fields, unsupported value types, unsafe target URLs/IDs, and any
configuration that enables availability or violates the synthetic/dev mode
policy. Optional fields remain absent when absent; the parser does not inject
defaults. Collection, discovery evidence validation, and signed installed
baseline validation use the same schema and target-binding rules.

If parsing, schema validation, or target binding fails after the exact
environment resource has been read, the collector writes
`<OutputDirectory>.configuration-diagnostic.json` in the protected external
parent. It contains only the parser format classification, byte length/hash,
known-field presence and type, unexpected-field count, and bounded hashes and
lengths/statuses for current, published, and served bytes. It omits raw
configuration values, URLs, resource/target IDs, bodies, and credentials. This
file is marked `LOCAL_DIAGNOSTIC_ONLY_NOT_EVIDENCE`, is not accepted by the
evidence readers, and cannot authorize deployment or apply. A failed
configuration check still stops strict collection and produces no baseline.

Run the isolated parser/schema tests with:

```powershell
pwsh -NoProfile -File tests/CandidateConsoleEnvironmentConfiguration.Tests.ps1
```

### Complete read-only observation mode

For diagnosis when the strict discovery collector stops on a served-byte or
served-ETag inconsistency, the same authenticated entrypoint has an explicit
`-ObservationOnly` mode. It first validates the external scope, PAC/Az identity,
WhoAmI, app/solution membership, and all six exact WebResource identities and
memberships. It then reads current, published, and served layers twice for
each resource. A successful collection is marked complete even when byte,
ETag, empty-body, or between-read findings make one or more resources
inconsistent. Identity, authorization, origin, or transport failure stops the
collection and writes no output; there are no retries or substituted bytes.

Use a new protected external output directory. The diagnostic records request
kinds/statuses, resource names, and the external scope-file hash, but no target
identifiers, request URLs, resource bodies, raw ETags, response bodies, or
credentials; handle and share it as sensitive operational evidence:

```powershell
$repo = '<this clean repository checkout>'
$stage = '<verified external PR60 cancel-fix stage>'
$scope = '<external independently confirmed scope.json>'
$output = '<protected external path>\pr60-observation-review'
if (Test-Path -LiteralPath $output) { throw 'Use a new observation output path.' }
pwsh -NoProfile -File (Join-Path $repo 'scripts/Discover-BsoRsCandidateConsolePr60Baseline.ps1') `
    -RepositoryRoot $repo `
    -StagePath $stage `
    -ScopePath $scope `
    -OutputDirectory $output `
    -ObservationOnly
if ($LASTEXITCODE -ne 0) { throw 'Observation collection failed; stop for review.' }
```

The sole output is `observation-diagnostic.json` with purpose
`CANDIDATE_CONSOLE_PR60_READ_ONLY_OBSERVATION`,
`deploymentEligible: false`, `applyAuthorized: false`, and
`promotionAllowed: false`. It is not discovery qualification, an installed
baseline, rollback evidence, apply authorization, or deployer input—even if
someone signs the diagnostic. Completeness and consistency are separate:
transport/identity failures produce no complete report, while a complete
report can enumerate inconsistencies for every resource. The switch leaves
the default strict discovery behavior unchanged.

### Separate release-policy decisions

- **CMS signatures:** the release tooling requires a trusted detached-CMS
  signature for installed-baseline evidence and a separate signed apply
  authorization. The reviewed project rules do not establish the
  organization’s signer-provisioning/approval policy or resolve the reported
  historical unsigned-package versus protected-key build discrepancy. Obtain
  the authorized policy and signer inputs independently; do not downgrade a
  gate, select a local certificate, or export private keys.
- **Served HTTP ETag:** the owner approved making this HTTP validator optional
  for read-only collection. Exact current/published/served bytes, stable
  repeated hashes, cache bindings, and mandatory Dataverse row ETags remain
  required. When an HTTP ETag is present, it must remain stable; absence is
  recorded explicitly as unavailable/null. This does not alter signed baseline,
  apply authorization, rollback, or conditional-write requirements.

Synthetic validation for this source change passed: collector/discovery/
observation checks 1,320; PR60 cancel-fix preflight 8; PR60 release verifier
25; Console scheduling 41/41. `CandidateConsole.Tests.ps1` still stops at the
existing NORMAL-only source/pin assertion, before the remainder of that suite.
The exact detached-source stage inventory was verified at
`91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59`.
These are offline synthetic checks, not target evidence or a runtime claim;
the agent made no PAC, tenant, provider, or deployment request.

An authorized reviewer must independently reconcile the scope, captures,
served bytes, app/solution membership, and target records. Only after that
review may the operator use the existing approved process to create the exact
`CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE` document and have the approved
signer sign those exact canonical bytes. This path does not generate or sign
that baseline automatically. Continue to run the existing signed collector
when its approved signed target identity is available. Discovery output is
not accepted as a signed baseline, deployment authorization, rollback
capture, or approval. No resource is changed, published, imported, or
registered by either read-only collection command.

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
