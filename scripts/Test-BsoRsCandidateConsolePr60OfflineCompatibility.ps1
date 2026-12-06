#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RepositoryRoot,
    [Parameter(Mandatory)][string]$StagePath,
    [Parameter(Mandatory)][string]$EvidenceDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repository = [IO.Path]::GetFullPath($RepositoryRoot)
$profilePath = Join-Path $repository 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
$policyManifestPath = Join-Path $repository 'docs\CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json'
$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
Import-Module (Join-Path $repository 'scripts\CandidateConsolePr60OfflineCompatibility.psm1') -Force

$result = Test-CandidateConsolePr60OfflineCompatibility `
    -EvidenceDirectory $EvidenceDirectory `
    -RepositoryRoot $repository `
    -Profile $profile `
    -ProfilePath $profilePath `
    -StagePath $StagePath `
    -ApprovedPolicyManifestPath $policyManifestPath

Write-Output $result
Write-Output 'Offline review only. No baseline is prepared or signed; deployment and apply remain blocked.'
