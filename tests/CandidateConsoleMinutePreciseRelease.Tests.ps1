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
$testManifest = $originalManifestText | ConvertFrom-Json
$testManifest.status = 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED'
$testManifest.deployment.eligible = $false
$testManifest.deployment.writesPerformed = $false
$testManifest.exclusivePublishingWindowDetails.start = ''
$testManifest.exclusivePublishingWindowDetails.end = ''
$testManifest.exclusivePublishingWindowDetails.coordinationObservedAtUtc = ''
$testManifestText = ConvertTo-Json -InputObject $testManifest -Depth 20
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
    $gitPath = "solutions/CandidateConsole/WebResources/os_/bso/$fileName"
    $sourceCommit = [string](
        (Get-Content -LiteralPath $sourceManifestPath -Raw | ConvertFrom-Json).sourceCommit
    )
    $startInfo = [Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = 'git'
    $startInfo.ArgumentList.Add('-C')
    $startInfo.ArgumentList.Add($root)
    $startInfo.ArgumentList.Add('show')
    $startInfo.ArgumentList.Add("$($sourceCommit):$gitPath")
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    $gitProcess = [Diagnostics.Process]::Start($startInfo)
    try {
        $historicalSource = $gitProcess.StandardOutput.ReadToEnd()
        $gitError = $gitProcess.StandardError.ReadToEnd()
        $gitProcess.WaitForExit()
        if ($gitProcess.ExitCode -ne 0) {
            throw "Could not read the pinned 2.3 source: $gitError"
        }
    } finally {
        $gitProcess.Dispose()
    }
    [IO.File]::WriteAllText(
        (Join-Path $testWebResources $fileName),
        $historicalSource,
        [Text.UTF8Encoding]::new($false)
    )
}
$testSourcePaths = @{
    'os_/bso/candidate-console.html' = Join-Path $testWebResources 'candidate-console.html'
    'os_/bso/candidate-console.css' = Join-Path $testWebResources 'candidate-console.css'
    'os_/bso/candidate-console.js' = Join-Path $testWebResources 'candidate-console.js'
}
[IO.File]::WriteAllText($testReleasePath, $testManifestText)
$scheduling24ManifestName = 'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json'
$scheduling24SourceManifestName = 'CANDIDATE_CONSOLE_SCHEDULING_2_4_LOCAL_MANIFEST.json'
$scheduling24ReleasePath = Join-Path $testDocs $scheduling24ManifestName
$scheduling24SourceManifestPath = Join-Path $testDocs $scheduling24SourceManifestName
$null = Copy-Item -LiteralPath (Join-Path $root "docs\$scheduling24ManifestName") `
    -Destination $scheduling24ReleasePath
$null = Copy-Item -LiteralPath (Join-Path $root "docs\$scheduling24SourceManifestName") `
    -Destination $scheduling24SourceManifestPath
$scheduling24WebResources = Join-Path $testRoot 'scheduling24-source'
[void][IO.Directory]::CreateDirectory($scheduling24WebResources)
foreach ($resourceName in @(
    'os_/bso/candidate-console.html',
    'os_/bso/candidate-console.css',
    'os_/bso/candidate-console.js'
)) {
    $fileName = [IO.Path]::GetFileName($sourcePaths[$resourceName])
    $destination = Join-Path $scheduling24WebResources $fileName
    $null = Copy-Item -LiteralPath $sourcePaths[$resourceName] -Destination $destination
}
$scheduling24SourcePaths = @{
    'os_/bso/candidate-console.html' = Join-Path $scheduling24WebResources 'candidate-console.html'
    'os_/bso/candidate-console.css' = Join-Path $scheduling24WebResources 'candidate-console.css'
    'os_/bso/candidate-console.js' = Join-Path $scheduling24WebResources 'candidate-console.js'
}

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

function Get-TestScheduling24Plan {
    param([switch]$UiOnlyCompatibility)
    Get-CandidateConsoleMinutePreciseReleasePlan `
        -ManifestPath $scheduling24ReleasePath `
        -RepositoryRoot $testRoot `
        -ResourceIdentities $resourceIdentities `
        -SourcePaths $scheduling24SourcePaths `
        -Scheduling24Release `
        -Scheduling24UiOnlyCompatibility:$UiOnlyCompatibility
}

