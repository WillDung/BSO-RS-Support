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
$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
Import-Module (Join-Path $repository 'scripts\CandidateConsolePr60Discovery.psm1') -Force
$result = Test-CandidateConsolePr60DiscoveryEvidence `
    -EvidenceDirectory $EvidenceDirectory `
    -RepositoryRoot $repository `
    -Profile $profile `
    -ProfilePath $profilePath `
    -StagePath $StagePath
Write-Output $result
Write-Output 'Verified discovery evidence remains unsigned and deployment-ineligible.'
