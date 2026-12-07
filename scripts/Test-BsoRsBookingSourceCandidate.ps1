#requires -Version 7.4
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$manifestPath = Join-Path $repositoryRoot 'docs\P0_BOOKING_SOURCE_CANDIDATE_MANIFEST.json'
$manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json

if ($manifest.status -cne 'SOURCE_ONLY_NOT_RELEASEABLE' -or
    $manifest.deploymentEligible -ne $false -or
    $manifest.packageBuilt -ne $false -or
    $manifest.exportAvailable -ne $false -or
    $manifest.environmentConfigured -ne $false) {
    throw 'Booking source candidate must remain source-only and deployment-ineligible.'
}
if ($manifest.sourceOverlay.head -cne 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8' -or
    $manifest.sourceOverlay.base -cne '58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba' -or
    $manifest.sourceOverlay.overlaidPathCount -ne 47) {
    throw 'The exact PR46 source provenance does not match the reviewed input.'
}

$rootPrefix = $repositoryRoot + [IO.Path]::DirectorySeparatorChar
foreach ($file in $manifest.files) {
    $path = [IO.Path]::GetFullPath((Join-Path $repositoryRoot $file.path))
    if (-not $path.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        -not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Manifest source file is missing or outside the repository: $($file.path)"
    }
    if ($file.sha256 -notmatch '^[0-9a-f]{64}$') {
        throw "Manifest source hash is not finalized: $($file.path)"
    }
    $actualHash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -cne $file.sha256) {
        throw "Manifest source hash mismatch: $($file.path)"
    }
}

$availabilitySource = Join-Path $repositoryRoot 'solutions\CandidateCore\AsyncRound1AvailabilityProvider.cs'
if (-not (Select-String -LiteralPath $availabilitySource -SimpleMatch `
    'public bool IsOperational => false;' -Quiet)) {
    throw 'The availability provider must remain fail-closed.'
}

[pscustomobject]@{
    Result = 'SOURCE_CANDIDATE_VALIDATION_PASSED'
    OverlayHead = $manifest.sourceOverlay.head
    OverlaidPaths = $manifest.sourceOverlay.overlaidPathCount
    IncrementalFiles = $manifest.files.Count
    DeploymentEligible = $manifest.deploymentEligible
    PackageBuilt = $manifest.packageBuilt
    MissingInputs = $manifest.missingInputs.Count
}
