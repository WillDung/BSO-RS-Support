#requires -Version 7.4
[CmdletBinding()]
param(
    [switch]$PlanOnly,
    [string]$EvidencePath,
    [string]$EvidenceSignaturePath,
    [string]$TrustedSignerThumbprint
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$manifestPath = Join-Path $repositoryRoot 'docs/P0_RUNTIME_RELEASE_QUALIFICATION_E03.json'
$legacyManifestPath = Join-Path $repositoryRoot 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
$signingContractPath = Join-Path $repositoryRoot 'docs/RELEASE_UPDATER_CONTRACT.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$legacyHash = (Get-FileHash -LiteralPath $legacyManifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
$expectedLegacyHash = '7090d6e66ed7414b4ad8c551ca6520f88251aee5a069f12494dc417c312de755'
if ($legacyHash -cne $expectedLegacyHash) {
    throw 'HISTORICAL_RUNTIME_E_MANIFEST_CHANGED'
}

$expectedHeads = [ordered]@{
    pr46Dependency = 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8'
    pr48Baseline = '3052cabcb032c3231e811e3e1fa083ebabd394e0'
    pr54Head = '225b1388d48f0e1a5c0e8809b6901cb34f255e6d'
    pr58Head = 'a36344e7deeee0c3e9a3c8135db2afdfe298ad84'
    pr60Head = 'ba24276ca551d12daeb8058140b091a7a892a251'
    mainBaseline = '58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba'
}
foreach ($name in $expectedHeads.Keys) {
    if ($manifest.createdFrom.$name -cne $expectedHeads[$name]) {
        throw 'CANDIDATE_SOURCE_PIN_MISMATCH'
    }
}
if ($manifest.status -cne 'OFFLINE_CANDIDATE_PLAN_ONLY' -or
    $manifest.deploymentEligible -ne $false -or
    $manifest.sourceComposition.peerHeadsIntegrated -ne $false -or
    $manifest.signingPolicy.dispatchSigningAllowed -ne $false -or
    $manifest.signingPolicy.signingKeyPathAllowed -ne $false) {
    throw 'CANDIDATE_MANIFEST_ENABLEMENT_OR_PROVENANCE_MISMATCH'
}

$expectedConsoleHashes = @{
    'candidate-console-availability.js' = 'a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a'
    'candidate-console-environment.js' = 'bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab'
    'candidate-console-policy.js' = '7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4'
    'candidate-console.css' = '28815d060d8db4037a8751b71ffc21adcd2f9248212e3ba51545860ce695e14b'
    'candidate-console.html' = '63cce58868b7a88809339a5d84b03b5bc7e99d06dfcd854862c8b5e09fa0ca22'
    'candidate-console.js' = '60e8224021eeee1e64b1eda1d8dd3b168c2765a96f203744d1b2cc5d24176ca2'
}
if ($manifest.sourceEvidence.pr60ConsoleStageScriptSha256 -cne
    'cc6044cc6b89e456ec248d17c842fee901936c2b0bfb59cd23d2bd0298ab99da' -or
    @($manifest.sourceEvidence.pr60ConsoleResources).Count -ne $expectedConsoleHashes.Count) {
    throw 'CONSOLE_SOURCE_INVENTORY_PIN_MISMATCH'
}
foreach ($resource in $manifest.sourceEvidence.pr60ConsoleResources) {
    if (-not $expectedConsoleHashes.ContainsKey($resource.path) -or
        $resource.sha256 -cne $expectedConsoleHashes[$resource.path] -or
        $resource.sourcePath -cne "solutions/CandidateConsole/WebResources/os_/bso/$($resource.path)") {
        throw 'CONSOLE_SOURCE_INVENTORY_PIN_MISMATCH'
    }
}
$expectedSources = @{
    'solutions/AvailabilityQuery/AvailabilityQuery.csproj' = '98a9b29ca440da3adda7502566a7a334255aac1d7617c482f4c072355222a78a'
    'solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs' = 'a7391f1a8aea1350f92765f2ed033315db48219dc406825fe97d6c4f51f46b71'
    'solutions/AvailabilityQuery/AvailabilityRules.cs' = '02c725c3289d7583320268ec66f7fab13a82bf2d8e764c4f2a18966ce5720e20'
    'solutions/AvailabilityQuery/AvailabilityRequestSecurity.cs' = '221108cec12d7d9176699bbc2b99ae3e67ace04902f1cc720fa482eb68a2db91'
    'solutions/AvailabilityQuery/availability-flow.contract.json' = '54be9f8a98605b791f16f26f68ac9ceb7ac1bfaca40cf5f1d9c53a11f04f741d'
    'solutions/AvailabilityQuery/os_sr_avchk.clientdata.json' = '2471157c91505579fd143e3713b18d60d43b7ec8d98fc27296a9b565b0155bf2'
    'solutions/CandidateCore/BookingRuntime/OutcomeReceiptRecovery.cs' = '5abb425e2432e35e908d0cabe7ab91e20342d2a778ba20be54eb4468364365cb'
    'solutions/CandidateCore/BookingRuntime/WorkItem.cs' = '486a4791a9c9ec34e3a632820ca56272cef66bd812e22fbf80da211ef3a3336e'
    'solutions/CandidateCore/BookingRuntime/WorkItemDataverseStore.cs' = '56d369e2db682b26abb3a1b79373bf0ff2abc83c4b6d13712be5f5ce144c0662'
    'solutions/AvailabilityQuery/BookingRuntime/Recovery.cs' = '540a07a0e48f45f9afc3a01d925f18d73dd5c0529fe6ea1aac194c4aac010877'
    'solutions/AvailabilityQuery/BookingRuntime/Worker.cs' = '37b039f37588e29e20b85331283da263550f6583c655a656c288548612045e4e'
    'solutions/AvailabilityQuery/BookingRuntime/WorkerContracts.cs' = 'f8c6e54094fa57e2a040a6f952121e91eca6e2f9857e3851262dcf8c488b8c1a'
}
$sourceInputs = @($manifest.sourceEvidence.pr58ReadOnlyFreeBusySources) +
    @($manifest.sourceEvidence.pr54RecoverySources)
if ($sourceInputs.Count -ne 12 -or
    $manifest.sourceEvidence.pr58Stage2SourceSha256 -cne
        'c7e9edc0078611c45e301e2a7d2c4544d91f77b3ef0f9f61cad1fd44ccd1dfab' -or
    $manifest.sourceEvidence.pr58CombinedManifestSha256 -cne
        '954335e93c834f7ded5e1f917a7cb9597c76ecce1af1f909187bd55e833d528e') {
    throw 'PEER_SOURCE_INVENTORY_PIN_MISMATCH'
}
foreach ($source in $sourceInputs) {
    if (-not $expectedSources.ContainsKey($source.path) -or
        $source.sha256 -cne $expectedSources[$source.path]) {
        throw 'PEER_SOURCE_INVENTORY_PIN_MISMATCH'
    }
}
foreach ($track in $manifest.tracks) {
    if ($track.id -ceq 'manual-scheduling-console') {
        $expectedComponents = @('os_/bso/candidate-console.html', 'os_/bso/candidate-console.css',
            'os_/bso/candidate-console.js')
        $expectedStaged = @('candidate-console-availability.js', 'candidate-console-environment.js',
            'candidate-console-policy.js', 'candidate-console.css', 'candidate-console.html',
            'candidate-console.js')
    } elseif ($track.id -ceq 'readonly-freebusy') {
        $expectedComponents = @('Flow/os_sr_avchk', 'CustomApi/os_sr_avq_complete',
            'PluginPackage/os_sr_avqg_pkg@1.0.3')
        $expectedStaged = $expectedComponents
    } else {
        $expectedComponents = @('ProposedTable/os_sr_bkrs', 'ProposedTable/os_sr_bkow',
            'ProposedCustomApi/os_sr_bkreq', 'ProposedCustomApi/os_sr_bkout',
            'PluginPackage/os_sr_cact_pkg', 'WorkerAndOutbox')
        $expectedStaged = $expectedComponents
    }
    if ([string]::Join('|', $track.components) -cne [string]::Join('|', $expectedComponents) -or
        [string]::Join('|', $track.stagedInventory) -cne [string]::Join('|', $expectedStaged)) {
        throw 'COMPONENT_PLAN_PIN_MISMATCH'
    }
}

$releaseContract = Get-Content -LiteralPath $signingContractPath -Raw | ConvertFrom-Json
if ($releaseContract.dispatch.signingAllowed -ne $false -or
    $releaseContract.dispatch.signingKeyPathAllowed -ne $false) {
    throw 'SIGNING_CONTRACT_CHANGED_REQUALIFICATION_REQUIRED'
}

$requiredTrackIds = @('manual-scheduling-console', 'readonly-freebusy', 'booking-runtime')
$tracks = @($manifest.tracks)
if ($tracks.Count -ne $requiredTrackIds.Count -or
    @($tracks | Where-Object { $_.id -notin $requiredTrackIds }).Count -gt 0 -or
    @($requiredTrackIds | Where-Object { $_ -notin $tracks.id }).Count -gt 0) {
    throw 'TRACK_SET_MISMATCH'
}

if ($PlanOnly) {
    [pscustomobject]@{
        Result = 'OFFLINE_PLAN_ONLY'
        DeploymentEligible = $false
        CandidateId = $manifest.qualificationId
        PeerHeadsIntegrated = $false
        SigningPathApproved = $false
        Tracks = @($tracks | ForEach-Object {
            [pscustomobject]@{
                Id = $_.id
                Status = $_.status
                Components = @($_.components)
                StagedInventory = @($_.stagedInventory)
            }
        })
        Blockers = @('PEER_SOURCE_HEADS_NOT_INTEGRATED', 'SIGNING_PATH_NOT_APPROVED',
            'INSTALLED_BASELINE_AND_TARGET_EVIDENCE_MISSING')
    } | ConvertTo-Json -Depth 10
    return
}

if (-not $EvidencePath -or -not $EvidenceSignaturePath -or -not $TrustedSignerThumbprint) {
    throw 'SIGNED_EXTERNAL_EVIDENCE_AND_INDEPENDENT_TRUST_PIN_REQUIRED'
}
if ($TrustedSignerThumbprint -cnotmatch '^(?:[A-Fa-f0-9]{40}|[A-Fa-f0-9]{64})$') {
    throw 'TRUSTED_SIGNER_THUMBPRINT_INVALID'
}

function Assert-NoReparsePoint([string]$Path) {
    $current = [IO.Path]::GetFullPath($Path)
    while ($current) {
        $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'EVIDENCE_SYMLINK_REJECTED'
        }
        $parent = [IO.Path]::GetDirectoryName($current)
        if (-not $parent -or $parent -ceq $current) { break }
        $current = $parent
    }
}

