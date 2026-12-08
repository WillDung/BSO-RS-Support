$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$modulePath = Join-Path $root 'scripts\CandidateConsoleReleaseManifest.psm1'
$deploymentPath = Join-Path $root 'scripts\Deploy-BsoRsCandidateConsole.ps1'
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

$resourceIdentities = @{
    'os_/bso/candidate-console.html' = @{
        WebResourceId = 'd83e5079-ced1-f111-a05a-7c1e52376817'
    }
    'os_/bso/candidate-console.css' = @{
        WebResourceId = 'dbf3efa7-ced1-f111-a05a-002248a1ba20'
    }
    'os_/bso/candidate-console.js' = @{
        WebResourceId = '564803aa-ced1-f111-a05c-70a8a581cbfa'
    }
}
$releasePath = Join-Path $root 'docs\CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
$sourceManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_MINUTE_PRECISE_LOCAL_MANIFEST.json'
$ancestorManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'
$sourcePaths = @{
    'os_/bso/candidate-console.html' = Join-Path $root `
        'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
    'os_/bso/candidate-console.css' = Join-Path $root `
        'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
    'os_/bso/candidate-console.js' = Join-Path $root `
        'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
}
$originalManifestText = Get-Content -LiteralPath $releasePath -Raw
$testRoot = Join-Path $env:TEMP "bso-rs-minute-precise-release-tests-$PID"
if (Test-Path -LiteralPath $testRoot) {
    throw 'Minute-precise release test directory unexpectedly exists.'
}
$testDocs = Join-Path $testRoot 'docs'
$testWebResources = Join-Path $testRoot 'solutions\CandidateConsole\WebResources\os_\bso'
[void][IO.Directory]::CreateDirectory($testDocs)
[void][IO.Directory]::CreateDirectory($testWebResources)
$testReleasePath = Join-Path $testDocs 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
$null = Copy-Item -LiteralPath $sourceManifestPath -Destination $testDocs
$null = Copy-Item -LiteralPath $ancestorManifestPath -Destination $testDocs
$null = Copy-Item -LiteralPath (
    Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json'
) -Destination $testDocs
foreach ($resourceName in @(
    'os_/bso/candidate-console.html',
    'os_/bso/candidate-console.css',
    'os_/bso/candidate-console.js'
)) {
    $fileName = [IO.Path]::GetFileName($sourcePaths[$resourceName])
    $null = Copy-Item -LiteralPath $sourcePaths[$resourceName] `
        -Destination (Join-Path $testWebResources $fileName)
}
$testSourcePaths = @{
    'os_/bso/candidate-console.html' = Join-Path $testWebResources 'candidate-console.html'
    'os_/bso/candidate-console.css' = Join-Path $testWebResources 'candidate-console.css'
    'os_/bso/candidate-console.js' = Join-Path $testWebResources 'candidate-console.js'
}
[IO.File]::WriteAllText($testReleasePath, $originalManifestText)

function Get-TestPlan {
    param([hashtable]$Overrides = @{})
    $parameters = @{
        ManifestPath = $testReleasePath
        RepositoryRoot = $testRoot
        ResourceIdentities = $resourceIdentities
        SourcePaths = $testSourcePaths
    }
    foreach ($key in $Overrides.Keys) { $parameters[$key] = $Overrides[$key] }
    Get-CandidateConsoleMinutePreciseReleasePlan @parameters
}

