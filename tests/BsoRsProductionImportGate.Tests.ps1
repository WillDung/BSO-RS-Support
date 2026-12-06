#requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$gate = Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts\Test-BsoRsSolutionImportGate.ps1'
$prefix = Join-Path ([IO.Path]::GetTempPath()) "bso-prod-gate-$([Guid]::NewGuid().ToString('N'))"
$artifact = "$prefix.artifact"
$approvalPath = "$prefix.json"
$passed = 0
function Assert-Test([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}
try {
    [IO.File]::WriteAllText($artifact, 'synthetic hash fixture, not a solution')
    $approval = [ordered]@{
        mode = 'PROD'; environmentDisplayName = 'Synthetic'; region = 'Synthetic'
        environmentId = '11111111-1111-4111-8111-111111111111'
        organizationId = '22222222-2222-4222-8222-222222222222'
        organizationUrl = 'https://test.invalid'
        pacWhoAmIAgreement = $true; dataverseWhoAmIAgreement = $true
        targetIdentityVerified = $true; ownerApproved = $true
        authorizedDeploymentIdentityApproved = $true; solutionUniqueName = 'os_sr_bso_rs_support'
        solutionVersion = '1.0.0.4'; artifactOrigin = 'CANONICAL_SOURCE'
        artifactReleaseable = $true
        managedArtifactSha256 = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
        importApproved = $true; backupRecoveryGateComplete = $true
        securityOwnerApprovalComplete = $true; governanceGateComplete = $true
        migrationDecisionComplete = $true; releaseApprovalEvidencePresent = $true
        isProductionBusinessRuntime = $true; productionApprovalEvidencePresent = $true
    }
    function Save-Approval {
        [IO.File]::WriteAllText($approvalPath, ($approval | ConvertTo-Json))
    }
    Save-Approval
    $result = & $gate -Mode PROD -ApprovalEvidencePath $approvalPath `
        -ManagedArtifactPath $artifact -ExpectedSolutionVersion '1.0.0.4'
    Assert-Test ($result.Result -ceq 'PRODUCTION_IMPORT_PREFLIGHT_READY_NOT_EXECUTED' -and
        $result.NetworkOperations -eq 0 -and $result.Imports -eq 0) 'Matching version and complete Production evidence pass offline'
    foreach ($mutation in @('version', 'security', 'artifact', 'migration')) {
        $original = $approval | ConvertTo-Json | ConvertFrom-Json -AsHashtable
        switch ($mutation) {
            'version' { $approval.solutionVersion = '1.0.0.5' }
            'security' { $approval.securityOwnerApprovalComplete = $false }
            'artifact' { $approval.managedArtifactSha256 = 'a' * 64 }
            'migration' { $approval.migrationDecisionComplete = $false }
        }
        Save-Approval
        $rejected = $false
        try {
            $null = & $gate -Mode PROD -ApprovalEvidencePath $approvalPath `
                -ManagedArtifactPath $artifact -ExpectedSolutionVersion '1.0.0.4'
        } catch { $rejected = $true }
        Assert-Test $rejected "Production gate rejects $mutation mismatch"
        $approval = $original
    }
    "BsoRsProductionImportGate.Tests.ps1: $passed assertions passed."
} finally {
    foreach ($path in @($artifact, $approvalPath)) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
}
