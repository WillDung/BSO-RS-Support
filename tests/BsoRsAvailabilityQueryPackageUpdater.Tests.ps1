#requires -Version 7.4
[CmdletBinding()]
param(
    [string]$AvailabilityOnlyArtifactPath,
    [string]$StandardArtifactPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path $PSScriptRoot -Parent
$updaterPath = Join-Path $root 'scripts\Update-BsoRsAvailabilityQueryPluginPackage.ps1'
$manifestPath = Join-Path $root 'docs\AVQ_1.0.4_RELEASE_MANIFEST.json'
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) "bso-avq-package-updater-tests-$([Guid]::NewGuid().ToString('N'))"
$passed = 0

function Assert-Test {
    param([Parameter(Mandatory)][bool]$Condition, [Parameter(Mandatory)][string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

. $updaterPath -FunctionsOnly -ReleaseManifestPath $manifestPath

$expectedTypes = @('os_sr_avqg.CompleteAvailabilityQuery', 'os_sr_avqg.ProtectAvailabilityQuery')
$actualTypes = @(
    'os_sr_avqg.BookingRuntime.CandidateBookingApiPlugin',
    'os_sr_avqg.CompleteAvailabilityQuery',
    'os_sr_avqg.ProtectAvailabilityQuery'
)
Assert-Test (Test-ExactPluginTypeSet -Expected $expectedTypes -Actual $expectedTypes) `
    'Exact installed AVQ type set passes independent of ordering'
Assert-Test (-not (Test-ExactPluginTypeSet -Expected $expectedTypes -Actual $actualTypes)) `
    'Candidate-only unregistered booking type fails the exact type-set gate'
Assert-Test (-not (Test-ExactPluginTypeSet -Expected $expectedTypes -Actual @($expectedTypes[0], $expectedTypes[0]))) `
    'Duplicate type names cannot satisfy the exact type-set gate'
Assert-Test (Test-DateTimeEqual -Left '2026-12-02T09:37:56+07:00' -Right '2026-12-02T02:37:56Z') `
    'Timestamp comparison recognizes equivalent explicit offsets'
Assert-Test (-not (Test-DateTimeEqual -Left '2026-12-02T09:37:56Z' -Right '2026-12-02T02:37:56Z')) `
    'Timestamp comparison does not ignore a real seven-hour change'

if ($AvailabilityOnlyArtifactPath -or $StandardArtifactPath) {
    if (-not $AvailabilityOnlyArtifactPath -or -not $StandardArtifactPath) {
        throw 'Both the availability-only and standard package paths are required.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    function Get-PackagePluginTypes([string]$Path) {
        $archive = [IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($Path))
        try {
            $bytes = Read-ZipEntryBytes -Archive $archive -Name 'lib/net462/os_sr_avqg.dll'
            @(Get-PluginTypeNamesFromAssembly -AssemblyBytes $bytes)
        } finally { $archive.Dispose() }
    }
    $availabilityTypes = @(Get-PackagePluginTypes $AvailabilityOnlyArtifactPath)
    $standardTypes = @(Get-PackagePluginTypes $StandardArtifactPath)
    Assert-Test (Test-ExactPluginTypeSet -Expected $expectedTypes -Actual $availabilityTypes) `
        'Availability-only package contains exactly the installed plugin types'
    Assert-Test (Test-ExactPluginTypeSet -Expected $actualTypes -Actual $standardTypes) `
        'Standard package retains the disabled booking plugin alongside the availability types'
}

$script:Manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$script:ReadRequestCount = 0
$script:JournalWritten = $false
$candidateEvidence = [pscustomobject]@{
    PackageSha256 = [string]$script:Manifest.candidate.packageSha256
    AssemblySha256 = [string]$script:Manifest.candidate.embeddedDllSha256
    PackageVersion = [string]$script:Manifest.candidate.packageVersion
    AssemblyVersion = [string]$script:Manifest.candidate.assemblyVersion
    PluginTypes = $actualTypes
    PluginTypeSetMatches = $false
    ExtraPluginTypes = @('os_sr_avqg.BookingRuntime.CandidateBookingApiPlugin')
}
$rollbackEvidence = [pscustomobject]@{
    PackageSha256 = [string]$script:Manifest.rollbackArtifact.packageSha256
    AssemblySha256 = [string]$script:Manifest.rollbackArtifact.embeddedDllSha256
    PluginTypes = $expectedTypes
    PluginTypeSetMatches = $true
}
$artifacts = [pscustomobject]@{ Candidate = $candidateEvidence; Rollback = $rollbackEvidence }
$plan = Get-PlanResult -Artifacts $artifacts
Assert-Test ($plan.Result -ceq 'AVQ_PACKAGE_UPDATE_PLAN_BLOCKED_PLUGIN_TYPE_SET_MISMATCH' -and
    $plan.UnregisteredPluginTypes.Count -eq 1 -and $plan.NetworkOperations -eq 0 -and
    $plan.DispatchCount -eq 0 -and $plan.AutomaticRetries -eq 0 -and
    -not $plan.JournalWritten) `
    'Plan remains offline and blocks the extra candidate plugin without dispatch or journal'

$installedTypes = @(
    foreach ($type in $script:Manifest.installed.pluginTypes) {
        [pscustomobject]@{ Name = [string]$type.name; IdentitySha256 = [string]$type.identitySha256 }
    }
)
$registrations = @(
    foreach ($registration in $script:Manifest.installed.registrations) {
        [pscustomobject]@{
            Name = [string]$registration.stepName
            StepIdentitySha256 = [string]$registration.identitySha256
            MessageIdentitySha256 = if ($registration.PSObject.Properties['messageIdentitySha256']) {
                [string]$registration.messageIdentitySha256
            } else { '' }
        }
    }
)
$snapshot = [pscustomobject]@{
    PackageIdentitySha256 = [string]$script:Manifest.installed.package.identitySha256
    AssemblyIdentitySha256 = [string]$script:Manifest.installed.assembly.identitySha256
    ApiIdentitySha256 = [string]$script:Manifest.installed.customApi.identitySha256
    ApiMessageIdentitySha256 = [string]$script:Manifest.installed.customApi.messageIdentitySha256
    PluginTypes = $installedTypes
    Registrations = $registrations
    RegistrationsMatch = $true
    ApiHandlerIsStepBacked = $true
    SolutionMembershipCount = [int]$script:Manifest.solution.membershipCount
    SolutionMembershipSha256 = [string]$script:Manifest.solution.membershipSha256
    SecuritySha256 = [string]$script:Manifest.security.baselineSha256
    AvailabilityIntegrationRole = [pscustomobject]@{ ExactPrivilegeSet = $true; Unassigned = $true }
    PackageVersion = [string]$script:Manifest.installed.package.recordVersion
    PackageModifiedOn = [string]$script:Manifest.installed.package.modifiedOn
    AssemblyVersion = [string]$script:Manifest.installed.assembly.version
    AssemblyName = [string]$script:Manifest.installed.assembly.name
    AssemblyFileStore = $true
    AssemblyUnmanaged = $true
    FlowOff = $true
    RegistrationCount = $registrations.Count
}
$pacIdentity = [pscustomobject]@{ EnvironmentName = [string]$script:Manifest.target.environmentName }
$preflight = Get-PreflightResult -Artifacts $artifacts -PacIdentity $pacIdentity -Snapshot $snapshot
Assert-Test ($preflight.Result -ceq 'PROD_AVQ_PACKAGE_PREFLIGHT_BLOCKED_CANDIDATE_TYPE_SET_MISMATCH' -and
    $preflight.RegisteredPluginTypeSetMatches -and $preflight.RegistrationSetMatches -and
    $preflight.SolutionMembershipMatches -and $preflight.SecurityBaselineMatches -and
    $preflight.AvailabilityIntegrationRoleMatches -and $preflight.FlowOff -and
    -not $preflight.CandidatePluginTypeSetMatches -and
    $preflight.DispatchCount -eq 0 -and $preflight.RetryCount -eq 0 -and
    -not $preflight.JournalWritten) `
    'Preflight isolates the candidate type-set blocker after the other baseline gates pass'

$candidateEvidence.PluginTypes = $expectedTypes
$candidateEvidence.PluginTypeSetMatches = $true
$candidateEvidence.ExtraPluginTypes = @()
$readyPreflight = Get-PreflightResult -Artifacts $artifacts -PacIdentity $pacIdentity -Snapshot $snapshot
Assert-Test ($readyPreflight.Result -ceq 'PROD_AVQ_PACKAGE_PREFLIGHT_READY_NOT_DISPATCHED' -and
    $readyPreflight.PackageModifiedOnMatches -and $readyPreflight.AssemblyFileStore -and
    $readyPreflight.AssemblyUnmanaged) 'Matching variant and baseline pass every preflight gate'
$snapshot.PackageModifiedOn = '2000-01-01T00:00:00Z'
$stalePreflight = Get-PreflightResult -Artifacts $artifacts -PacIdentity $pacIdentity -Snapshot $snapshot
Assert-Test ($stalePreflight.Result -ceq 'PROD_AVQ_PACKAGE_PREFLIGHT_BLOCKED' -and
    -not $stalePreflight.PackageModifiedOnMatches -and $stalePreflight.PackageVersionMatches) `
    'Changed package timestamp blocks preflight and exposes the failing gate'
$snapshot.PackageModifiedOn = [string]$script:Manifest.installed.package.modifiedOn

$ExpectedEnvironmentId = '11111111-1111-4111-8111-111111111111'
$ExpectedOrganizationId = '22222222-2222-4222-8222-222222222222'
$matchingPacIdentity = [pscustomobject]@{
    EnvironmentId = $ExpectedEnvironmentId
    OrganizationId = $ExpectedOrganizationId
}
Assert-PacTargetMatchesExpected -PacIdentity $matchingPacIdentity
Assert-Test $true 'PAC target identity accepts exact expected environment and organization IDs'
$mismatchedPacIdentity = [pscustomobject]@{
    EnvironmentId = '33333333-3333-4333-8333-333333333333'
    OrganizationId = $ExpectedOrganizationId
}
$targetFailure = $null
try { Assert-PacTargetMatchesExpected -PacIdentity $mismatchedPacIdentity }
catch { $targetFailure = $_.Exception.Message }
Assert-Test ($targetFailure -ceq 'AVQ_TARGET_IDENTITY_MISMATCH') `
    'PAC target identity mismatch fails before Dataverse authentication'
$mismatchedPacIdentity = [pscustomobject]@{
    EnvironmentId = $ExpectedEnvironmentId
    OrganizationId = '44444444-4444-4444-8444-444444444444'
}
$targetFailure = $null
try { Assert-PacTargetMatchesExpected -PacIdentity $mismatchedPacIdentity }
catch { $targetFailure = $_.Exception.Message }
Assert-Test ($targetFailure -ceq 'AVQ_TARGET_IDENTITY_MISMATCH') `
    'PAC organization mismatch fails before Dataverse authentication'

New-Item -ItemType Directory -Path $temporaryRoot | Out-Null
try {
    $JournalPath = Join-Path $temporaryRoot 'dispatch.json'
    $journal = [ordered]@{ schemaVersion = 1; dispatchCount = 1; retryCount = 0 }
    Write-NewJournal -Journal $journal | Out-Null
    $firstJournal = Get-Content -LiteralPath $JournalPath -Raw
    $journalFailure = $null
    try { Write-NewJournal -Journal $journal | Out-Null }
    catch { $journalFailure = $_.Exception.Message }
    Assert-Test ($journalFailure -ceq 'AVQ_JOURNAL_PATH_INVALID' -and
        (Get-Content -LiteralPath $JournalPath -Raw) -ceq $firstJournal) `
        'Existing one-shot journal prevents a second reservation and preserves original evidence'

    $repositoryPathFailure = $null
    try { Assert-ExternalPath -Path (Join-Path $root 'docs\unexpected-journal.json') | Out-Null }
    catch { $repositoryPathFailure = $_.Exception.Message }
    Assert-Test ($repositoryPathFailure -ceq 'AVQ_PROTECTED_INPUT_PATH_REQUIRED') `
        'Journal and approval evidence paths cannot be stored inside the repository'
} finally {
    Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
}

$updaterSource = Get-Content -LiteralPath $updaterPath -Raw
$failureHandlerStart = $updaterSource.LastIndexOf('if (-not $FunctionsOnly)')
$failureHandler = if ($failureHandlerStart -ge 0) { $updaterSource.Substring($failureHandlerStart) } else { '' }
Assert-Test ($updaterSource.Contains('Assert-PacTargetMatchesExpected -PacIdentity $PacIdentity') -and
    $failureHandler.Contains('JournalWritten = $script:JournalWritten') -and
    -not $failureHandler.Contains('JournalWritten = $false')) `
    'Updater enforces PAC target inputs and reports whether a dispatch journal was reserved'

Write-Output "AVQ package updater offline checks passed: $script:passed"
