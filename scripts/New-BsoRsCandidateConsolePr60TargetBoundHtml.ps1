#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RepositoryRoot,
    [Parameter(Mandatory)][string]$StagePath,
    [Parameter(Mandatory)][string]$EvidenceDirectory,
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repository = [IO.Path]::GetFullPath($RepositoryRoot)
$profilePath = Join-Path $repository 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
$policyManifestPath = Join-Path $repository 'docs\CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json'
$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
Import-Module (Join-Path $repository 'scripts\CandidateConsolePr60OfflineCompatibility.psm1') -Force

$result = New-CandidateConsolePr60TargetBoundHtmlArtifact `
    -EvidenceDirectory $EvidenceDirectory `
    -RepositoryRoot $repository `
    -Profile $profile `
    -ProfilePath $profilePath `
    -StagePath $StagePath `
    -ApprovedPolicyManifestPath $policyManifestPath `
    -OutputDirectory $OutputDirectory

Write-Output $result
Write-Output 'Review-only HTML artifact. It is not signed, deployment-eligible, or apply authorization.'
