$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$modulePath = Join-Path $root 'scripts\CandidateConsoleReleaseManifest.psm1'
$deploymentPath = Join-Path $root 'scripts\Deploy-BsoRsCandidateConsole.ps1'
$manifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json'
Import-Module $modulePath -Force

$passed = 0
function Assert-Test {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

function Assert-Throws {
    param([scriptblock]$Action, [string]$ExpectedMessage)
    try {
        & $Action
        return $false
    } catch {
        return $_.Exception.Message -ceq $ExpectedMessage
    }
}

function Get-Sha256 {
    param([byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

$stagePath = Join-Path ([IO.Path]::GetTempPath()) "bso-rs-pr60-stage-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($stagePath)
try {
    $resourceBytes = [ordered]@{
        'candidate-console.html' = [Text.UTF8Encoding]::new($false).GetBytes('<html>synthetic</html>')
        'candidate-console.css' = [Text.UTF8Encoding]::new($false).GetBytes('body { color: black; }')
        'candidate-console.js' = [Text.UTF8Encoding]::new($false).GetBytes('window.synthetic = true;')
        'candidate-console-environment.js' = [Text.UTF8Encoding]::new($false).GetBytes('window.environment = false;')
        'candidate-console-policy.js' = [Text.UTF8Encoding]::new($false).GetBytes('window.policy = false;')
        'candidate-console-availability.js' = [Text.UTF8Encoding]::new($false).GetBytes('window.availability = false;')
    }
    $stageResources = @(
        foreach ($name in $resourceBytes.Keys) {
            [IO.File]::WriteAllBytes((Join-Path $stagePath $name), $resourceBytes[$name])
            [pscustomobject]@{ path = $name; sha256 = Get-Sha256 $resourceBytes[$name] }
        }
    )
    $inventory = [ordered]@{
        classification = 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE'
        resources = @($stageResources | ForEach-Object {
            [ordered]@{ path = $_.path; sha256 = $_.sha256 }
        })
    }
    $inventoryBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json $inventory -Depth 10)
    )
    [IO.File]::WriteAllBytes((Join-Path $stagePath 'inventory.json'), $inventoryBytes)
    $stageManifest = [pscustomobject]@{
        inventorySha256 = Get-Sha256 $inventoryBytes
        resources = $stageResources
    }

    $validStage = Test-CandidateConsolePr60Stage -StagePath $stagePath -StageManifest $stageManifest
    Assert-Test ($validStage.Paths.Count -eq 6 -and
        $validStage.Inventory.classification -ceq 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE') `
        'Accept exact synthetic six-resource stage inventory'

    [IO.File]::WriteAllText(
        (Join-Path $stagePath 'candidate-console.css'),
        'tampered',
        [Text.UTF8Encoding]::new($false)
    )
    Assert-Test (Assert-Throws {
        Test-CandidateConsolePr60Stage -StagePath $stagePath -StageManifest $stageManifest
    } 'CANDIDATE_CONSOLE_PR60_STAGE_INVALID') 'Reject tampered staged content'
    [IO.File]::WriteAllBytes(
        (Join-Path $stagePath 'candidate-console.css'),
        $resourceBytes['candidate-console.css']
    )

    Remove-Item -LiteralPath (Join-Path $stagePath 'candidate-console.css')
    Assert-Test (Assert-Throws {
        Test-CandidateConsolePr60Stage -StagePath $stagePath -StageManifest $stageManifest
    } 'CANDIDATE_CONSOLE_PR60_STAGE_INVALID') 'Reject a missing staged resource'
    [IO.File]::WriteAllBytes(
        (Join-Path $stagePath 'candidate-console.css'),
        $resourceBytes['candidate-console.css']
    )

    [IO.File]::WriteAllText((Join-Path $stagePath 'unexpected.json'), '{}')
    Assert-Test (Assert-Throws {
        Test-CandidateConsolePr60Stage -StagePath $stagePath -StageManifest $stageManifest
    } 'CANDIDATE_CONSOLE_PR60_STAGE_INVALID') 'Reject extra staged files'
    Remove-Item -LiteralPath (Join-Path $stagePath 'unexpected.json')

    $defaultProfile = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $coherentlyTamperedProfile = $defaultProfile | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $coherentlyTamperedProfile.stage.resources[0].sha256 = 'f' * 64
    $coherentlyTamperedProfile.stage.inventorySha256 = 'e' * 64
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60SourcePins -Manifest $coherentlyTamperedProfile
    } 'CANDIDATE_CONSOLE_PR60_SOURCE_PIN_MISMATCH') `
        'Reject coordinated profile and staged-output hash changes'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60ApplyEligible -Manifest $defaultProfile
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') `
        'Keep the checked-in profile blocked from apply'

    $currentHash = 'a' * 64
    $publishedHash = 'b' * 64
    $reconciledState = @{
        ExpectedCurrentSha256 = $currentHash
        ExpectedPublishedSha256 = $publishedHash
        ExpectedServedSha256 = $publishedHash
        CurrentSha256 = $currentHash
        PublishedSha256 = $publishedHash
        ServedSha256 = $publishedHash
        CurrentComponentState = 1
        PublishedComponentState = 0
        CurrentVersion = '15894658'
        PublishedVersion = '15894657'
        CurrentETag = 'W/"15894658"'
        PublishedETag = 'W/"15894657"'
        ExclusiveWindowConfirmed = $true
        BackupVerified = $true
    }
    $validStateGate = Test-CandidateConsoleReleaseState @reconciledState
    Assert-Test $validStateGate.CanContinue 'Permit only a fresh, exact three-layer draft state'
    $staleEtagState = @{} + $reconciledState
    $staleEtagState.CurrentETag = 'W/"15894657"'
    $staleEtagGate = Test-CandidateConsoleReleaseState @staleEtagState
    Assert-Test (-not $staleEtagGate.CanContinue -and
        $staleEtagGate.Failures -contains 'ETAG_VERSION_MISMATCH') `
        'Reject a stale WebResource ETag'

    $targetIdentities = @{
        'os_/bso/candidate-console.html' = @{ WebResourceId = '10000000-0000-0000-0000-000000000001'; WebResourceIdUnique = '10000000-0000-0000-0000-000000000011' }
        'os_/bso/candidate-console.css' = @{ WebResourceId = '10000000-0000-0000-0000-000000000002'; WebResourceIdUnique = '10000000-0000-0000-0000-000000000012' }
        'os_/bso/candidate-console.js' = @{ WebResourceId = '10000000-0000-0000-0000-000000000003'; WebResourceIdUnique = '10000000-0000-0000-0000-000000000013' }
    }
    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath $manifestPath `
            -RepositoryRoot $root `
            -StagePath $stagePath `
            -ResourceIdentities $targetIdentities `
            -TargetEnvironmentName 'Wrong target' `
            -TargetAppUniqueName 'srapp' `
            -TargetSolutionUniqueName 'os_sr_bso_rs_support'
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE_INVALID') 'Reject a mismatched target'
    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath (Join-Path $stagePath 'profile.json') `
            -RepositoryRoot $root `
            -StagePath $stagePath `
            -ResourceIdentities $targetIdentities `
            -TargetEnvironmentName 'VN LMV IT' `
            -TargetAppUniqueName 'srapp' `
            -TargetSolutionUniqueName 'os_sr_bso_rs_support'
    } 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED') `
        'Reject an unsupported profile path'
    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath $manifestPath `
            -RepositoryRoot $root `
            -StagePath (Join-Path $root 'tests') `
            -ResourceIdentities $targetIdentities `
            -TargetEnvironmentName 'VN LMV IT' `
            -TargetAppUniqueName 'srapp' `
            -TargetSolutionUniqueName 'os_sr_bso_rs_support'
    } 'CANDIDATE_CONSOLE_PR60_STAGE_PATH_UNSAFE') 'Reject an in-repository stage path'

    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile(
        $deploymentPath,
        [ref]$tokens,
        [ref]$parseErrors
    )
    Assert-Test ($parseErrors.Count -eq 0) 'Parse deployer without PowerShell syntax errors'
    $deployer = Get-Content -LiteralPath $deploymentPath -Raw
    $releaseModule = Get-Content -LiteralPath $modulePath -Raw
    Assert-Test ($deployer.Contains('if ($ETag) { $headers[''If-Match''] = $ETag }') -and
        $deployer.Contains('$script:Journal.PublishXml = ''OUTCOME_AMBIGUOUS''') -and
        $deployer.Contains('$script:Journal.PublishXml = ''RECONCILIATION_FAILED''') -and
        $deployer.Contains('Assert-PublishedWebResourceReadback')) `
        'Require conditional ETag writes, journaled ambiguous outcomes, and publish readback'
    $publishStart = $deployer.IndexOf(
        '$parameterXml = New-CandidateConsolePublishParameterXml',
        [StringComparison]::Ordinal
    )
    $publishEnd = $deployer.IndexOf('Assert-PublishedWebResourceReadback', $publishStart)
    $publishBlock = if ($publishStart -ge 0 -and $publishEnd -gt $publishStart) {
        $deployer.Substring($publishStart, $publishEnd - $publishStart)
    } else { '' }
    Assert-Test ($publishBlock.Contains(
            "Invoke-DataverseRequest -Method POST -Path 'PublishXml'"
        ) -and
        $publishBlock.Contains('-WebResourceIds $script:Journal.ResourceIds') -and
        $publishBlock.Contains('REJECTED_OR_UNCERTAIN') -and
        $publishBlock.Contains('stop without retry') -and
        $deployer.Contains('CANDIDATE_CONSOLE_PR60_RELEASE_PUBLISHED')) `
        'Dispatch one scoped publish and stop on rejected or uncertain outcomes'
    Assert-Test ($deployer.Contains('PUBLISH_ACCEPTED_RECONCILIATION_FAILED') -and
        $releaseModule.Contains('CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') -and
        $deployer.Contains('Test-Phase22BRecoveryBackup') -and
        $deployer.Contains('Read-only PR60 Candidate Console LIVE rollback capture') -and
        $deployer.Contains("candidateConsoleReleaseVersion -notin @('2.2C', 'PR60')")) `
        'Require verified rollback capture and fail closed on partial publish readback'

    Write-Output "Candidate Console PR60 tests passed: $passed"
} finally {
    Remove-Item -LiteralPath $stagePath -Recurse -Force -ErrorAction SilentlyContinue
}
