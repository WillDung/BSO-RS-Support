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
        WebResourceIdUnique = '3647598d-c53f-4e98-88d1-2f2bfbfb14cf'
    }
    'os_/bso/candidate-console.css' = @{
        WebResourceId = 'dbf3efa7-ced1-f111-a05a-002248a1ba20'
        WebResourceIdUnique = 'dd5427b1-ffec-4429-9242-41eccabd5431'
    }
    'os_/bso/candidate-console.js' = @{
        WebResourceId = '564803aa-ced1-f111-a05c-70a8a581cbfa'
        WebResourceIdUnique = 'fc5d887b-f80c-4d1e-99bb-559e2b213b70'
    }
}
$sourcePaths = @{
    'os_/bso/candidate-console.html' = Join-Path $root `
        'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
    'os_/bso/candidate-console.css' = Join-Path $root `
        'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
    'os_/bso/candidate-console.js' = Join-Path $root `
        'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
}
$originalManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
$originalManifestText = Get-Content -LiteralPath $originalManifestPath -Raw
$testRoot = Join-Path $env:TEMP "bso-rs-release-manifest-tests-$PID"
if (Test-Path -LiteralPath $testRoot) {
    throw 'Versioned release manifest test directory unexpectedly exists.'
}
$testDocs = Join-Path $testRoot 'docs'
[void][IO.Directory]::CreateDirectory($testDocs)
$testManifestPath = Join-Path $testDocs 'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
$testAncestorPath = Join-Path $testDocs 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json'
$testSourceManifestPath = Join-Path $testDocs 'CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json'
$null = Copy-Item -LiteralPath $originalManifestPath -Destination $testManifestPath
$null = Copy-Item -LiteralPath (
    Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json'
) -Destination $testAncestorPath
$null = Copy-Item -LiteralPath (
    Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json'
) -Destination $testSourceManifestPath

function Get-TestPlan {
    param([hashtable]$Overrides = @{})
    $parameters = @{
        ManifestPath = $testManifestPath
        RepositoryRoot = $testRoot
        ResourceIdentities = $resourceIdentities
        SourcePaths = $sourcePaths
        Phase22BManifestPath = $testAncestorPath
    }
    foreach ($key in $Overrides.Keys) { $parameters[$key] = $Overrides[$key] }
    Get-CandidateConsolePhase22CReleasePlan @parameters
}

try {
    $blockedFixture = $originalManifestText | ConvertFrom-Json
    $blockedFixture.status = 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED'
    $blockedFixture.deployment.writesPerformed = $false
    $blockedFixture.publisherCoordinationAttestation = $null
    $blockedFixture.rollback.backupCapturedReadOnly = $false
    $blockedFixture.rollback.backupManifestSha256 = ''
    [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $blockedFixture -Depth 20))
    $validPlan = Get-TestPlan
    Assert-Test ($validPlan.ReleaseVersion -ceq '2.2C' -and
        $validPlan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
        $validPlan.Manifest.rollback.backupManifestSha256 -ceq '' -and
        $validPlan.Manifest.exclusivePublishingWindow -ceq 'NOT_CONFIRMED_FOR_THIS_RELEASE' -and
        $validPlan.Manifest.resources.Count -eq 3) `
        'Accept the pinned 2.2C manifest as supported while keeping it blocked'

    [IO.File]::WriteAllText($testManifestPath, $originalManifestText)
    Assert-Test ((Get-TestPlan).Manifest.status -ceq 'PUBLISHED') `
        'Accept the verified published release record without making it deployable'
    $incorrectWriteRecord = $originalManifestText | ConvertFrom-Json
    $incorrectWriteRecord.deployment.writesPerformed = $false
    [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $incorrectWriteRecord -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } 'CANDIDATE_CONSOLE_PHASE_2_2C_SCOPE_INVALID') `
        'Reject a published record that denies its deployment writes'
    $incorrectWriteRecord.status = 'READY_FOR_DEPLOYMENT'
    $incorrectWriteRecord.deployment.writesPerformed = $true
    [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $incorrectWriteRecord -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } 'CANDIDATE_CONSOLE_PHASE_2_2C_SCOPE_INVALID') `
        'Reject a pre-deployment record that already claims writes'

    $unsupportedPath = Join-Path $testDocs 'unsupported.json'
    [IO.File]::WriteAllText($unsupportedPath, '{}')
    Assert-Test (Assert-Throws {
        Get-TestPlan @{ ManifestPath = $unsupportedPath }
    } 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED') `
        'Reject unapproved manifest formats and paths'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.resources[0].webResourceId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
    [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_PIN_INVALID:os_/bso/candidate-console.html') `
        'Reject a resource ID outside the pinned allowlist'

    [IO.File]::WriteAllText($testManifestPath, $originalManifestText)
    $mutatedJs = Join-Path $testRoot 'candidate-console-mutated.js'
    [IO.File]::Copy($sourcePaths['os_/bso/candidate-console.js'], $mutatedJs)
    [IO.File]::AppendAllText($mutatedJs, "`n// synthetic test mutation")
    $mismatchedSourcePaths = @{} + $sourcePaths
    $mismatchedSourcePaths['os_/bso/candidate-console.js'] = $mutatedJs
    Assert-Test (Assert-Throws {
        Get-TestPlan @{ SourcePaths = $mismatchedSourcePaths }
    } 'CANDIDATE_CONSOLE_PHASE_2_2C_SOURCE_HASH_MISMATCH:os_/bso/candidate-console.js') `
        'Reject source bytes that do not match the final SHA-256 pin'

    $manifest = $originalManifestText | ConvertFrom-Json
    $manifest.ancestor.resources[0].sha256 = '0' * 64
    [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $manifest -Depth 20))
    Assert-Test (Assert-Throws { Get-TestPlan } `
        'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_PIN_INVALID:os_/bso/candidate-console.html') `
        'Reject an expected ancestor whose hashes differ from the approved release'

    $approvedHash = 'a' * 64
    $baselineHash = 'b' * 64
    $draftState = @{
        ExpectedCurrentSha256 = $approvedHash
        ExpectedPublishedSha256 = $baselineHash
        ExpectedServedSha256 = $baselineHash
        CurrentSha256 = $approvedHash
        PublishedSha256 = $baselineHash
        ServedSha256 = $baselineHash
        CurrentComponentState = 1
        PublishedComponentState = 0
        CurrentVersion = '15894658'
        PublishedVersion = '15894657'
        CurrentETag = 'W/"15894658"'
        PublishedETag = 'W/"15894657"'
        ExclusiveWindowConfirmed = $true
        BackupVerified = $true
    }
    $matchingDraft = Test-CandidateConsoleReleaseState @draftState
    Assert-Test $matchingDraft.CanContinue `
        'Permit publish-only continuation for the exact expected draft and unchanged published/served baseline'

    $drifted = @{} + $draftState
    $drifted.CurrentSha256 = 'c' * 64
    $driftGate = Test-CandidateConsoleReleaseState @drifted
    Assert-Test (-not $driftGate.CanContinue -and
        $driftGate.Failures -contains 'LIVE_HASH_DRIFT') `
        'Reject unexpected current LIVE drift'

    $unexpectedDraft = @{} + $draftState
    $unexpectedDraft.CurrentVersion = '15894659'
    $unexpectedDraft.CurrentETag = 'W/"15894659"'
    $unexpectedDraftGate = Test-CandidateConsoleReleaseState @unexpectedDraft
    Assert-Test (-not $unexpectedDraftGate.CanContinue -and
        $unexpectedDraftGate.Failures -contains 'DRAFT_STATE_INVALID') `
        'Reject a draft that is not the single expected unpublished successor'

    $missingCoordination = @{} + $draftState
    $missingCoordination.ExclusiveWindowConfirmed = $false
    $missingCoordinationGate = Test-CandidateConsoleReleaseState @missingCoordination
    Assert-Test (-not $missingCoordinationGate.CanContinue -and
        $missingCoordinationGate.Failures -contains 'EXCLUSIVE_COORDINATION_MISSING') `
        'Block continuation without exclusive publisher-window confirmation'

    $badServed = @{} + $draftState
    $badServed.ServedSha256 = 'c' * 64
    $badServedGate = Test-CandidateConsoleReleaseState @badServed
    Assert-Test (-not $badServedGate.CanContinue -and
        $badServedGate.Failures -contains 'LIVE_HASH_DRIFT') `
        'Reject published or served hashes that differ from the expected baseline'

    $badPublished = @{} + $draftState
    $badPublished.PublishedSha256 = 'c' * 64
    $badPublishedGate = Test-CandidateConsoleReleaseState @badPublished
    Assert-Test (-not $badPublishedGate.CanContinue -and
        $badPublishedGate.Failures -contains 'LIVE_HASH_DRIFT') `
        'Reject a published-layer hash that differs from the expected baseline'

    $badBackup = @{} + $draftState
    $badBackup.BackupVerified = $false
    $badBackupGate = Test-CandidateConsoleReleaseState @badBackup
    Assert-Test (-not $badBackupGate.CanContinue -and
        $badBackupGate.Failures -contains 'ROLLBACK_BACKUP_UNVERIFIED') `
        'Block writes when the rollback backup is not verified'

    $deploymentTokens = $null
    $deploymentParseErrors = $null
    $deploymentAst = [System.Management.Automation.Language.Parser]::ParseFile(
        $deploymentPath,
        [ref]$deploymentTokens,
        [ref]$deploymentParseErrors
    )
    if ($deploymentParseErrors) { throw 'Deployment helper PowerShell syntax is invalid.' }
    $windowAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Get-Phase22BWindowCheck'
    }, $true)
    $evidenceAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Get-Phase22BWindowEvidence'
    }, $true)
    $requestAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Invoke-DataverseRequest'
    }, $true)
    $backupAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22BRecoveryBackup'
    }, $true)
    $publishXmlAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'New-CandidateConsolePublishParameterXml'
    }, $true)
    $sourceBaselineAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22CSourceBaseline'
    }, $true)
    $reconciliationAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22CReconciliationState'
    }, $true)
    $publishableDraftAst = $deploymentAst.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22BPublishableDraft'
    }, $true)
    if ($null -eq $windowAst -or $null -eq $evidenceAst -or $null -eq $requestAst -or
        $null -eq $backupAst -or $null -eq $publishXmlAst -or $null -eq $sourceBaselineAst -or
        $null -eq $reconciliationAst -or $null -eq $publishableDraftAst) {
        throw 'Deployment helper gates are missing.'
    }
    . ([scriptblock]::Create($sourceBaselineAst.Extent.Text))
    . ([scriptblock]::Create($publishableDraftAst.Extent.Text))
    . ([scriptblock]::Create($reconciliationAst.Extent.Text))
    $baselineState = [pscustomobject]@{
        CurrentSha256 = 'a' * 64
        PublishedSha256 = 'a' * 64
        EffectiveSha256 = 'a' * 64
        PublishedMatchesCurrent = $true
        CurrentComponentState = 0
        PublishedComponentState = 0
        CurrentVersionNumber = '15894657'
        PublishedVersionNumber = '15894657'
        CurrentWebResourceIdUnique = '41ea448b-cfa1-44c9-af1a-319409b45972'
        PublishedWebResourceIdUnique = '41ea448b-cfa1-44c9-af1a-319409b45972'
        CurrentETag = 'W/"15894657"'
        PublishedETag = 'W/"15894657"'
    }
    Assert-Test (Test-Phase22CSourceBaseline -State $baselineState `
        -ExpectedSha256 ('a' * 64) -ExpectedVersion '15894657') `
        'Accept the exact published Phase 2.2B baseline for Phase 2.2C read-only capture'
    foreach ($mutation in @(
        @{ Property = 'CurrentSha256'; Value = ('b' * 64) },
        @{ Property = 'EffectiveSha256'; Value = ('b' * 64) },
        @{ Property = 'CurrentComponentState'; Value = 1 },
        @{ Property = 'CurrentVersionNumber'; Value = '15894658' },
        @{ Property = 'CurrentWebResourceIdUnique'; Value = '00000000-0000-0000-0000-000000000001' },
        @{ Property = 'CurrentETag'; Value = 'W/"15894658"' }
    )) {
        $modified = $baselineState.PSObject.Copy()
        $modified.($mutation.Property) = $mutation.Value
        Assert-Test (-not (Test-Phase22CSourceBaseline -State $modified `
            -ExpectedSha256 ('a' * 64) -ExpectedVersion '15894657')) `
            "Reject baseline drift in $($mutation.Property)"
    }
    $resumeState = $baselineState.PSObject.Copy()
    $resumeState.CurrentSha256 = 'b' * 64
    $resumeState.CurrentComponentState = 1
    $resumeState.CurrentVersionNumber = '15894658'
    $resumeState.CurrentETag = 'W/"15894658"'
    $resumeState.PublishedMatchesCurrent = $false
    Assert-Test ((Test-Phase22CReconciliationState -State $resumeState `
        -SourceSha256 ('b' * 64) -BaselineSha256 ('a' * 64) `
        -BaselineVersion '15894657' -PublishOnly) -and
        -not (Test-Phase22CReconciliationState -State $resumeState `
            -SourceSha256 ('b' * 64) -BaselineSha256 ('a' * 64) `
            -BaselineVersion '15894657')) `
        'Accept a matching draft only for the publish-only continuation'
    Assert-Test (-not (Test-Phase22CReconciliationState -State $resumeState `
        -SourceSha256 ('b' * 64) -BaselineSha256 ('a' * 64) `
        -BaselineVersion '15894656' -PublishOnly)) `
        'Reject publish-only continuation when the published ancestor version drifts'
    $resumeState.CurrentSha256 = 'c' * 64
    Assert-Test (-not (Test-Phase22CReconciliationState -State $resumeState `
        -SourceSha256 ('b' * 64) -BaselineSha256 ('a' * 64) `
        -BaselineVersion '15894657' -PublishOnly)) `
        'Reject an unexpected draft during publish-only reconciliation'
    $deploymentSource = Get-Content -LiteralPath $deploymentPath -Raw
    $manifestModuleLoadIndex = $deploymentSource.IndexOf(
        "Import-Module (Join-Path `$PSScriptRoot 'CandidateConsoleReleaseManifest.psm1') -Force"
    )
    $versionedManifestBranchIndex = $deploymentSource.IndexOf(
        'if (-not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath) -or'
    )
    $phase22CPlanIndex = $deploymentSource.IndexOf(
        'Get-CandidateConsolePhase22CReleasePlan'
    )
    $releasePublishHelperIndex = $deploymentSource.IndexOf(
        'New-CandidateConsoleReleasePublishXml -WebResourceIds'
    )
    Assert-Test ($manifestModuleLoadIndex -gt $versionedManifestBranchIndex -and
        $manifestModuleLoadIndex -lt $phase22CPlanIndex -and
        $manifestModuleLoadIndex -lt $releasePublishHelperIndex) `
        'Load versioned release helpers before Phase 2.2B/2.2C validation and scoped publication'

    . ([scriptblock]::Create($windowAst.Extent.Text))
    . ([scriptblock]::Create($evidenceAst.Extent.Text))
    . ([scriptblock]::Create($backupAst.Extent.Text))
    . ([scriptblock]::Create($publishXmlAst.Extent.Text))
    $windowNow = [DateTimeOffset]::UtcNow
    $staleObserved = $windowNow.AddMinutes(-16)
    $staleEvidence = [pscustomobject]@{
        timeZone = 'Asia/Ho_Chi_Minh'
        exclusivePublisherCoordination = 'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'
        coordinationEvidence = 'OWNER_CONFIRMATION_IN_DEPLOYMENT_REQUEST'
        coordinationReceiptTimestampLocal = $staleObserved.ToOffset(
            [TimeSpan]::FromHours(7)
        ).ToString("yyyy-MM-dd'T'HH:mm:ss.fffzzz")
        coordinationObservedAtUtc = $staleObserved.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'")
        start = $windowNow.AddHours(-1).ToOffset([TimeSpan]::FromHours(7)).ToString('o')
        end = $windowNow.AddHours(1).ToOffset([TimeSpan]::FromHours(7)).ToString('o')
    }
    Assert-Test (Assert-Throws {
        Get-Phase22BWindowCheck -Window $staleEvidence `
            -PublishingWindow 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
    } 'CANDIDATE_CONSOLE_PHASE_2_2B_COORDINATION_ATTESTATION_STALE') `
        'Reject a coordination attestation older than the 15-minute freshness limit'

    $oldCulture = [Globalization.CultureInfo]::CurrentCulture
    try {
        foreach ($cultureName in @('en-US', 'vi-VN')) {
            [Globalization.CultureInfo]::CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($cultureName)
            $now = [DateTimeOffset]::UtcNow
            $observed = $now.AddMinutes(-1)
            $localText = $observed.ToOffset([TimeSpan]::FromHours(7)).ToString('o', [Globalization.CultureInfo]::InvariantCulture)
            $utcText = $observed.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'", [Globalization.CultureInfo]::InvariantCulture)
            $fixture = $originalManifestText | ConvertFrom-Json
            $fixture.calendarAuthorizationWindow.start = $now.AddHours(-1).ToOffset([TimeSpan]::FromHours(7)).ToString('o')
            $fixture.calendarAuthorizationWindow.end = $now.AddHours(1).ToOffset([TimeSpan]::FromHours(7)).ToString('o')
            $fixture.publisherCoordinationAttestation = [pscustomobject]@{
                status = 'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'
                source = 'OWNER_CONFIRMATION_IN_DEPLOYMENT_REQUEST'
                receivedAtLocal = $localText
                receivedAtUtc = $utcText
            }
            $fixtureJson = ConvertTo-Json $fixture -Depth 20
            [IO.File]::WriteAllText($testManifestPath, $fixtureJson)
            $plan = Get-TestPlan
            $planJson = ConvertTo-Json $plan.Manifest -Depth 20
            $evidence = Get-Phase22BWindowEvidence -ManifestJson $planJson
            Assert-Test ($evidence.coordinationReceiptTimestampLocal -ceq $localText -and
                $evidence.coordinationObservedAtUtc -ceq $utcText -and
                $evidence.start -ceq $fixture.calendarAuthorizationWindow.start -and
                $evidence.end -ceq $fixture.calendarAuthorizationWindow.end -and
                $evidence.coordinationEvidence -ceq $fixture.publisherCoordinationAttestation.source -and
                $null -ne (Get-Phase22BWindowCheck -Window $evidence `
                    -PublishingWindow $plan.Manifest.exclusivePublishingWindow)) `
                "Preserve offsets and accept fresh attestation through manifest/plan JSON under $cultureName"

            $expired = $now.AddMinutes(-16)
            $fixture.publisherCoordinationAttestation.receivedAtLocal = $expired.ToOffset([TimeSpan]::FromHours(7)).ToString('o')
            $fixture.publisherCoordinationAttestation.receivedAtUtc = $expired.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'")
            [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $fixture -Depth 20))
            $expiredPlan = Get-TestPlan
            $expiredEvidence = Get-Phase22BWindowEvidence -ManifestJson (ConvertTo-Json $expiredPlan.Manifest -Depth 20)
            Assert-Test (Assert-Throws {
                Get-Phase22BWindowCheck -Window $expiredEvidence -PublishingWindow $expiredPlan.Manifest.exclusivePublishingWindow
            } 'CANDIDATE_CONSOLE_PHASE_2_2B_COORDINATION_ATTESTATION_STALE') `
                "Reject expired attestation through manifest/plan JSON under $cultureName"
            $fixture.publisherCoordinationAttestation.receivedAtLocal = $localText
            $fixture.publisherCoordinationAttestation.receivedAtUtc = $utcText

            $invalidEvidence = $evidence.PSObject.Copy()
            $invalidEvidence.coordinationReceiptTimestampLocal = 'not-a-timestamp'
            Assert-Test (Assert-Throws {
                Get-Phase22BWindowCheck -Window $invalidEvidence -PublishingWindow $plan.Manifest.exclusivePublishingWindow
            } 'CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID') "Reject malformed timestamp under $cultureName"
            $invalidEvidence.coordinationReceiptTimestampLocal = $localText -replace '\+07:00$', ''
            Assert-Test (Assert-Throws {
                Get-Phase22BWindowCheck -Window $invalidEvidence -PublishingWindow $plan.Manifest.exclusivePublishingWindow
            } 'CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID') "Reject offset-less timestamp under $cultureName"
            $invalidEvidence.coordinationReceiptTimestampLocal = '11/30/2026 20:07:17 +07:00'
            Assert-Test (Assert-Throws {
                Get-Phase22BWindowCheck -Window $invalidEvidence -PublishingWindow $plan.Manifest.exclusivePublishingWindow
            } 'CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID') "Reject non-ISO timestamp under $cultureName"
            $future = $now.AddMinutes(2)
            $invalidEvidence.coordinationReceiptTimestampLocal = $future.ToOffset([TimeSpan]::FromHours(7)).ToString('o')
            $invalidEvidence.coordinationObservedAtUtc = $future.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'")
            Assert-Test (Assert-Throws {
                Get-Phase22BWindowCheck -Window $invalidEvidence -PublishingWindow $plan.Manifest.exclusivePublishingWindow
            } 'CANDIDATE_CONSOLE_PHASE_2_2B_EXCLUSIVE_WINDOW_INACTIVE') "Reject future attestation under $cultureName"
            $invalidEvidence.coordinationReceiptTimestampLocal = $localText
            Assert-Test (Assert-Throws {
                Get-Phase22BWindowCheck -Window $invalidEvidence -PublishingWindow $plan.Manifest.exclusivePublishingWindow
            } 'CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID') "Reject mismatched attestation instants under $cultureName"

            $duplicateJson = $fixtureJson.Replace('"receivedAtUtc":', '"receivedAtUtc": "duplicate", "receivedAtUtc":')
            [IO.File]::WriteAllText($testManifestPath, $duplicateJson)
            Assert-Test (Assert-Throws { Get-TestPlan } `
                'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID') `
                "Reject duplicate coordination field under $cultureName"
            $duplicateCalendar = $fixtureJson.Replace('"calendarAuthorizationWindow":', '"calendarAuthorizationWindow": {}, "calendarAuthorizationWindow":')
            [IO.File]::WriteAllText($testManifestPath, $duplicateCalendar)
            Assert-Test (Assert-Throws { Get-TestPlan } `
                'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID') `
                "Reject duplicate coordination window under $cultureName"
            $fixture.publisherCoordinationAttestation.PSObject.Properties.Remove('source')
            [IO.File]::WriteAllText($testManifestPath, (ConvertTo-Json $fixture -Depth 20))
            Assert-Test (Assert-Throws { Get-TestPlan } `
                'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID') `
                "Reject missing coordination field under $cultureName"
        }
    } finally {
        [Globalization.CultureInfo]::CurrentCulture = $oldCulture
        [IO.File]::WriteAllText($testManifestPath, $originalManifestText)
    }

    $script:AccessToken = 'synthetic-test-token'
    $script:ApiRoot = 'https://org14938ec2.crm4.dynamics.com/api/data/v9.2/'
    $script:Counts = @{ GET = 0; POST = 0; PATCH = 0; SERVED_GET = 0 }
    $script:target = @{ OrganizationUrl = 'https://org14938ec2.crm4.dynamics.com' }
    $script:mockStatusCode = 412
    function Invoke-WebRequest {
        [CmdletBinding()]
        param(
            [Uri]$Uri,
            [string]$Method,
            [hashtable]$Headers,
            [int]$MaximumRetryCount,
            [int]$MaximumRedirection,
            [int]$TimeoutSec,
            [bool]$SkipHttpErrorCheck,
            [string]$Body,
            [string]$ContentType
        )
        $script:capturedRequest = $PSBoundParameters
        [pscustomobject]@{ StatusCode = $script:mockStatusCode; Content = '' }
    }
    . ([scriptblock]::Create($requestAst.Extent.Text))
    $conditionalPatch = Invoke-DataverseRequest -Method PATCH `
        -Path 'webresourceset(d83e5079-ced1-f111-a05a-7c1e52376817)' `
        -ETag 'W/"15894658"' -Body @{ content = 'synthetic' }
    Assert-Test ($conditionalPatch.StatusCode -eq 412 -and
        $script:capturedRequest.Headers['If-Match'] -ceq 'W/"15894658"' -and
        $script:capturedRequest.MaximumRetryCount -eq 0 -and
        $script:Counts.PATCH -eq 1) `
        'Preserve conditional PATCH ETags and surface a failed precondition without retry'

    $script:mockStatusCode = 500
    $publishFailure = Invoke-DataverseRequest -Method POST -Path 'PublishXml' `
        -Body @{ ParameterXml = '<importexportxml />' }
    Assert-Test ($publishFailure.StatusCode -eq 500 -and
        $script:capturedRequest.MaximumRetryCount -eq 0 -and
        (Get-Content -LiteralPath $deploymentPath -Raw).Contains(
            'Scoped srapp/webresource PublishXml failed or is uncertain; stop without retry.'
        )) `
        'Surface PublishXml failures and prohibit automatic retry'

    $expectedIds = @(
        'd83e5079-ced1-f111-a05a-7c1e52376817',
        'dbf3efa7-ced1-f111-a05a-002248a1ba20',
        '564803aa-ced1-f111-a05c-70a8a581cbfa'
    )
    $scopedXml = New-CandidateConsoleReleasePublishXml -WebResourceIds $expectedIds
    Assert-Test ($scopedXml -ceq (
        '<importexportxml><webresources>' +
        '<webresource>d83e5079-ced1-f111-a05a-7c1e52376817</webresource>' +
        '<webresource>dbf3efa7-ced1-f111-a05a-002248a1ba20</webresource>' +
        '<webresource>564803aa-ced1-f111-a05c-70a8a581cbfa</webresource>' +
        '</webresources></importexportxml>'
    ) -and (Assert-Throws {
        New-CandidateConsoleReleasePublishXml -WebResourceIds @(
            $expectedIds[0], $expectedIds[1], 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
        )
    } 'CANDIDATE_CONSOLE_RELEASE_PUBLISH_SCOPE_INVALID')) `
        'Publish only the exact three authorized WebResource IDs'
    Assert-Test ((New-CandidateConsoleReleasePublishXml -WebResourceIds @(
        $expectedIds[1], $expectedIds[0], $expectedIds[2]
    )) -ceq $scopedXml) `
        'Generate the same exact scope when validated resource names use a different order'

    $backupOutputPath = Join-Path $testRoot 'fresh-recovery-backup'
    $syntheticResources = [System.Collections.Generic.List[object]]::new()
    $syntheticReleaseResources = @{}
    $syntheticUniqueIds = @(
        '11111111-2222-3333-4444-555555555551',
        '11111111-2222-3333-4444-555555555552',
        '11111111-2222-3333-4444-555555555553'
    )
    $syntheticUniqueIndex = 0
    foreach ($resourceName in @(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    )) {
        $content = [Text.Encoding]::UTF8.GetBytes("synthetic rollback bytes for $resourceName")
        $hash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData($content)
        ).ToLowerInvariant()
        $resourceId = [string]$resourceIdentities[$resourceName].WebResourceId
        $syntheticReleaseResources[$resourceName] = @{ previousSha256 = $hash }
        $syntheticResources.Add([pscustomobject]@{
            Name = $resourceName
            WebResourceId = $resourceId
            PublishedWebResourceIdUnique = $syntheticUniqueIds[$syntheticUniqueIndex]
            CurrentSha256 = $hash
            PublishedSha256 = $hash
            EffectiveSha256 = $hash
            PublishedMatchesCurrent = $true
            CurrentComponentState = 0
            PublishedComponentState = 0
            CurrentVersionNumber = '15894657'
            PublishedVersionNumber = '15894657'
            CurrentETag = 'W/"15894657"'
            PublishedETag = 'W/"15894657"'
            CurrentContentBase64 = [Convert]::ToBase64String($content)
            PublishedContentBase64 = [Convert]::ToBase64String($content)
        })
        $syntheticUniqueIndex++
    }
    $syntheticSnapshot = [pscustomobject]@{
        CapturePurpose = 'Read-only Phase 2.2C LIVE rollback capture to Phase 2.2B published baseline'
        Environment = 'VN LMV IT'
        AppUniqueName = 'srapp'
        SolutionUniqueName = 'os_sr_bso_rs_support'
        CapturedOnUtc = [DateTimeOffset]::UtcNow.ToString('o')
        NoProductionWrites = $true
        Resources = @($syntheticResources)
    }
    $backupResult = New-CandidateConsoleRecoveryBackupPackage `
        -Snapshot $syntheticSnapshot `
        -OutputDirectoryPath $backupOutputPath `
        -ExpectedCapturePurpose $syntheticSnapshot.CapturePurpose `
        -ExpectedEnvironment 'VN LMV IT' `
        -ExpectedApp 'srapp' `
        -ExpectedSolution 'os_sr_bso_rs_support' `
        -ResourceIdentities $resourceIdentities `
        -ReleaseResources $syntheticReleaseResources `
        -ResourceNames @(
            'os_/bso/candidate-console.html',
            'os_/bso/candidate-console.css',
            'os_/bso/candidate-console.js'
        ) `
        -RepositoryRoot $root
    $backupHash = (Get-FileHash -LiteralPath $backupResult.ManifestPath -Algorithm SHA256).
        Hash.ToLowerInvariant()
    $backupValidation = Test-Phase22BRecoveryBackup `
        -ManifestPath $backupResult.ManifestPath `
        -ExpectedEnvironment 'VN LMV IT' `
        -ExpectedApp 'srapp' `
        -ExpectedSolution 'os_sr_bso_rs_support' `
        -ExpectedManifestSha256 $backupHash `
        -ExpectedCapturePurpose $syntheticSnapshot.CapturePurpose `
        -ResourceIdentities $resourceIdentities `
        -ReleaseResources $syntheticReleaseResources `
        -ResourceNames @(
            'os_/bso/candidate-console.html',
            'os_/bso/candidate-console.css',
            'os_/bso/candidate-console.js'
        ) `
        -RepositoryRoot $root `
        -AllowPublishedLayerUniqueIdDifference
    $generatedBackup = Get-Content -LiteralPath $backupResult.ManifestPath -Raw | ConvertFrom-Json
    Assert-Test ($backupResult.BackupBytesVerified -and
        $backupValidation.BackupBytesVerified -and
        $backupValidation.ResourceCount -eq 3 -and
        @($generatedBackup.Resources | Where-Object {
            $_.CurrentETag -cne 'W/"15894657"' -or
            $_.PublishedETag -cne 'W/"15894657"' -or
            $_.ServedSha256 -cne $_.PublishedSha256
        }).Count -eq 0) `
        'Create a new external read-only recovery package that the deployer independently validates'
    $sortedBackupValidation = Test-Phase22BRecoveryBackup `
        -ManifestPath $backupResult.ManifestPath `
        -ExpectedEnvironment 'VN LMV IT' `
        -ExpectedApp 'srapp' `
        -ExpectedSolution 'os_sr_bso_rs_support' `
        -ExpectedManifestSha256 $backupHash `
        -ExpectedCapturePurpose $syntheticSnapshot.CapturePurpose `
        -ResourceIdentities $resourceIdentities `
        -ReleaseResources $syntheticReleaseResources `
        -ResourceNames @(
            'os_/bso/candidate-console.css',
            'os_/bso/candidate-console.html',
            'os_/bso/candidate-console.js'
        ) `
        -RepositoryRoot $root `
        -AllowPublishedLayerUniqueIdDifference
    Assert-Test $sortedBackupValidation.BackupBytesVerified `
        'Validate the backup with the normalized Phase 2.2C resource order'

    $invalidEtagResources = @($syntheticResources | ForEach-Object { $_.PSObject.Copy() })
    $invalidEtagResources[0].CurrentETag = 'W/"15894658"'
    $invalidEtagSnapshot = $syntheticSnapshot.PSObject.Copy()
    $invalidEtagSnapshot.Resources = $invalidEtagResources
    Assert-Test (Assert-Throws {
        New-CandidateConsoleRecoveryBackupPackage `
            -Snapshot $invalidEtagSnapshot `
            -OutputDirectoryPath (Join-Path $testRoot 'invalid-etag-backup') `
            -ExpectedCapturePurpose $syntheticSnapshot.CapturePurpose `
            -ExpectedEnvironment 'VN LMV IT' `
            -ExpectedApp 'srapp' `
            -ExpectedSolution 'os_sr_bso_rs_support' `
            -ResourceIdentities $resourceIdentities `
            -ReleaseResources $syntheticReleaseResources `
            -ResourceNames @(
                'os_/bso/candidate-console.html',
                'os_/bso/candidate-console.css',
                'os_/bso/candidate-console.js'
            ) `
            -RepositoryRoot $root
    } 'CANDIDATE_CONSOLE_RECOVERY_BACKUP_RESOURCE_BASELINE_MISMATCH:os_/bso/candidate-console.html') `
        'Reject a recovery snapshot with an ETag inconsistent with its version'

    $duplicateLayerIdResources = @(
        $syntheticResources | ForEach-Object {
            $copy = [pscustomobject]@{}
            foreach ($property in $_.PSObject.Properties) {
                $copy | Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value
            }
            $copy
        }
    )
    $duplicateLayerIdResources[1].PublishedWebResourceIdUnique =
        $duplicateLayerIdResources[0].PublishedWebResourceIdUnique
    $duplicateLayerIdSnapshot = [pscustomobject]@{
        CapturePurpose = $syntheticSnapshot.CapturePurpose
        Environment = $syntheticSnapshot.Environment
        AppUniqueName = $syntheticSnapshot.AppUniqueName
        SolutionUniqueName = $syntheticSnapshot.SolutionUniqueName
        CapturedOnUtc = $syntheticSnapshot.CapturedOnUtc
        NoProductionWrites = $true
        Resources = $duplicateLayerIdResources
    }
    Assert-Test (Assert-Throws {
        New-CandidateConsoleRecoveryBackupPackage `
            -Snapshot $duplicateLayerIdSnapshot `
            -OutputDirectoryPath (Join-Path $testRoot 'duplicate-layer-id-backup') `
            -ExpectedCapturePurpose $syntheticSnapshot.CapturePurpose `
            -ExpectedEnvironment 'VN LMV IT' `
            -ExpectedApp 'srapp' `
            -ExpectedSolution 'os_sr_bso_rs_support' `
            -ResourceIdentities $resourceIdentities `
            -ReleaseResources $syntheticReleaseResources `
            -ResourceNames @(
                'os_/bso/candidate-console.html',
                'os_/bso/candidate-console.css',
                'os_/bso/candidate-console.js'
            ) `
            -RepositoryRoot $root
    } 'CANDIDATE_CONSOLE_RECOVERY_BACKUP_RESOURCE_BASELINE_MISMATCH:os_/bso/candidate-console.css') `
        'Reject a recovery snapshot that reuses a layer-level WebResource ID'

    $deploymentText = Get-Content -LiteralPath $deploymentPath -Raw
    $resumeStart = $deploymentText.IndexOf('if ($ResumePhase22BPublishOnly) {', $deploymentText.IndexOf('if (-not $Apply -and -not $Continue)'))
    $resumeEnd = $deploymentText.IndexOf('if ($PublishOnly) {', $resumeStart)
    $resumeBlock = if ($resumeStart -ge 0 -and $resumeEnd -gt $resumeStart) {
        $deploymentText.Substring($resumeStart, $resumeEnd - $resumeStart)
    } else { '' }
    Assert-Test ($resumeBlock -and
        $resumeBlock.IndexOf('Test-Phase22BRecoveryBackup') -lt
            $resumeBlock.IndexOf("Invoke-DataverseRequest -Method POST -Path 'PublishXml'") -and
        $resumeBlock.IndexOf('Get-Phase22BWindowCheck') -lt
            $resumeBlock.IndexOf("Invoke-DataverseRequest -Method POST -Path 'PublishXml'") -and
        $resumeBlock.Contains('$script:Counts.PATCH -ne 0') -and
        -not $resumeBlock.Contains('-Method PATCH')) `
        'Dispatch no PATCH or PublishXml until preflight, backup, draft, ETag, and coordination gates pass'
} finally {
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}

Write-Output "Candidate Console release manifest tests passed: $passed"
