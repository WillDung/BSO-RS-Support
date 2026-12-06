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
    $syntheticAuthorization = [pscustomobject]@{
        purpose = 'CANDIDATE_CONSOLE_PR60_APPLY_AUTHORIZATION'
    }
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60ApplyEligible `
            -Manifest $defaultProfile `
            -Authorization $syntheticAuthorization `
            -ProfileSha256 ('a' * 64) `
            -StageInventorySha256 ('b' * 64) `
            -InstalledBaselineSha256 ('c' * 64) `
            -RollbackManifestSha256 ('d' * 64) `
            -TargetEnvironmentName 'synthetic' `
            -TargetEnvironmentId '00000000-0000-0000-0000-000000000001' `
            -TargetOrganizationUrl 'https://synthetic.invalid' `
            -TargetOrganizationId '00000000-0000-0000-0000-000000000002' `
            -TargetAppUniqueName 'synthetic-app' `
            -TargetSolutionUniqueName 'os_sr_synthetic'
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') `
        'Keep editable checked-in profile fields insufficient to authorize apply'
    $readyProfile = $defaultProfile | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    $readyProfile.status = 'READY_FOR_DEPLOYMENT'
    $readyProfile.deploymentEligible = $true
    $readyProfile.deployment.eligible = $true
    $readyProfile.ownerDeploymentApproval = 'APPROVED_IN_DEPLOYMENT_REQUEST'
    $readyProfile.exclusivePublishingWindow = 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
    $readyProfile.rollback.backupCapturedReadOnly = $true
    $readyProfile.rollback.liveRollbackTested = $false
    $readyProfile.rollback.requiresSeparateApprovalAndFreshEtags = $true
    $readyProfile.rollback.backupManifestSha256 = 'd' * 64
    $windowStart = [datetimeoffset]::UtcNow.AddHours(-1)
    $windowEnd = [datetimeoffset]::UtcNow.AddHours(1)
    $windowStartUtc = $windowStart.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
    $windowEndUtc = $windowEnd.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
    $readyProfile.exclusivePublishingWindowDetails.start = $windowStartUtc
    $readyProfile.exclusivePublishingWindowDetails.end = $windowEndUtc
    $authorizationTarget = [pscustomobject]@{
        environmentName = 'Synthetic'
        environmentId = '00000000-0000-0000-0000-000000000001'
        organizationUrl = 'https://synthetic.invalid'
        organizationId = '00000000-0000-0000-0000-000000000002'
        appUniqueName = 'synthetic-app'
        solutionUniqueName = 'os_sr_synthetic'
    }
    $authorization = [pscustomobject]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_APPLY_AUTHORIZATION'
        sourceProfileSha256 = 'a' * 64
        stageInventorySha256 = 'b' * 64
        installedBaselineSha256 = 'c' * 64
        rollbackManifestSha256 = 'd' * 64
        target = $authorizationTarget
        authorizedResources = @(
            'os_/bso/candidate-console.html',
            'os_/bso/candidate-console.css',
            'os_/bso/candidate-console.js'
        )
        approval = [pscustomobject]@{
            deploymentApproved = $true
            exclusivePublishingWindowConfirmed = $true
            windowStartUtc = $windowStartUtc
            windowEndUtc = $windowEndUtc
            publisherCoordinationReceiptSha256 = 'e' * 64
        }
    }
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60ApplyEligible `
            -Manifest $readyProfile `
            -Authorization $authorization `
            -ProfileSha256 ('a' * 64) `
            -StageInventorySha256 ('f' * 64) `
            -InstalledBaselineSha256 ('c' * 64) `
            -RollbackManifestSha256 ('d' * 64) `
            -TargetEnvironmentName $authorizationTarget.environmentName `
            -TargetEnvironmentId $authorizationTarget.environmentId `
            -TargetOrganizationUrl $authorizationTarget.organizationUrl `
            -TargetOrganizationId $authorizationTarget.organizationId `
            -TargetAppUniqueName $authorizationTarget.appUniqueName `
            -TargetSolutionUniqueName $authorizationTarget.solutionUniqueName
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') `
        'Reject apply when editable ready flags do not match signed source evidence'
    $validAuthorization = $true
    try {
        Assert-CandidateConsolePr60ApplyEligible `
            -Manifest $readyProfile `
            -Authorization $authorization `
            -ProfileSha256 ('a' * 64) `
            -StageInventorySha256 ('b' * 64) `
            -InstalledBaselineSha256 ('c' * 64) `
            -RollbackManifestSha256 ('d' * 64) `
            -TargetEnvironmentName $authorizationTarget.environmentName `
            -TargetEnvironmentId $authorizationTarget.environmentId `
            -TargetOrganizationUrl $authorizationTarget.organizationUrl `
            -TargetOrganizationId $authorizationTarget.organizationId `
            -TargetAppUniqueName $authorizationTarget.appUniqueName `
            -TargetSolutionUniqueName $authorizationTarget.solutionUniqueName
    } catch { $validAuthorization = $false }
    Assert-Test $validAuthorization 'Accept a synthetic authorization bound to the exact candidate and target'
    $invalidAuthorization = $authorization | ConvertTo-Json -Depth 10 | ConvertFrom-Json
    $invalidAuthorization.authorizedResources += 'os_/bso/candidate-console-policy.js'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60ApplyEligible `
            -Manifest $readyProfile `
            -Authorization $invalidAuthorization `
            -ProfileSha256 ('a' * 64) `
            -StageInventorySha256 ('b' * 64) `
            -InstalledBaselineSha256 ('c' * 64) `
            -RollbackManifestSha256 ('d' * 64) `
            -TargetEnvironmentName $authorizationTarget.environmentName `
            -TargetEnvironmentId $authorizationTarget.environmentId `
            -TargetOrganizationUrl $authorizationTarget.organizationUrl `
            -TargetOrganizationId $authorizationTarget.organizationId `
            -TargetAppUniqueName $authorizationTarget.appUniqueName `
            -TargetSolutionUniqueName $authorizationTarget.solutionUniqueName
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY') `
        'Reject signed authorization that expands the allowed resource list'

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
    $targetDependencyHash = '9' * 64
    $approvedEnvironment = [pscustomobject]@{
        webResourceId = '10000000-0000-0000-0000-000000000004'
        webResourceIdUnique = '10000000-0000-0000-0000-000000000014'
        currentSha256 = $targetDependencyHash
        publishedSha256 = $targetDependencyHash
        servedSha256 = $targetDependencyHash
        currentVersionNumber = '200'
        publishedVersionNumber = '200'
        currentComponentState = 0
        publishedComponentState = 0
        solutionMembershipCount = 1
    }
    $actualEnvironment = [pscustomobject]@{
        WebResourceIdUnique = $approvedEnvironment.webResourceIdUnique
        CurrentSha256 = $targetDependencyHash
        PublishedSha256 = $targetDependencyHash
        EffectiveSha256 = $targetDependencyHash
        CurrentVersionNumber = '200'
        PublishedVersionNumber = '200'
        CurrentComponentState = 0
        PublishedComponentState = 0
    }
    $stageEnvironmentHash = Get-Sha256 $resourceBytes['candidate-console-environment.js']
    Assert-Test ($stageEnvironmentHash -cne $targetDependencyHash -and
        (Test-CandidateConsolePr60InstalledResource `
            -ApprovedResource $approvedEnvironment `
            -ActualResourceId $approvedEnvironment.webResourceId `
            -ActualState $actualEnvironment `
            -ActualSolutionMembershipCount 1)) `
        'Accept configured installed environment bytes independently from the staged unconfigured template'
    $changedEnvironment = $actualEnvironment.PSObject.Copy()
    $changedEnvironment.EffectiveSha256 = 'f' * 64
    Assert-Test (-not (Test-CandidateConsolePr60InstalledResource `
            -ApprovedResource $approvedEnvironment `
            -ActualResourceId $approvedEnvironment.webResourceId `
            -ActualState $changedEnvironment `
            -ActualSolutionMembershipCount 1)) `
        'Reject installed dependency served-byte drift'
    Assert-Test (-not (Test-CandidateConsolePr60InstalledResource `
            -ApprovedResource $approvedEnvironment `
            -ActualResourceId '10000000-0000-0000-0000-000000000099' `
            -ActualState $actualEnvironment `
            -ActualSolutionMembershipCount 1)) `
        'Reject a different installed dependency identity'

    $signedEvidenceDirectory = Join-Path $stagePath 'signed-evidence'
    $null = [IO.Directory]::CreateDirectory($signedEvidenceDirectory)
    $signedEvidencePath = Join-Path $signedEvidenceDirectory 'baseline.json'
    $signaturePath = Join-Path $signedEvidenceDirectory 'baseline.p7s'
    $signedDocument = [ordered]@{
        purpose = 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
        synthetic = $true
    }
    $signedBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json $signedDocument -Compress)
    )
    [IO.File]::WriteAllBytes($signedEvidencePath, $signedBytes)
    $rsa = [Security.Cryptography.RSA]::Create(2048)
    $certificateRequest = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
        'CN=Runtime E synthetic test signer',
        $rsa,
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1
    )
    $testCertificate = $certificateRequest.CreateSelfSigned(
        [datetimeoffset]::UtcNow.AddMinutes(-1),
        [datetimeoffset]::UtcNow.AddHours(1)
    )
    $cms = [Security.Cryptography.Pkcs.SignedCms]::new(
        [Security.Cryptography.Pkcs.ContentInfo]::new($signedBytes),
        $true
    )
    $cms.ComputeSignature(
        [Security.Cryptography.Pkcs.CmsSigner]::new($testCertificate)
    )
    [IO.File]::WriteAllBytes($signaturePath, $cms.Encode())
    $readEvidence = Read-CandidateConsolePr60SignedEvidence `
        -EvidencePath $signedEvidencePath `
        -SignaturePath $signaturePath `
        -TrustedSignerThumbprint $testCertificate.Thumbprint `
        -RepositoryRoot $root `
        -Purpose 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
    Assert-Test ($readEvidence.Document.synthetic -eq $true -and
        $readEvidence.SignerThumbprint -ceq $testCertificate.Thumbprint) `
        'Accept detached synthetic CMS evidence from the explicitly trusted signer'
    Assert-Test (Assert-Throws {
        Read-CandidateConsolePr60SignedEvidence `
            -EvidencePath (Join-Path $signedEvidenceDirectory 'missing-baseline.json') `
            -SignaturePath $signaturePath `
            -TrustedSignerThumbprint $testCertificate.Thumbprint `
            -RepositoryRoot $root `
            -Purpose 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
    } 'CANDIDATE_CONSOLE_PR60_SIGNED_EVIDENCE_INVALID') `
        'Fail closed when installed-baseline evidence is missing'
    [IO.File]::AppendAllText($signedEvidencePath, ' ')
    Assert-Test (Assert-Throws {
        Read-CandidateConsolePr60SignedEvidence `
            -EvidencePath $signedEvidencePath `
            -SignaturePath $signaturePath `
            -TrustedSignerThumbprint $testCertificate.Thumbprint `
            -RepositoryRoot $root `
            -Purpose 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
    } 'CANDIDATE_CONSOLE_PR60_SIGNED_EVIDENCE_INVALID') `
        'Reject tampered signed target evidence'

    $syntheticGuardDirectory = Join-Path $stagePath 'operator-guard'
    $null = [IO.Directory]::CreateDirectory($syntheticGuardDirectory)
    $guardEvidence = Join-Path $syntheticGuardDirectory 'preflight.json'
    $guardSnapshot = Join-Path $syntheticGuardDirectory 'snapshot.json'
    $guardRollback = Join-Path $syntheticGuardDirectory 'rollback'
    $operatorDoc = Get-Content -LiteralPath (
        Join-Path $root 'docs\CANDIDATE_CONSOLE_PR60_RELEASE.md'
    ) -Raw
    $guardStart = $operatorDoc.IndexOf(
        'if ((Test-Path -LiteralPath $evidence) -or',
        [StringComparison]::Ordinal
    )
    $guardEnd = $operatorDoc.IndexOf("`n}", $guardStart, [StringComparison]::Ordinal)
    if ($guardStart -lt 0 -or $guardEnd -lt $guardStart) {
        throw 'FAIL: Documented preflight path guard was not found.'
    }
    $guardText = $operatorDoc.Substring($guardStart, $guardEnd - $guardStart + 2)
    $guardScript = [scriptblock]::Create($guardText)
    $evidence = $guardEvidence
    $snapshot = $guardSnapshot
    $rollback = $guardRollback
    & $guardScript
    [IO.File]::WriteAllText($guardSnapshot, '{}')
    Assert-Test (Assert-Throws { & $guardScript } 'Use new, empty evidence paths.') `
        'Execute the documented operator guard against a synthetic evidence boundary'

    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath $manifestPath `
            -RepositoryRoot $root `
            -StagePath $stagePath `
            -ResourceIdentities $targetIdentities `
            -TargetEnvironmentName 'Wrong target' `
            -TargetAppUniqueName 'srapp' `
            -TargetSolutionUniqueName 'os_sr_bso_rs_support' `
            -TargetEnvironmentId '00000000-0000-0000-0000-000000000001' `
            -TargetOrganizationUrl 'https://synthetic.invalid' `
            -TargetOrganizationId '00000000-0000-0000-0000-000000000002' `
            -InstalledBaselinePath (Join-Path $stagePath 'baseline.json') `
            -InstalledBaselineSignaturePath (Join-Path $stagePath 'baseline.p7s') `
            -TrustedSignerThumbprint ('A' * 40)
    } 'CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE_INVALID') 'Reject a mismatched target'
    Assert-Test (Assert-Throws {
        Get-CandidateConsolePr60ReleasePlan `
            -ManifestPath (Join-Path $stagePath 'profile.json') `
            -RepositoryRoot $root `
            -StagePath $stagePath `
            -ResourceIdentities $targetIdentities `
            -TargetEnvironmentName 'VN LMV IT' `
            -TargetAppUniqueName 'srapp' `
            -TargetSolutionUniqueName 'os_sr_bso_rs_support' `
            -TargetEnvironmentId '00000000-0000-0000-0000-000000000001' `
            -TargetOrganizationUrl 'https://synthetic.invalid' `
            -TargetOrganizationId '00000000-0000-0000-0000-000000000002' `
            -InstalledBaselinePath (Join-Path $stagePath 'baseline.json') `
            -InstalledBaselineSignaturePath (Join-Path $stagePath 'baseline.p7s') `
            -TrustedSignerThumbprint ('A' * 40)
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
            -TargetSolutionUniqueName 'os_sr_bso_rs_support' `
            -TargetEnvironmentId '00000000-0000-0000-0000-000000000001' `
            -TargetOrganizationUrl 'https://synthetic.invalid' `
            -TargetOrganizationId '00000000-0000-0000-0000-000000000002' `
            -InstalledBaselinePath (Join-Path $stagePath 'baseline.json') `
            -InstalledBaselineSignaturePath (Join-Path $stagePath 'baseline.p7s') `
            -TrustedSignerThumbprint ('A' * 40)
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
        $deployer.Contains('Read-CandidateConsolePr60SignedEvidence') -and
        $deployer.Contains('$Pr60ApplyAuthorizationPath') -and
        $deployer.Contains('$recoveryBackup.ManifestSha256') -and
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
        $deployer.Contains("candidateConsoleReleaseVersion -notin @('2.2C', 'PR60', 'PR60-CANCEL-FIX')")) `
        'Require verified rollback capture and fail closed on partial publish readback'
    Assert-Test ($deployer.Contains('[string]$Pr60HtmlArtifactManifestPath') -and
        $deployer.Contains('Assert-CandidateConsolePr60TargetBoundHtmlArtifact') -and
        $deployer.Contains('$pr60HtmlArtifact.HtmlPath') -and
        $deployer.Contains('$pr60HtmlArtifact.HtmlSha256') -and
        $releaseModule.Contains('CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TARGET_MISMATCH') -and
        $releaseModule.Contains('CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_DEPENDENCY_MISMATCH') -and
        $releaseModule.Contains('ONLY_ENVIRONMENT_AND_POLICY_CACHE_TOKENS_REPLACED')) `
        'Consume only a versioned target-bound artifact under the existing PR60 write and apply checks'

    Write-Output "Candidate Console PR60 tests passed: $passed"
} finally {
    Remove-Item -LiteralPath $stagePath -Recurse -Force -ErrorAction SilentlyContinue
}