try {
    $plan = Get-TestPlan
    $publishedEvidence = Get-Content -LiteralPath $releasePath -Raw | ConvertFrom-Json
    Assert-Test ($publishedEvidence.status -ceq 'PUBLISHED' -and
        $publishedEvidence.ownerDeploymentApproval -ceq 'APPROVED_IN_DEPLOYMENT_REQUEST' -and
        $publishedEvidence.publication.publishedReadback -ceq 'CURRENT_PUBLISHED_SERVED_GET_RECONCILED') `
        'Preserve the actual published 2.3 receipt and readback pins without treating current 2.4 source as 2.3'
    Assert-Test ($plan.ReleaseVersion -ceq '2.3' -and
        $plan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
        $plan.Manifest.ownerDeploymentApproval -ceq 'APPROVED_IN_DEPLOYMENT_REQUEST' -and
        $plan.Manifest.exclusivePublishingWindow -ceq 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE' -and
        [string]::IsNullOrWhiteSpace($plan.Manifest.exclusivePublishingWindowDetails.start) -and
        [string]::IsNullOrWhiteSpace($plan.Manifest.exclusivePublishingWindowDetails.end) -and
        [string]::IsNullOrWhiteSpace($plan.Manifest.exclusivePublishingWindowDetails.coordinationObservedAtUtc) -and
        $plan.Manifest.baseline.manifest -ceq 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json' -and
        $plan.Manifest.resources.Count -eq 3) `
        'Record owner authorization but keep the release blocked without bounded fresh coordination evidence'
    $recordedEvidence = $originalManifestText | ConvertFrom-Json
    Assert-Test ($recordedEvidence.ownerDeploymentApprovalCommit -ceq
        '76b2395f8ac113f1a38c926f709cd15649f01479' -and
        $recordedEvidence.preflight.snapshotSha256 -cmatch '^[0-9a-f]{64}$' -and
        $recordedEvidence.rollback.backupManifestSha256 -cmatch '^[0-9a-f]{64}$' -and
        -not [string]::IsNullOrWhiteSpace($recordedEvidence.preflight.snapshotReference) -and
        -not [string]::IsNullOrWhiteSpace($recordedEvidence.rollback.externalBackupReference) -and
        @($recordedEvidence.resources | Where-Object {
            $_.readOnlyPreflight.currentETag -ceq $_.readOnlyPreflight.publishedETag -and
            $_.readOnlyPreflight.currentSha256 -ceq $_.previousSha256 -and
            $_.readOnlyPreflight.publishedSha256 -ceq $_.previousSha256 -and
            $_.readOnlyPreflight.effectiveSha256 -ceq $_.previousSha256 -and
            $_.readOnlyPreflight.draftCount -eq 0
        }).Count -eq 3) `
        'Pin actual approval, read-only snapshot, backup hash, and all three reconciled ETags and hashes'
    Assert-Test ($plan.Manifest.uiContract.minutePrecision -and
        $plan.Manifest.uiContract.selectableMergedCommonFreeWindows -and
        $plan.Manifest.uiContract.detailedBusyFreeIntervalsRemainUnmerged -and
        $plan.Manifest.uiContract.manualSchedulingPreserved -and
        -not $plan.Manifest.uiContract.confirmBookingEnabled -and
        -not $plan.Manifest.uiContract.availabilityRequestsEnabled -and
        $plan.Manifest.coreCompatibility.installedVersion -ceq '1.0.16.0') `
        'Keep exact-minute UI compatibility, manual scheduling, provider fail-closed and booking disabled'

    $capturedScheduling24ManifestText = Get-Content -LiteralPath $scheduling24ReleasePath -Raw
    $blockedScheduling24Manifest = $capturedScheduling24ManifestText | ConvertFrom-Json
    $blockedScheduling24Manifest.status = 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED'
    $blockedScheduling24Manifest.deployment.eligible = $false
    $blockedScheduling24Manifest.deployment.writesPerformed = $false
    $blockedScheduling24Manifest.exclusivePublishingWindow = 'NOT_CONFIRMED_FOR_THIS_RELEASE'
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.start = ''
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.end = ''
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.exclusivePublisherCoordination = ''
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.coordinationEvidence = ''
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.coordinationReceiptTimestampLocal = ''
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.coordinationObservedAtUtc = ''
    $blockedScheduling24Manifest.exclusivePublishingWindowDetails.coordinationCommit = ''
    $blockedScheduling24Manifest.preflight.exclusivePublishingWindowConfirmed = $false
    [IO.File]::WriteAllText(
        $scheduling24ReleasePath,
        (ConvertTo-Json -InputObject $blockedScheduling24Manifest -Depth 20),
        [Text.UTF8Encoding]::new($false)
    )
    [IO.File]::WriteAllText($testReleasePath, $originalManifestText)
    try {
        $scheduling24Plan = Get-TestScheduling24Plan
        Assert-Test ($scheduling24Plan.ReleaseVersion -ceq '2.4' -and
            $scheduling24Plan.CompatibilityProfile -ceq 'CORE_1.0.19_AVQ_1.0.4' -and
            $scheduling24Plan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
            $scheduling24Plan.Manifest.baseline.release -ceq '2.3' -and
            $scheduling24Plan.Manifest.resources.Count -eq 3 -and
            $scheduling24Plan.Manifest.coreCompatibility.requiredVersion -ceq '1.0.19.0' -and
            $scheduling24Plan.Manifest.availabilityQuery.assemblyVersion -ceq '1.0.4.0' -and
            $scheduling24Plan.Manifest.uiContract.separateManualSchedulingWorkflow -and
            $scheduling24Plan.Manifest.uiContract.manualFallbackPreservedUntilProviderOperational -and
            $scheduling24Plan.Manifest.flow.productionState -ceq 'Draft/Draft' -and
            -not $scheduling24Plan.Manifest.flow.runtimeIdentityVerified -and
            -not $scheduling24Plan.Manifest.flow.credentialUsabilityVerified -and
            -not $scheduling24Plan.Manifest.deployment.eligible -and
            -not $scheduling24Plan.Manifest.deployment.writesPerformed) `
            'Prepare 2.4 from the published 2.3 ancestor with both runtime package gates and honest blocked provider status'
        $scheduling24UiOnlyPlan = Get-TestScheduling24Plan -UiOnlyCompatibility
        Assert-Test ($scheduling24UiOnlyPlan.CompatibilityProfile -ceq 'UI_ONLY_CORE_1.0.16' -and
            $scheduling24UiOnlyPlan.Manifest.uiOnlyCompatibility.coreAssemblyVersion -ceq '1.0.16.0' -and
            $scheduling24UiOnlyPlan.Manifest.uiOnlyCompatibility.availabilityQueryAssemblyVersion -ceq '1.0.3.0' -and
            -not $scheduling24UiOnlyPlan.Manifest.uiOnlyCompatibility.availabilityRequestEnabled -and
            -not $scheduling24UiOnlyPlan.Manifest.uiOnlyCompatibility.providerOperational -and
            $scheduling24UiOnlyPlan.Manifest.uiOnlyCompatibility.manualSchedulingOperational -and
            -not $scheduling24UiOnlyPlan.Manifest.uiOnlyCompatibility.externalBookingEnabled -and
            $scheduling24UiOnlyPlan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
            -not $scheduling24UiOnlyPlan.Manifest.deployment.eligible) `
            'Allow only explicit manual-only Core 1.0.16 compatibility without enabling provider or booking'
        [IO.File]::WriteAllText(
            $scheduling24ReleasePath,
            $capturedScheduling24ManifestText,
            [Text.UTF8Encoding]::new($false)
        )
        $capturedUiOnlyEvidence = Get-Content -LiteralPath $scheduling24ReleasePath -Raw |
            ConvertFrom-Json
        Assert-Test ($capturedUiOnlyEvidence.preflight.result -ceq
            'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PREFLIGHT_READY' -and
            $capturedUiOnlyEvidence.preflight.compatibilityProfile -ceq 'UI_ONLY_CORE_1.0.16' -and
            $capturedUiOnlyEvidence.preflight.productionWrites -eq 0 -and
            $capturedUiOnlyEvidence.preflight.exclusivePublishingWindowConfirmed -eq
                ($capturedUiOnlyEvidence.exclusivePublishingWindow -ceq
                    'CONFIRMED_ACTIVE_FOR_THIS_RELEASE') -and
            $capturedUiOnlyEvidence.exclusivePublishingWindowDetails.coordinationCommit -cmatch
                '^[0-9a-f]{40}$' -and
            $capturedUiOnlyEvidence.rollback.backupCapturedReadOnly -and
            -not $capturedUiOnlyEvidence.rollback.liveRollbackTested -and
            $capturedUiOnlyEvidence.rollback.backupManifestSha256 -cmatch '^[0-9a-f]{64}$' -and
            -not [string]::IsNullOrWhiteSpace($capturedUiOnlyEvidence.rollback.externalBackupReference) -and
            @($capturedUiOnlyEvidence.resources | Where-Object {
                -not [string]::IsNullOrWhiteSpace($_.readOnlyPreflight.currentETag) -and
                $_.readOnlyPreflight.currentETag -ceq $_.readOnlyPreflight.publishedETag -and
                $_.readOnlyPreflight.currentSha256 -ceq $_.previousSha256 -and
                $_.readOnlyPreflight.publishedSha256 -ceq $_.previousSha256 -and
                $_.readOnlyPreflight.servedSha256 -ceq $_.previousSha256 -and
                $_.readOnlyPreflight.draftCount -eq 0
            }).Count -eq 3) `
            'Preserve owner coordination, captured read-only 2.3 ETags and rollback evidence without treating preflight as publication'

        $uiOnlyManifestText = Get-Content -LiteralPath $scheduling24ReleasePath -Raw
        $invalidUiOnlyManifest = $uiOnlyManifestText | ConvertFrom-Json
        $invalidUiOnlyManifest.uiOnlyCompatibility.availabilityRequestEnabled = $true
        [IO.File]::WriteAllText(
            $scheduling24ReleasePath,
            (ConvertTo-Json -InputObject $invalidUiOnlyManifest -Depth 20),
            [Text.UTF8Encoding]::new($false)
        )
        try {
            Assert-Test (Assert-Throws { Get-TestScheduling24Plan -UiOnlyCompatibility } `
                'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_SCOPE_INVALID') `
                'Reject UI-only compatibility profiles that permit NORMAL availability requests'
        } finally {
            [IO.File]::WriteAllText(
                $scheduling24ReleasePath,
                $uiOnlyManifestText,
                [Text.UTF8Encoding]::new($false)
            )
        }
        Assert-Test ((Test-Path -LiteralPath $scheduling24SourceManifestPath -PathType Leaf) -and
            (Get-Content -LiteralPath $scheduling24SourceManifestPath -Raw |
                ConvertFrom-Json).deploymentEligible -eq $false) `
            'Keep the Scheduling 2.4 source manifest explicitly local-only'

        $validScheduling24ManifestText = Get-Content -LiteralPath $scheduling24ReleasePath -Raw
        $invalidScheduling24Manifest = $validScheduling24ManifestText | ConvertFrom-Json
        $invalidScheduling24Manifest.flow.productionState = 'On'
        [IO.File]::WriteAllText(
            $scheduling24ReleasePath,
            (ConvertTo-Json -InputObject $invalidScheduling24Manifest -Depth 20),
            [Text.UTF8Encoding]::new($false)
        )
        try {
            Assert-Test (Assert-Throws { Get-TestScheduling24Plan } `
                'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_SCOPE_INVALID') `
                'Reject Scheduling 2.4 manifests that claim an active unverified Production Flow'
        } finally {
            [IO.File]::WriteAllText(
                $scheduling24ReleasePath,
                $validScheduling24ManifestText,
                [Text.UTF8Encoding]::new($false)
            )
        }
    } finally {
        [IO.File]::WriteAllText($testReleasePath, $testManifestText)
    }

    $approvedBlocked = $testManifestText | ConvertFrom-Json
    $approvedBlocked.ownerDeploymentApproval = 'APPROVED_IN_DEPLOYMENT_REQUEST'
    $approvedBlocked.exclusivePublishingWindow = 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
    $approvedBlocked.deployment.eligible = $false
    $approvedBlocked.deployment.writesPerformed = $false
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $approvedBlocked -Depth 20))
    $approvedBlockedPlan = Get-TestPlan
    Assert-Test ($approvedBlockedPlan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
        $approvedBlockedPlan.Manifest.ownerDeploymentApproval -ceq
            'APPROVED_IN_DEPLOYMENT_REQUEST' -and
        $approvedBlockedPlan.Manifest.exclusivePublishingWindow -ceq
            'CONFIRMED_ACTIVE_FOR_THIS_RELEASE') `
        'Record owner approval while keeping deployment blocked until live gates are qualified'
    Assert-Test (Test-CandidateConsoleReleaseOwnerApproval `
        -Status $approvedBlockedPlan.Manifest.status `
        -OwnerDeploymentApproval $approvedBlockedPlan.Manifest.ownerDeploymentApproval `
        -MinutePreciseRelease) `
        'Allow explicit owner approval while minute-precise live gates remain blocked'
    Assert-Test (Test-CandidateConsoleReleaseOwnerApproval `
        -Status $approvedBlockedPlan.Manifest.status `
        -OwnerDeploymentApproval 'PENDING_OWNER_PUBLICATION_APPROVAL' `
        -MinutePreciseRelease) `
        'Keep an unapproved minute-precise release blocked'
    Assert-Test (-not (Test-CandidateConsoleReleaseOwnerApproval `
        -Status 'READY_FOR_DEPLOYMENT' `
        -OwnerDeploymentApproval 'PENDING_OWNER_PUBLICATION_APPROVAL' `
        -MinutePreciseRelease)) `
        'Require owner approval before a minute-precise release is ready'
    [IO.File]::WriteAllText($testReleasePath, $testManifestText)

    $unsupportedPath = Join-Path $testDocs 'unsupported.json'
    [IO.File]::WriteAllText($unsupportedPath, '{}')
    Assert-Test (Assert-Throws {
        Get-TestPlan @{ ManifestPath = $unsupportedPath }
    } 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED') `
        'Reject manifest files outside the exact supported path'

    $manifest = $testManifestText | ConvertFrom-Json
    $manifest.environmentName = 'Unapproved target'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST_INVALID') `
        'Reject a different environment identity'

    $manifest = $testManifestText | ConvertFrom-Json
    $manifest.resources[0].webResourceId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:os_/bso/candidate-console.html') `
        'Reject an incorrect WebResource ID'

    $manifest = $testManifestText | ConvertFrom-Json
    $manifest.resources[0].previousSha256 = '0' * 64
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:os_/bso/candidate-console.html') `
        'Reject an unexpected or drifted published ancestor hash'

    $manifest = $testManifestText | ConvertFrom-Json
    $manifest.resources[1].cacheToken = '000000000000'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_CACHE_PIN_INVALID') `
        'Reject a CSS cache token that differs from the exact source hash'

    [IO.File]::WriteAllText($testReleasePath, $testManifestText)
    $mutatedScript = Join-Path $testRoot 'candidate-console-mutated.js'
    [IO.File]::Copy($testSourcePaths['os_/bso/candidate-console.js'], $mutatedScript)
    [IO.File]::AppendAllText($mutatedScript, "`n// synthetic test mutation")
    $mismatchedPaths = @{} + $testSourcePaths
    $mismatchedPaths['os_/bso/candidate-console.js'] = $mutatedScript
    Assert-Test (Assert-Throws {
        Get-TestPlan @{ SourcePaths = $mismatchedPaths }
    } 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:os_/bso/candidate-console.js') `
        'Reject JavaScript source bytes that do not match the release SHA-256'

    $manifest = $testManifestText | ConvertFrom-Json
    $manifest.status = 'READY_FOR_DEPLOYMENT'
    [IO.File]::WriteAllText($testReleasePath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_GATES_INVALID') `
        'Do not make the release ready without owner approval and an eligible deployment record'

    $manifest = $testManifestText | ConvertFrom-Json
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
        $manifest = $testManifestText | ConvertFrom-Json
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

    $restoreState = [pscustomobject]@{
        WebResourceId = 'd83e5079-ced1-f111-a05a-7c1e52376817'
        CurrentSha256 = 'a' * 64
        PublishedSha256 = 'a' * 64
        EffectiveSha256 = 'a' * 64
        CurrentComponentState = 0
        PublishedComponentState = 0
        CurrentVersionNumber = '15896608'
        PublishedVersionNumber = '15896608'
        CurrentETag = 'W/"15896608"'
        PublishedETag = 'W/"15896608"'
        CurrentWebResourceIdUnique = '11111111-2222-3333-4444-555555555551'
        PublishedWebResourceIdUnique = '11111111-2222-3333-4444-555555555552'
        PublishedMatchesCurrent = $true
    }
    $restoreGate = Test-CandidateConsoleRecoveryRestoreState `
        -State $restoreState `
        -ExpectedWebResourceId $restoreState.WebResourceId `
        -ExpectedCandidateSha256 ('a' * 64)
    Assert-Test $restoreGate.CanRestore `
        'Allow recovery when stable IDs, bytes and ETags agree despite distinct valid layer IDs'
    $restoreState.CurrentSha256 = 'b' * 64
    $restoreGate = Test-CandidateConsoleRecoveryRestoreState `
        -State $restoreState `
        -ExpectedWebResourceId $restoreState.WebResourceId `
        -ExpectedCandidateSha256 ('a' * 64)
    Assert-Test (-not $restoreGate.CanRestore -and
        'CURRENT_PUBLISHED_OR_SERVED_HASH_MISMATCH' -in $restoreGate.Failures) `
        'Reject recovery when the live resource has drifted from the exact published candidate'
    $restoreState.CurrentWebResourceIdUnique = 'not-a-guid'
    $restoreGate = Test-CandidateConsoleRecoveryRestoreState `
        -State $restoreState `
        -ExpectedWebResourceId $restoreState.WebResourceId `
        -ExpectedCandidateSha256 ('a' * 64)
    Assert-Test (-not $restoreGate.CanRestore -and
        'DRAFT_OR_LAYER_IDENTITY_MISMATCH' -in $restoreGate.Failures) `
        'Reject malformed layer identities without requiring valid layer IDs to match'
    $restoreState.CurrentWebResourceIdUnique = '11111111-2222-3333-4444-555555555551'
    $restoreState.CurrentETag = 'W/"15896607"'
    $restoreGate = Test-CandidateConsoleRecoveryRestoreState `
        -State $restoreState `
        -ExpectedWebResourceId $restoreState.WebResourceId `
        -ExpectedCandidateSha256 ('a' * 64)
    Assert-Test (-not $restoreGate.CanRestore -and
        'ETAG_VERSION_MISMATCH' -in $restoreGate.Failures) `
        'Reject a stale recovery ETag even when hashes and versions appear unchanged'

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
        $deployment.Contains('[string]$CandidateConsoleScheduling24ReleaseManifestPath') -and
        $deployment.Contains('[switch]$Scheduling24UiOnlyCompatibility') -and
        $deployment.Contains('Get-CandidateConsoleMinutePreciseReleasePlan') -and
        $deployment.Contains("pluginassemblies?%24select=pluginassemblyid,name,version,componentstate,_packageid_value") -and
        $deployment.Contains('CANDIDATE_CONSOLE_MINUTE_PRECISE_CORE_COMPATIBILITY_MISMATCH') -and
        $deployment.Contains('$phase22BUiRelease.coreCompatibility.requiredVersion') -and
        $deployment.Contains('$phase22BUiRelease.uiOnlyCompatibility.coreAssemblyVersion') -and
        $deployment.Contains('$phase22BUiRelease.uiOnlyCompatibility.availabilityQueryAssemblyVersion') -and
        $deployment.Contains('$phase22BUiRelease.uiContract.manualFallbackPreservedUntilProviderOperational -eq $true') -and
        $deployment.Contains("name eq 'os_sr_avqg'") -and
        $deployment.Contains('CANDIDATE_CONSOLE_SCHEDULING_2_4_AVAILABILITY_COMPATIBILITY_MISMATCH') -and
        $deployment.Contains('New-CandidateConsoleReleasePublishXml') -and
        $deployment.Contains("If-Match")) `
        'Wire the new release through the existing guarded publisher and exact Core 1.0.16 preflight'
    $rollbackDispatchStart = $deployment.IndexOf(
        '$script:Journal.Result = ''CANDIDATE_CONSOLE_ROLLBACK_DISPATCHING'''
    )
    $rollbackStart = $deployment.LastIndexOf(
        'if ($RestoreFromRecoveryBackup) {',
        $rollbackDispatchStart
    )
    $rollbackEnd = $deployment.IndexOf(
        "if (`$Apply -and `$candidateConsoleReleaseVersion -in @('2.2C', '2.3', '2.4')",
        $rollbackStart
    )
    $rollbackBlock = if ($rollbackStart -ge 0 -and $rollbackEnd -gt $rollbackStart) {
        $deployment.Substring($rollbackStart, $rollbackEnd - $rollbackStart)
    } else { '' }
    $rollbackApprovalCall = $deployment.IndexOf(
        '$RollbackApprovalCommit = Assert-RollbackApprovalCommit'
    )
    Assert-Test ($rollbackBlock -and
        $rollbackApprovalCall -ge 0 -and $rollbackApprovalCall -lt $rollbackStart -and
        $rollbackBlock.IndexOf('Test-Phase22BRecoveryBackup') -lt
            $rollbackBlock.IndexOf('Invoke-DataverseRequest -Method PATCH') -and
        $rollbackBlock.Contains('New-CandidateConsoleReleasePublishXml') -and
        $rollbackBlock.Contains('stop without retry')) `
        'Require separate owner rollback approval, verified backup bytes, exact scoped PublishXml and no retry'
    Write-Output "Candidate Console minute-precise release checks passed: $passed"
} finally {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
}