try {
    $plan = Get-TestPlan
    Assert-Test ($plan.ReleaseVersion -ceq '2.3' -and
        $plan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
        $plan.Manifest.ownerDeploymentApproval -ceq 'PENDING_OWNER_PUBLICATION_APPROVAL' -and
        $plan.Manifest.baseline.manifest -ceq 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json' -and
        $plan.Manifest.resources.Count -eq 3) `
        'Accept the exact three-resource Scheduling UI release while retaining the latest verified ancestor'
    Assert-Test ($plan.Manifest.uiContract.minutePrecision -and
        $plan.Manifest.uiContract.selectableMergedCommonFreeWindows -and
        $plan.Manifest.uiContract.detailedBusyFreeIntervalsRemainUnmerged -and
        $plan.Manifest.uiContract.manualSchedulingPreserved -and
        -not $plan.Manifest.uiContract.confirmBookingEnabled -and
        -not $plan.Manifest.uiContract.availabilityRequestsEnabled -and
        $plan.Manifest.coreCompatibility.installedVersion -ceq '1.0.16.0') `
        'Keep exact-minute UI compatibility, manual scheduling, provider fail-closed and booking disabled'

    $unsupportedPath = Join-Path $testDocs 'unsupported.json'
    [IO.File]::WriteAllText($unsupportedPath, '{}')
    Assert-Test (Assert-Throws {
        Get-TestPlan @{ ManifestPath = $unsupportedPath }
    } 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED') `
        'Reject manifest files outside the exact supported path'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.environmentName = 'Unapproved target'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST_INVALID') `
        'Reject a different environment identity'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.resources[0].webResourceId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:os_/bso/candidate-console.html') `
        'Reject an incorrect WebResource ID'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.resources[0].previousSha256 = '0' * 64
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:os_/bso/candidate-console.html') `
        'Reject an unexpected or drifted published ancestor hash'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.resources[1].cacheToken = '000000000000'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_CACHE_PIN_INVALID') `
        'Reject a CSS cache token that differs from the exact source hash'

    [IO.File]::WriteAllText($testReleasePath, $originalManifestText)
    $mutatedScript = Join-Path $testRoot 'candidate-console-mutated.js'
    [IO.File]::Copy($testSourcePaths['os_/bso/candidate-console.js'], $mutatedScript)
    [IO.File]::AppendAllText($mutatedScript, "`n// synthetic test mutation")
    $mismatchedPaths = @{} + $testSourcePaths
    $mismatchedPaths['os_/bso/candidate-console.js'] = $mutatedScript
    Assert-Test (Assert-Throws {
        Get-TestPlan @{ SourcePaths = $mismatchedPaths }
    } 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:os_/bso/candidate-console.js') `
        'Reject JavaScript source bytes that do not match the release SHA-256'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.status = 'READY_FOR_DEPLOYMENT'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_GATES_INVALID') `
        'Do not make the release ready without owner approval and an eligible deployment record'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.status = 'READY_FOR_DEPLOYMENT'
    $manifest.ownerDeploymentApproval = 'APPROVED_IN_DEPLOYMENT_REQUEST'
    $manifest.exclusivePublishingWindow = 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
    $manifest.deployment.eligible = $true
    $manifest.rollback.backupCapturedReadOnly = $false
    $manifest.rollback.backupManifestSha256 = ''
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_GATES_INVALID') `
        'Require a verified rollback backup even after owner approval'

    foreach ($unsafeMutation in @(
        @{ Path = 'coreCompatibility.providerOperational'; Value = $true },
        @{ Path = 'uiContract.availabilityRequestsEnabled'; Value = $true },
        @{ Path = 'uiContract.bookingEnabled'; Value = $true },
        @{ Path = 'deployment.flowChanges'; Value = 1 },
        @{ Path = 'deployment.backendChanges'; Value = 1 }
    )) {
        $manifest = $originalManifestText | ConvertFrom-Json
        $cursor = $manifest
        $segments = $unsafeMutation.Path.Split('.')
        for ($index = 0; $index -lt ($segments.Count - 1); $index++) {
            $cursor = $cursor.($segments[$index])
        }
        $cursor.($segments[-1]) = $unsafeMutation.Value
        [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
        Assert-Test (Assert-Throws { Get-TestPlan } `
            'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_SCOPE_INVALID') `
            "Reject unsafe release mutation at $($unsafeMutation.Path)"
    }

    $matchingState = @{
        ExpectedCurrentSha256 = 'a' * 64
        ExpectedPublishedSha256 = 'b' * 64
        ExpectedServedSha256 = 'b' * 64
        CurrentSha256 = 'a' * 64
        PublishedSha256 = 'b' * 64
        ServedSha256 = 'b' * 64
        CurrentComponentState = 1
        PublishedComponentState = 0
        CurrentVersion = '15896608'
        PublishedVersion = '15896607'
        CurrentETag = 'W/"15896608"'
        PublishedETag = 'W/"15896607"'
        ExclusiveWindowConfirmed = $true
        BackupVerified = $true
    }
    $staleEtag = @{} + $matchingState
    $staleEtag.CurrentETag = 'W/"15896607"'
    $etagGate = Test-CandidateConsoleReleaseState @staleEtag
    Assert-Test (-not $etagGate.CanContinue -and
        'ETAG_VERSION_MISMATCH' -in $etagGate.Failures) `
        'Reject stale ETag state rather than treating a concurrent draft as safe'

    $expectedIds = @(
        'd83e5079-ced1-f111-a05a-7c1e52376817',
        'dbf3efa7-ced1-f111-a05a-002248a1ba20',
        '564803aa-ced1-f111-a05c-70a8a581cbfa'
    )
    $scopedXml = New-CandidateConsoleReleasePublishXml -WebResourceIds $expectedIds
    Assert-Test (@($expectedIds | Where-Object { $scopedXml.Contains($_) }).Count -eq 3 -and
        $scopedXml -notmatch 'PublishAll') `
        'Publish only the exact three authorized WebResource IDs'
    Assert-Test (Assert-Throws {
        New-CandidateConsoleReleasePublishXml -WebResourceIds @($expectedIds[0], $expectedIds[1])
    } 'CANDIDATE_CONSOLE_RELEASE_PUBLISH_SCOPE_INVALID') `
        'Reject an incomplete WebResource publication scope'

    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile(
        $deploymentPath, [ref]$tokens, [ref]$parseErrors
    )
    Assert-Test ($parseErrors.Count -eq 0) 'Parse the guarded deployer without syntax errors'
    $deployment = Get-Content -LiteralPath $deploymentPath -Raw
    Assert-Test ($deployment.Contains('[string]$CandidateConsoleMinutePreciseReleaseManifestPath') -and
        $deployment.Contains('Get-CandidateConsoleMinutePreciseReleasePlan') -and
        $deployment.Contains("pluginassemblies?%24select=pluginassemblyid,name,version,componentstate,_packageid_value") -and
        $deployment.Contains('CANDIDATE_CONSOLE_MINUTE_PRECISE_CORE_COMPATIBILITY_MISMATCH') -and
        $deployment.Contains('New-CandidateConsoleReleasePublishXml') -and
        $deployment.Contains("If-Match")) `
        'Wire the new release through the existing guarded publisher and exact Core 1.0.16 preflight'
    Write-Output "Candidate Console minute-precise release checks passed: $passed"
} finally {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
}
