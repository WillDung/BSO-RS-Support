[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$StagePath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$profilePath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
Import-Module (Join-Path $root 'scripts\CandidateConsoleReleaseManifest.psm1') -Force

$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
Assert-CandidateConsolePr60SourcePins -Manifest $profile
$stage = Test-CandidateConsolePr60Stage -StagePath $StagePath -StageManifest $profile.stage
$profileHash = (Get-FileHash -LiteralPath $profilePath -Algorithm SHA256).Hash.ToLowerInvariant()
$passed = 0
function Assert-Test {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}
function Assert-Throws {
    param([scriptblock]$Action, [string]$ExpectedMessage)
    try { & $Action; return $false }
    catch { return $_.Exception.Message -ceq $ExpectedMessage }
}
function Get-TestHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}
function New-SignedTestEvidence {
    param(
        [Parameter(Mandatory)][object]$Document,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate
    )
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $Document -Depth 20 -Compress)
    )
    [IO.File]::WriteAllBytes($Path, $bytes)
    $cms = [Security.Cryptography.Pkcs.SignedCms]::new(
        [Security.Cryptography.Pkcs.ContentInfo]::new($bytes),
        $true
    )
    $cms.ComputeSignature([Security.Cryptography.Pkcs.CmsSigner]::new($Certificate))
    [IO.File]::WriteAllBytes("$Path.p7s", $cms.Encode())
    return Get-TestHash $bytes
}

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) "bso-rs-pr60-cancel-fix-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($tempRoot)
try {
    $target = [ordered]@{
        environmentName = [string]$profile.environmentName
        environmentId = '00000000-0000-0000-0000-000000000001'
        organizationUrl = 'https://synthetic.invalid'
        organizationId = '00000000-0000-0000-0000-000000000002'
        appUniqueName = [string]$profile.appUniqueName
        solutionUniqueName = [string]$profile.solutionUniqueName
    }
    $resourceIds = @{
        'os_/bso/candidate-console.html' = @{ WebResourceId = '10000000-0000-0000-0000-000000000001'; WebResourceIdUnique = '10000000-0000-0000-0000-000000000011' }
        'os_/bso/candidate-console.css' = @{ WebResourceId = '10000000-0000-0000-0000-000000000002'; WebResourceIdUnique = '10000000-0000-0000-0000-000000000012' }
        'os_/bso/candidate-console.js' = @{ WebResourceId = '10000000-0000-0000-0000-000000000003'; WebResourceIdUnique = '10000000-0000-0000-0000-000000000013' }
    }
    $profileBytes = [IO.File]::ReadAllBytes($profilePath)
    $stageInventory = Get-Content -LiteralPath (Join-Path $StagePath 'inventory.json') -Raw |
        ConvertFrom-Json
    $baselineRows = [System.Collections.Generic.List[object]]::new()
    foreach ($name in @(
        'os_/bso/candidate-console-availability.js',
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.js'
    )) {
        $stageName = $name.Split('/')[-1]
        $stagePin = @($profile.stage.resources | Where-Object { $_.path -ceq $stageName })[0]
        $historical = @($profile.baseline.resources | Where-Object { $_.name -ceq $name })
        $id = if ($resourceIds.ContainsKey($name)) {
            $resourceIds[$name]
        } else {
            $index = $baselineRows.Count + 20
            @{
                WebResourceId = "20000000-0000-0000-0000-$('{0:D12}' -f $index)"
                WebResourceIdUnique = "20000000-0000-0000-0001-$('{0:D12}' -f $index)"
            }
        }
        $hash = if ($historical.Count -eq 1) {
            [string]$historical[0].sha256
        } elseif ($name -ceq 'os_/bso/candidate-console-environment.js') {
            'c' * 64
        } else {
            [string]$stagePin.sha256
        }
        $row = [ordered]@{
            name = $name
            webResourceId = $id.WebResourceId
            webResourceIdUnique = $id.WebResourceIdUnique
            currentSha256 = $hash
            publishedSha256 = $hash
            servedSha256 = $hash
            currentVersionNumber = if ($historical.Count -eq 1) { [string]$historical[0].publishedVersion } else { '200' }
            publishedVersionNumber = if ($historical.Count -eq 1) { [string]$historical[0].publishedVersion } else { '200' }
            currentComponentState = 0
            publishedComponentState = 0
            solutionMembershipCount = 1
        }
        if ($name -ceq 'os_/bso/candidate-console-environment.js') {
            $row.configuration = [ordered]@{
                mode = 'TEST'
                environmentId = $target.environmentId
                organizationId = $target.organizationId
                organizationUrl = $target.organizationUrl
                candidateCoreEnabled = $true
                syntheticDataOnly = $true
                normalModeEnabled = $false
                devDirectWriteFallbackEnabled = $false
                diagnosticsMode = 'OFF'
            }
        }
        $baselineRows.Add([pscustomobject]$row)
    }
    $baselineDocument = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
        sourceProfileSha256 = $profileHash
        stageInventorySha256 = $stage.InventorySha256
        cacheSemantics = 'QUERY_STRING_IS_CACHE_BUSTER_RESOURCE_NAME_IS_AUTHORITATIVE'
        target = $target
        resources = @($baselineRows)
    }
    $certificateRequest = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
        'CN=PR60 cancel-fix synthetic test signer',
        [Security.Cryptography.RSA]::Create(2048),
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1
    )
    $certificate = $certificateRequest.CreateSelfSigned(
        [datetimeoffset]::UtcNow.AddMinutes(-1),
        [datetimeoffset]::UtcNow.AddHours(1)
    )
    $baselinePath = Join-Path $tempRoot 'installed-baseline.json'
    $baselineHash = New-SignedTestEvidence -Document $baselineDocument `
        -Path $baselinePath -Certificate $certificate
    $plan = Get-CandidateConsolePr60ReleasePlan `
        -ManifestPath $profilePath `
        -RepositoryRoot $root `
        -StagePath $StagePath `
        -ResourceIdentities $resourceIds `
        -TargetEnvironmentName $target.environmentName `
        -TargetAppUniqueName $target.appUniqueName `
        -TargetSolutionUniqueName $target.solutionUniqueName `
        -TargetEnvironmentId $target.environmentId `
        -TargetOrganizationUrl $target.organizationUrl `
        -TargetOrganizationId $target.organizationId `
        -InstalledBaselinePath $baselinePath `
        -InstalledBaselineSignaturePath "$baselinePath.p7s" `
        -TrustedSignerThumbprint $certificate.Thumbprint
    Assert-Test ($plan.Resources.Count -eq 3 -and $plan.Dependencies.Count -eq 3 -and
        $plan.StageInventorySha256 -ceq $profile.stage.inventorySha256) `
        'Qualify pinned stage, target identity, dependencies, and three write resources'
    Assert-Test ($plan.InstalledBaseline.resources | Where-Object {
        $_.name -ceq 'os_/bso/candidate-console-environment.js'
    } | ForEach-Object {
        $_.currentSha256 -cne $plan.Dependencies['os_/bso/candidate-console-environment.js'].StageSha256
    }) 'Keep configured installed environment separate from the unconfigured stage template'
    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath $profilePath -RepositoryRoot $root -StagePath $StagePath `
            -ResourceIdentities $resourceIds `
            -TargetEnvironmentName $target.environmentName `
            -TargetAppUniqueName $target.appUniqueName `
            -TargetSolutionUniqueName $target.solutionUniqueName `
            -TargetEnvironmentId $target.environmentId `
            -TargetOrganizationUrl $target.organizationUrl `
            -TargetOrganizationId $target.organizationId `
            -InstalledBaselinePath $baselinePath `
            -InstalledBaselineSignaturePath "$baselinePath.p7s" `
            -TrustedSignerThumbprint ('A' * 40)
    } 'CANDIDATE_CONSOLE_PR60_SIGNED_EVIDENCE_INVALID') 'Reject an untrusted signer'
    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath $profilePath -RepositoryRoot $root -StagePath $StagePath `
            -ResourceIdentities $resourceIds `
            -TargetEnvironmentName $target.environmentName `
            -TargetAppUniqueName $target.appUniqueName `
            -TargetSolutionUniqueName $target.solutionUniqueName `
            -TargetEnvironmentId '00000000-0000-0000-0000-000000000003' `
            -TargetOrganizationUrl $target.organizationUrl `
            -TargetOrganizationId $target.organizationId `
            -InstalledBaselinePath $baselinePath `
            -InstalledBaselineSignaturePath "$baselinePath.p7s" `
            -TrustedSignerThumbprint $certificate.Thumbprint
    } 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH') 'Reject mismatched target identity'

    $validDraft = Test-CandidateConsoleReleaseState `
        -ExpectedCurrentSha256 ('a' * 64) -ExpectedPublishedSha256 ('b' * 64) `
        -ExpectedServedSha256 ('b' * 64) -CurrentSha256 ('a' * 64) `
        -PublishedSha256 ('b' * 64) -ServedSha256 ('b' * 64) `
        -CurrentComponentState 1 -PublishedComponentState 0 `
        -CurrentVersion '201' -PublishedVersion '200' `
        -CurrentETag 'W/"201"' -PublishedETag 'W/"200"' `
        -ExclusiveWindowConfirmed $true -BackupVerified $true
    $staleEtag = Test-CandidateConsoleReleaseState `
        -ExpectedCurrentSha256 ('a' * 64) -ExpectedPublishedSha256 ('b' * 64) `
        -ExpectedServedSha256 ('b' * 64) -CurrentSha256 ('a' * 64) `
        -PublishedSha256 ('b' * 64) -ServedSha256 ('b' * 64) `
        -CurrentComponentState 1 -PublishedComponentState 0 `
        -CurrentVersion '201' -PublishedVersion '200' `
        -CurrentETag 'W/"200"' -PublishedETag 'W/"200"' `
        -ExclusiveWindowConfirmed $true -BackupVerified $true
    Assert-Test ($validDraft.CanContinue -and -not $staleEtag.CanContinue -and
        $staleEtag.Failures -contains 'ETAG_VERSION_MISMATCH') `
        'Require fresh ETags before allowing a release-state transition'

    $rollbackIds = @{
        'os_/bso/candidate-console.html' = @{ WebResourceId = 'd83e5079-ced1-f111-a05a-7c1e52376817'; WebResourceIdUnique = '30000000-0000-0000-0000-000000000001' }
        'os_/bso/candidate-console.css' = @{ WebResourceId = 'dbf3efa7-ced1-f111-a05a-002248a1ba20'; WebResourceIdUnique = '30000000-0000-0000-0000-000000000002' }
        'os_/bso/candidate-console.js' = @{ WebResourceId = '564803aa-ced1-f111-a05c-70a8a581cbfa'; WebResourceIdUnique = '30000000-0000-0000-0000-000000000003' }
    }
    $rollbackResources = @{}
    $rollbackRows = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $rollbackIds.Keys) {
        $content = [Text.UTF8Encoding]::new($false).GetBytes("synthetic rollback: $name")
        $hash = Get-TestHash $content
        $rollbackResources[$name] = [pscustomobject]@{ previousSha256 = $hash }
        $id = $rollbackIds[$name]
        $rollbackRows.Add([pscustomobject]@{
            Name = $name
            WebResourceId = $id.WebResourceId
            PublishedWebResourceIdUnique = $id.WebResourceIdUnique
            CurrentSha256 = $hash
            PublishedSha256 = $hash
            EffectiveSha256 = $hash
            CurrentVersionNumber = '200'
            PublishedVersionNumber = '200'
            CurrentETag = 'W/"200"'
            PublishedETag = 'W/"200"'
            CurrentComponentState = 0
            PublishedComponentState = 0
            PublishedMatchesCurrent = $true
            CurrentContentBase64 = [Convert]::ToBase64String($content)
            PublishedContentBase64 = [Convert]::ToBase64String($content)
        })
    }
    $rollbackPurpose = 'Synthetic PR60 rollback test; no target data'
    $snapshot = [pscustomobject]@{
        NoProductionWrites = $true
        CapturePurpose = $rollbackPurpose
        Environment = 'Synthetic'
        AppUniqueName = 'synthetic-app'
        SolutionUniqueName = 'os_sr_synthetic'
        CapturedOnUtc = [datetimeoffset]::UtcNow.ToString('o')
        Resources = @($rollbackRows)
    }
    $rollbackOutput = Join-Path $tempRoot 'rollback'
    $rollbackPackage = New-CandidateConsoleRecoveryBackupPackage `
        -Snapshot $snapshot -OutputDirectoryPath $rollbackOutput `
        -ExpectedCapturePurpose $rollbackPurpose -ExpectedEnvironment 'Synthetic' `
        -ExpectedApp 'synthetic-app' -ExpectedSolution 'os_sr_synthetic' `
        -ResourceIdentities $rollbackIds -ReleaseResources $rollbackResources `
        -ResourceNames @($rollbackIds.Keys) -RepositoryRoot $root
    Assert-Test ($rollbackPackage.ResourceCount -eq 3 -and
        $rollbackPackage.BackupBytesVerified -and -not $rollbackPackage.LiveRollbackTested) `
        'Capture and hash-check only a synthetic three-resource rollback package'

    $start = [datetimeoffset]::UtcNow.AddMinutes(-1)
    $end = [datetimeoffset]::UtcNow.AddMinutes(10)
    $windowStart = $start.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
    $windowEnd = $end.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
    $ready = $profile | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $ready.status = 'READY_FOR_DEPLOYMENT'
    $ready.deploymentEligible = $true
    $ready.deployment.eligible = $true
    $ready.ownerDeploymentApproval = 'APPROVED_IN_DEPLOYMENT_REQUEST'
    $ready.exclusivePublishingWindow = 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
    $ready.exclusivePublishingWindowDetails.start = $windowStart
    $ready.exclusivePublishingWindowDetails.end = $windowEnd
    $ready.rollback.backupCapturedReadOnly = $true
    $ready.rollback.backupManifestSha256 = $rollbackPackage.ManifestSha256
    $authorizationTarget = [pscustomobject]$target
    $authorization = [pscustomobject]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_APPLY_AUTHORIZATION'
        sourceProfileSha256 = $profileHash
        stageInventorySha256 = $stage.InventorySha256
        installedBaselineSha256 = $baselineHash
        rollbackManifestSha256 = $rollbackPackage.ManifestSha256
        target = $authorizationTarget
        authorizedResources = @($ready.deployment.allowedResources)
        approval = [pscustomobject]@{
            deploymentApproved = $true
            exclusivePublishingWindowConfirmed = $true
            windowStartUtc = $windowStart
            windowEndUtc = $windowEnd
            publisherCoordinationReceiptSha256 = 'd' * 64
        }
    }
    $applyArguments = @{
        Manifest = $ready
        Authorization = $authorization
        ProfileSha256 = $profileHash
        StageInventorySha256 = $stage.InventorySha256
        InstalledBaselineSha256 = $baselineHash
        RollbackManifestSha256 = $rollbackPackage.ManifestSha256
        TargetEnvironmentName = $target.environmentName
        TargetEnvironmentId = $target.environmentId
        TargetOrganizationUrl = $target.organizationUrl
        TargetOrganizationId = $target.organizationId
        TargetAppUniqueName = $target.appUniqueName
        TargetSolutionUniqueName = $target.solutionUniqueName
        Now = [datetimeoffset]::UtcNow
    }
    Assert-CandidateConsolePr60ApplyEligible @applyArguments
    $wrongRollback = @{} + $applyArguments
    $wrongRollback.RollbackManifestSha256 = 'e' * 64
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60ApplyEligible @wrongRollback
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') `
        'Bind apply authorization to the exact captured rollback-manifest hash'
    $expiredWindow = @{} + $applyArguments
    $expiredWindow.Now = [datetimeoffset]::UtcNow.AddHours(1)
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60ApplyEligible @expiredWindow
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') `
        'Reject an expired publishing window'

    Write-Output "PR60 cancel-fix synthetic preflight checks passed: $passed"
    Write-Output "Stage inventory SHA-256: $($stage.InventorySha256)"
    Write-Output 'No target, PAC, provider, or deployment request was made.'
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Get-ChildItem -LiteralPath $tempRoot -Recurse -File -Force |
            ForEach-Object { $_.IsReadOnly = $false }
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}