function Assert-ExternalPath([string]$Path, [string]$Root) {
    if ([IO.Path]::IsPathRooted($Path) -or $Path -match '(^|[\\/])\.\.([\\/]|$)') {
        throw 'EVIDENCE_PATH_UNSAFE'
    }
    $fullPath = [IO.Path]::GetFullPath((Join-Path $Root $Path))
    $relative = [IO.Path]::GetRelativePath($Root, $fullPath)
    if ($relative -ceq '.' -or $relative -ceq '..' -or
        $relative.StartsWith("..$([IO.Path]::DirectorySeparatorChar)", [StringComparison]::Ordinal) -or
        [IO.Path]::IsPathRooted($relative)) {
        throw 'EVIDENCE_PATH_UNSAFE'
    }
    Assert-NoReparsePoint $fullPath
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw 'EVIDENCE_FILE_MISSING'
    }
    return $fullPath
}

function Get-Sha256([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Assert-CmsSignature([string]$ContentPath, [string]$SignaturePath, [string]$TrustedThumbprint) {
    $content = [IO.File]::ReadAllBytes($ContentPath)
    $signature = [IO.File]::ReadAllBytes($SignaturePath)
    $cms = [System.Security.Cryptography.Pkcs.SignedCms]::new(
        [System.Security.Cryptography.Pkcs.ContentInfo]::new($content), $true)
    $cms.Decode($signature)
    if (-not $cms.Detached -or
        [Convert]::ToBase64String($cms.Encode()) -cne [Convert]::ToBase64String($signature)) {
        throw 'EVIDENCE_CMS_ENCODING_INVALID'
    }
    $cms.CheckSignature($true)
    if ($cms.SignerInfos.Count -ne 1 -or
        $cms.SignerInfos[0].Certificate.Thumbprint -cne $TrustedThumbprint) {
        throw 'EVIDENCE_SIGNER_NOT_TRUSTED'
    }
}

$evidenceFullPath = [IO.Path]::GetFullPath($EvidencePath)
$evidenceRoot = [IO.Path]::GetDirectoryName($evidenceFullPath)
if (-not (Test-Path -LiteralPath $evidenceRoot -PathType Container)) {
    throw 'EVIDENCE_ROOT_MISSING'
}
Assert-NoReparsePoint $evidenceRoot
$repoRelative = [IO.Path]::GetRelativePath($repositoryRoot, $evidenceRoot)
if (-not [IO.Path]::IsPathRooted($repoRelative) -and
    $repoRelative -cne '..' -and
    -not $repoRelative.StartsWith("..$([IO.Path]::DirectorySeparatorChar)", [StringComparison]::Ordinal)) {
    throw 'EVIDENCE_ROOT_MUST_BE_OUTSIDE_REPOSITORY'
}

$evidenceRelativePath = [IO.Path]::GetRelativePath($evidenceRoot, $evidenceFullPath)
$signatureFullPath = [IO.Path]::GetFullPath($EvidenceSignaturePath)
$signatureRelativePath = [IO.Path]::GetRelativePath($evidenceRoot, $signatureFullPath)
if ([IO.Path]::IsPathRooted($signatureRelativePath) -or
    $signatureRelativePath -ceq '..' -or
    $signatureRelativePath.StartsWith("..$([IO.Path]::DirectorySeparatorChar)", [StringComparison]::Ordinal)) {
    throw 'EVIDENCE_SIGNATURE_OUTSIDE_ROOT'
}
if ($signatureRelativePath -ceq $evidenceRelativePath) {
    throw 'EVIDENCE_MANIFEST_SIGNATURE_PATH_COLLISION'
}
Assert-NoReparsePoint $evidenceFullPath
Assert-NoReparsePoint $signatureFullPath
if (-not (Test-Path -LiteralPath $evidenceFullPath -PathType Leaf) -or
    -not (Test-Path -LiteralPath $signatureFullPath -PathType Leaf)) {
    throw 'EVIDENCE_MANIFEST_OR_SIGNATURE_MISSING'
}
Assert-CmsSignature $evidenceFullPath $signatureFullPath $TrustedSignerThumbprint
$evidence = Get-Content -LiteralPath $evidenceFullPath -Raw | ConvertFrom-Json

foreach ($name in $expectedHeads.Keys) {
    if ($evidence.sourceHeads.$name -cne $expectedHeads[$name]) {
        throw 'EVIDENCE_SOURCE_HEAD_MISMATCH'
    }
}
if (@($evidence.sourceHeads.PSObject.Properties.Name).Count -ne $expectedHeads.Count) {
    throw 'EVIDENCE_SOURCE_HEAD_SET_MISMATCH'
}
if ($evidence.evidenceVersion -ne 1 -or
    $evidence.deploymentEligible -ne $false -or
    $evidence.peerHeadsIntegrated -ne $false) {
    throw 'EVIDENCE_VERSION_OR_ENABLEMENT_INVALID'
}

$gateNames = @('isOperational', 'stage2Enabled', 'terminalDispatchEnabled',
    'bookingApiRegistered', 'bookingKeysActive', 'bookingFlowActive')
foreach ($gateName in $gateNames) {
    if ($evidence.runtimeGates.$gateName -ne $false) {
        throw 'RUNTIME_GATE_ENABLEMENT_REJECTED'
    }
}
if (@($evidence.runtimeGates.PSObject.Properties.Name).Count -ne $gateNames.Count) {
    throw 'RUNTIME_GATE_SET_MISMATCH'
}

$evidenceTracks = @($evidence.tracks)
if ($evidenceTracks.Count -ne $requiredTrackIds.Count -or
    @($evidenceTracks | Where-Object { $_.id -notin $requiredTrackIds }).Count -gt 0 -or
    @($requiredTrackIds | Where-Object { $_ -notin $evidenceTracks.id }).Count -gt 0) {
    throw 'EVIDENCE_TRACK_SET_MISMATCH'
}

$requiredProofs = @{
    'manual-scheduling-console' = @('installedBaseline', 'componentInventory', 'targetPreflight', 'rollback', 'businessSmoke')
    'readonly-freebusy' = @('installedBaseline', 'componentInventory', 'targetPreflight', 'rollback', 'businessSmoke', 'trustedIdentity', 'apiDiff')
    'booking-runtime' = @('installedBaseline', 'componentInventory', 'targetPreflight', 'rollback', 'businessSmoke',
        'schemaApproval', 'authorizationApproval', 'registrationInventory')
}
$referencedFiles = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
function Add-ReferencedFile([string]$Path) {
    if (-not $referencedFiles.Add($Path.Replace('\', '/'))) {
        throw 'EVIDENCE_FILE_REUSED'
    }
}
Add-ReferencedFile $evidenceRelativePath
Add-ReferencedFile $signatureRelativePath
$verifiedTracks = [Collections.Generic.List[object]]::new()

foreach ($track in $tracks) {
    $submitted = @($evidenceTracks | Where-Object { $_.id -ceq $track.id })[0]
    if ($submitted.status -cne 'PASS') {
        throw "TRACK_EVIDENCE_NOT_PASS:$($track.id)"
    }
    $requiredKinds = $requiredProofs[$track.id]
    $proofs = @($submitted.proofs)
    foreach ($kind in $requiredKinds) {
        $matching = @($proofs | Where-Object { $_.kind -ceq $kind })
        if ($matching.Count -ne 1) { throw "PROOF_KIND_MISSING_OR_DUPLICATED:$($track.id):$kind" }
    }
    if (@($proofs | Where-Object { $_.kind -notin $requiredKinds }).Count -gt 0) {
        throw "UNEXPECTED_PROOF_KIND:$($track.id)"
    }
    $inventoryProof = @($proofs | Where-Object { $_.kind -ceq 'componentInventory' })[0]
    $inventoryPath = Assert-ExternalPath $inventoryProof.path $evidenceRoot
    if ((Get-Sha256 $inventoryPath) -cne $inventoryProof.sha256) {
        throw 'EVIDENCE_FILE_HASH_MISMATCH'
    }
    Add-ReferencedFile ([IO.Path]::GetRelativePath($evidenceRoot, $inventoryPath))
    $inventory = Get-Content -LiteralPath $inventoryPath -Raw | ConvertFrom-Json
    $actualComponents = @($inventory.components | ForEach-Object { [string]$_ })
    $expectedComponents = @($track.components | ForEach-Object { [string]$_ })
    if ([string]::Join('|', $actualComponents) -cne [string]::Join('|', $expectedComponents)) {
        throw "COMPONENT_DELTA_MISMATCH:$($track.id)"
    }
    $actualStaged = @($inventory.stagedResources | ForEach-Object { [string]$_ })
    $expectedStaged = @($track.stagedInventory | ForEach-Object { [string]$_ })
    if ([string]::Join('|', $actualStaged) -cne [string]::Join('|', $expectedStaged)) {
        throw "STAGED_INVENTORY_MISMATCH:$($track.id)"
    }
    foreach ($proof in $proofs | Where-Object { $_.kind -cne 'componentInventory' }) {
        $proofPath = Assert-ExternalPath $proof.path $evidenceRoot
        if ((Get-Sha256 $proofPath) -cne $proof.sha256) { throw 'EVIDENCE_FILE_HASH_MISMATCH' }
        Add-ReferencedFile ([IO.Path]::GetRelativePath($evidenceRoot, $proofPath))
    }

    $artifacts = @($submitted.artifacts)
    if ($artifacts.Count -lt 1) { throw "SIGNED_ARTIFACT_MISSING:$($track.id)" }
    foreach ($artifact in $artifacts) {
        if ($artifact.sha256 -cnotmatch '^[a-f0-9]{64}$') { throw 'ARTIFACT_SHA256_INVALID' }
        $artifactPath = Assert-ExternalPath $artifact.path $evidenceRoot
        $artifactSignaturePath = Assert-ExternalPath $artifact.signaturePath $evidenceRoot
        if ((Get-Sha256 $artifactPath) -cne $artifact.sha256) { throw 'ARTIFACT_HASH_MISMATCH' }
        Assert-CmsSignature $artifactPath $artifactSignaturePath $TrustedSignerThumbprint
        Add-ReferencedFile ([IO.Path]::GetRelativePath($evidenceRoot, $artifactPath))
        Add-ReferencedFile ([IO.Path]::GetRelativePath($evidenceRoot, $artifactSignaturePath))
    }
    $verifiedTracks.Add([pscustomobject]@{ Id = $track.id; EvidenceVerified = $true })
}

$actualFiles = @(Get-ChildItem -LiteralPath $evidenceRoot -File -Force -Recurse | ForEach-Object {
    Assert-NoReparsePoint $_.FullName
    [IO.Path]::GetRelativePath($evidenceRoot, $_.FullName).Replace('\', '/')
})
if ($actualFiles.Count -ne $referencedFiles.Count -or
    @($actualFiles | Where-Object { -not $referencedFiles.Contains($_) }).Count -gt 0) {
    throw 'EVIDENCE_ROOT_HAS_MISSING_OR_EXTRA_FILES'
}
foreach ($item in Get-ChildItem -LiteralPath $evidenceRoot -Directory -Force -Recurse) {
    Assert-NoReparsePoint $item.FullName
    $relativeDirectory = [IO.Path]::GetRelativePath($evidenceRoot, $item.FullName).Replace('\', '/')
    $requiredDirectory = @($referencedFiles | Where-Object {
        $_.StartsWith("$relativeDirectory/", [StringComparison]::OrdinalIgnoreCase)
    }).Count -gt 0
    if (-not $requiredDirectory) { throw 'EVIDENCE_ROOT_HAS_EXTRA_DIRECTORY' }
}
foreach ($item in Get-ChildItem -LiteralPath $evidenceRoot -File -Force -Recurse) {
    Assert-NoReparsePoint $item.FullName
}

$report = [pscustomobject]@{
    Result = 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED'
    DeploymentEligible = $false
    CandidateId = $manifest.qualificationId
    EvidenceVerified = $true
    TrustedSignerThumbprint = $TrustedSignerThumbprint.ToUpperInvariant()
    Tracks = @($verifiedTracks)
    Blockers = @(
        'SIGNING_PATH_NOT_APPROVED',
        'PEER_SOURCE_HEADS_NOT_INTEGRATED',
        'OFFLINE_QUALIFICATION_CANNOT_AUTHORIZE_DEPLOYMENT',
        'TARGET_EXECUTION_REQUIRES_SEPARATE_APPROVAL'
    )
}
$report | ConvertTo-Json -Depth 8
exit 1
