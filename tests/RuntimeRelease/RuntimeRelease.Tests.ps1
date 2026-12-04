$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$validatorPath = Join-Path $repositoryRoot 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1'
$builderPath = Join-Path $repositoryRoot 'scripts/Build-BsoRsBookingRuntimeCandidate.ps1'
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) "runtime-release-tests-$([Guid]::NewGuid().ToString('N'))"
$checks = 0
$pwshPath = (Get-Command pwsh -ErrorAction Stop).Source

function Assert-Test {
    param([Parameter(Mandatory)][bool]$Condition, [Parameter(Mandatory)][string]$Message)
    if (-not $Condition) { throw "FAIL: $Message" }
    $script:checks++
}

function Get-Sha256 {
    param([Parameter(Mandatory)][string]$Path)
    $stream = [IO.File]::OpenRead($Path)
    try {
        return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)).ToLowerInvariant()
    } finally { $stream.Dispose() }
}

function Write-Json {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)]$Value)
    $text = ConvertTo-Json -InputObject $Value -Depth 30
    [IO.File]::WriteAllText($Path, $text, [Text.UTF8Encoding]::new($false))
}

function New-TestRepository {
    param([Parameter(Mandatory)][string]$Destination)
    foreach ($directory in @('scripts', 'docs', 'solutions/Other')) {
        $null = New-Item -ItemType Directory -Path (Join-Path $Destination $directory) -Force
    }
    foreach ($relativePath in @(
        'scripts/Test-BsoRsBookingRuntimeCandidate.ps1',
        'scripts/Build-BsoRsBookingRuntimeCandidate.ps1',
        'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json',
        'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json',
        'docs/RELEASE_INPUT_MANIFEST.json',
        'docs/ROLLBACK_MANIFEST.json',
        'docs/CANDIDATE_ROUND1_1.0.13_RELEASE_MANIFEST.json',
        'scripts/Build-BsoRsPortableSolution.ps1',
        'solutions/Other/Solution.xml'
    )) {
        $source = Join-Path $repositoryRoot $relativePath
        $target = Join-Path $Destination $relativePath
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
        Copy-Item -LiteralPath $source -Destination $target
    }
}

function Invoke-PowerShell {
    param([Parameter(Mandatory)][string]$ScriptPath, [string[]]$Arguments = @())
    $stdoutPath = Join-Path $temporaryRoot ("stdout-" + [Guid]::NewGuid().ToString('N') + '.txt')
    $stderrPath = Join-Path $temporaryRoot ("stderr-" + [Guid]::NewGuid().ToString('N') + '.txt')
    $startInfo = [Diagnostics.ProcessStartInfo]::new($pwshPath)
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    foreach ($argument in @('-NoLogo', '-NoProfile', '-File', $ScriptPath) + $Arguments) {
        $null = $startInfo.ArgumentList.Add($argument)
    }
    $process = [Diagnostics.Process]::Start($startInfo)
    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()
    [IO.File]::WriteAllText($stdoutPath, $stdout)
    [IO.File]::WriteAllText($stderrPath, $stderr)
    $parsed = $null
    try { $parsed = $stdout.Trim() | ConvertFrom-Json } catch {}
    return [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = $stdout
        Error = $stderr
        Result = $parsed
    }
}

function Get-BlockerCodes {
    param([Parameter(Mandatory)]$Invocation)
    @($Invocation.Result.blockers | ForEach-Object { [string]$_.code })
}

function New-Handoff {
    param([Parameter(Mandatory)][string]$InputRoot, [Parameter(Mandatory)][string]$Path)
    $items = @(
        [ordered]@{ id = 'complete-source-overlay'; kind = 'exact-pr48-runtime-source' },
        [ordered]@{ id = 'complete-unmanaged-export'; kind = 'solution-export' },
        [ordered]@{ id = 'approved-booking-schema'; kind = 'schema-metadata-export' },
        [ordered]@{ id = 'typed-api-plugin-metadata'; kind = 'custom-api-plugin-step-export' },
        [ordered]@{ id = 'worker-outbox-source'; kind = 'approved-worker-orchestration-source' },
        [ordered]@{ id = 'connector-binding-evidence'; kind = 'connector-identity-and-binding-evidence' },
        [ordered]@{ id = 'approved-runtime-configuration'; kind = 'nonsecret-runtime-configuration' },
        [ordered]@{ id = 'integration-source-inventory'; kind = 'pinned-b02-c02-c03-source-inventory' },
        [ordered]@{ id = 'console-offline-stage'; kind = 'pr60-css-inclusive-offline-stage' }
    ) | ForEach-Object {
        [ordered]@{
            id = $_.id
            kind = $_.kind
            status = 'NOT_PROVIDED'
            path = 'schema-proposal.json'
            sha256 = ('0' * 64)
            approvalEvidencePath = $null
            approvalEvidenceSha256 = $null
        }
    }
    $handoff = [ordered]@{
        handoffVersion = 2
        mode = 'APPROVED_RELEASE'
        sourceProvenance = [ordered]@{
            pr48Commit = '3052cabcb032c3231e811e3e1fa083ebabd394e0'
            pr46Commit = 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8'
            pr54Commit = 'c38d81bbc56f623ca04cf0ee971786c14a1d2681'
            pr58Commit = '28a9071c8d21c537605436c1d7d74b12a2f199bf'
            pr60Commit = 'b7e167cf60e8de3959d429e520f9873c25a2f1c5'
        }
        inputRoot = $InputRoot
        items = $items
    }
    Write-Json -Path $Path -Value $handoff
}

function New-SyntheticHandoff {
    param([Parameter(Mandatory)][string]$InputRoot, [Parameter(Mandatory)][string]$Path)
    foreach ($directory in @('source', 'console-stage')) {
        $null = New-Item -ItemType Directory -Path (Join-Path $InputRoot $directory) -Force
    }
    $manifest = Get-Content -LiteralPath (Join-Path $repositoryRoot 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json') `
        -Raw | ConvertFrom-Json -AsHashtable
    $files = @($manifest.integrationSourcePins |
        Where-Object { $_.workstream -ne 'A-02' } |
        ForEach-Object { $_.files })
    $sourceInventory = [ordered]@{
        version = 1
        sourceProvenance = [ordered]@{
            pr54Commit = 'c38d81bbc56f623ca04cf0ee971786c14a1d2681'
            pr58Commit = '28a9071c8d21c537605436c1d7d74b12a2f199bf'
            pr60Commit = 'b7e167cf60e8de3959d429e520f9873c25a2f1c5'
        }
        files = $files
    }
    Write-Json -Path (Join-Path $InputRoot 'source-inventory.json') -Value $sourceInventory
    $stageInventory = [ordered]@{
        classification = 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE'
        resources = @($manifest.consoleStageInventory.resources)
    }
    Write-Json -Path (Join-Path $InputRoot 'console-stage/inventory.json') -Value $stageInventory
    $fixture = [ordered]@{
        classification = 'SYNTHETIC_NO_PERSONAL_DATA'
        fixtureVersion = 1
        recovery = [ordered]@{
            action = 'CreateCandidate'
            correlationId = '00000000-0000-4000-8000-000000000001'
            receiptFormatVersion = '1'
            requestFingerprint = 'a' * 64
        }
    }
    $fixturePath = Join-Path $InputRoot 'synthetic-fixture.json'
    Write-Json -Path $fixturePath -Value $fixture
    $handoff = [ordered]@{
        handoffVersion = 2
        mode = 'SYNTHETIC_OFFLINE'
        sourceProvenance = [ordered]@{
            pr48Commit = '3052cabcb032c3231e811e3e1fa083ebabd394e0'
            pr46Commit = 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8'
            pr54Commit = 'c38d81bbc56f623ca04cf0ee971786c14a1d2681'
            pr58Commit = '28a9071c8d21c537605436c1d7d74b12a2f199bf'
            pr60Commit = 'b7e167cf60e8de3959d429e520f9873c25a2f1c5'
        }
        inputRoot = $InputRoot
        consoleStageInventorySha256 = '14f47e81882b5c888ac09dcf84ab1c7634f717ebae7da501e418d7d9bfa9d8d8'
        syntheticFixtureSha256 = Get-Sha256 -Path $fixturePath
    }
    Write-Json -Path $Path -Value $handoff
}

try {
    $null = New-Item -ItemType Directory -Path $temporaryRoot -Force

    $baseline = Invoke-PowerShell -ScriptPath $validatorPath
    $baselineCodes = Get-BlockerCodes -Invocation $baseline
    Assert-Test ($baseline.ExitCode -ne 0) 'Missing approved inputs block validation.'
    Assert-Test ($baselineCodes -contains 'INPUT_HANDOFF_MISSING') 'Missing handoff is reported explicitly.'
    Assert-Test ($baseline.Result.deploymentEligible -eq $false -and
        $baseline.Result.sourceBundleBuilt -eq $false) 'Blocked validation makes no package or eligibility claim.'

    $syntheticMissing = Invoke-PowerShell -ScriptPath $validatorPath -Arguments @(
        '-Mode', 'SYNTHETIC_OFFLINE',
        '-InputManifestPath', (Join-Path $temporaryRoot 'not-present-synthetic.json')
    )
    Assert-Test ((Get-BlockerCodes -Invocation $syntheticMissing) -contains 'INPUT_HANDOFF_MISSING') `
        'Synthetic validation also fails closed when its handoff is absent.'

    $defaultOutput = Join-Path $temporaryRoot 'blocked-candidate.zip'
    $build = Invoke-PowerShell -ScriptPath $builderPath -Arguments @('-OutputPath', $defaultOutput)
    Assert-Test ($build.ExitCode -ne 0) 'Builder refuses to package without an approved handoff.'
    Assert-Test (-not (Test-Path -LiteralPath $defaultOutput)) 'Blocked build creates no archive or placeholder package.'

    $unsafeOutput = Join-Path $repositoryRoot 'unsafe-runtime-candidate.zip'
    $unsafeBuild = Invoke-PowerShell -ScriptPath $builderPath -Arguments @('-OutputPath', $unsafeOutput)
    Assert-Test ($unsafeBuild.ExitCode -ne 0 -and
        $unsafeBuild.Error.Contains('outside the repository')) 'Builder rejects an output path inside the repository.'
    Assert-Test (-not (Test-Path -LiteralPath $unsafeOutput)) 'Unsafe output root is not created.'

    $syntheticRepo = Join-Path $temporaryRoot 'synthetic-validation-repo'
    New-TestRepository -Destination $syntheticRepo
    $syntheticInputRoot = Join-Path $temporaryRoot 'synthetic-inputs'
    $syntheticHandoffPath = Join-Path $temporaryRoot 'synthetic-handoff.json'
    New-SyntheticHandoff -InputRoot $syntheticInputRoot -Path $syntheticHandoffPath
    $syntheticPartial = Invoke-PowerShell `
        -ScriptPath (Join-Path $syntheticRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-Mode', 'SYNTHETIC_OFFLINE', '-InputManifestPath', $syntheticHandoffPath)
    $syntheticPartialCodes = Get-BlockerCodes -Invocation $syntheticPartial
    Assert-Test ($syntheticPartialCodes -contains 'CONSOLE_STAGE_RESOURCE_MISSING' -and
        $syntheticPartialCodes -contains 'INTEGRATION_SOURCE_MISSING') `
        'Synthetic mode rejects an incomplete staged inventory and missing pinned source files.'
    Assert-Test ($syntheticPartial.Result.deploymentEligible -eq $false -and
        $syntheticPartial.Result.sourceBundleBuilt -eq $false) `
        'Synthetic validation cannot claim deployment eligibility or an approved source bundle.'

    $extraStageItem = Join-Path $syntheticInputRoot 'console-stage/unexpected.js'
    [IO.File]::WriteAllText($extraStageItem, 'synthetic extra')
    $syntheticExtra = Invoke-PowerShell `
        -ScriptPath (Join-Path $syntheticRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-Mode', 'SYNTHETIC_OFFLINE', '-InputManifestPath', $syntheticHandoffPath)
    Assert-Test ((Get-BlockerCodes -Invocation $syntheticExtra) -contains 'CONSOLE_STAGE_RESOURCE_EXTRA') `
        'Synthetic mode rejects unexpected files added to the PR60 stage.'
    Remove-Item -LiteralPath $extraStageItem -Force

    $tamperedStageResource = Join-Path $syntheticInputRoot 'console-stage/candidate-console.css'
    [IO.File]::WriteAllText($tamperedStageResource, 'tampered synthetic CSS')
    $syntheticTampered = Invoke-PowerShell `
        -ScriptPath (Join-Path $syntheticRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-Mode', 'SYNTHETIC_OFFLINE', '-InputManifestPath', $syntheticHandoffPath)
    Assert-Test ((Get-BlockerCodes -Invocation $syntheticTampered) -contains 'CONSOLE_STAGE_RESOURCE_HASH_MISMATCH') `
        'Synthetic mode detects tampered CSS against its pinned SHA-256.'

    $availabilitySourcePath = Join-Path $syntheticInputRoot 'source/solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs'
    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $availabilitySourcePath) -Force
    [IO.File]::WriteAllText($availabilitySourcePath, 'public bool IsOperational => true;')
    $enabledSource = Invoke-PowerShell `
        -ScriptPath (Join-Path $syntheticRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-Mode', 'SYNTHETIC_OFFLINE', '-InputManifestPath', $syntheticHandoffPath)
    Assert-Test ((Get-BlockerCodes -Invocation $enabledSource) -contains 'FAIL_CLOSED_SOURCE_CHANGED') `
        'Synthetic validation rejects source that enables IsOperational.'

    $unsafeSyntheticRoot = Join-Path $syntheticRepo 'unsafe-synthetic-inputs'
    $unsafeSyntheticHandoff = Join-Path $temporaryRoot 'unsafe-synthetic-handoff.json'
    New-SyntheticHandoff -InputRoot $unsafeSyntheticRoot -Path $unsafeSyntheticHandoff
    $unsafeSynthetic = Invoke-PowerShell `
        -ScriptPath (Join-Path $syntheticRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-Mode', 'SYNTHETIC_OFFLINE', '-InputManifestPath', $unsafeSyntheticHandoff)
    Assert-Test ((Get-BlockerCodes -Invocation $unsafeSynthetic) -contains 'UNSAFE_HANDOFF_ROOT') `
        'Synthetic mode rejects a repository-local input root.'

    $tamperedRepo = Join-Path $temporaryRoot 'tampered-hash-repo'
    New-TestRepository -Destination $tamperedRepo
    $inputRoot = Join-Path $temporaryRoot 'external-inputs'
    $null = New-Item -ItemType Directory -Path $inputRoot -Force
    Copy-Item -LiteralPath (Join-Path $repositoryRoot 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json') `
        -Destination (Join-Path $inputRoot 'schema-proposal.json')
    $handoffPath = Join-Path $temporaryRoot 'tampered-handoff.json'
    New-Handoff -InputRoot $inputRoot -Path $handoffPath
    $tampered = Invoke-PowerShell -ScriptPath (Join-Path $tamperedRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-InputManifestPath', $handoffPath)
    $tamperedCodes = Get-BlockerCodes -Invocation $tampered
    Assert-Test ($tampered.ExitCode -ne 0 -and
        $tamperedCodes -contains 'INPUT_HASH_MISMATCH') `
        "Tampered handoff content hash is rejected. Blockers: $($tamperedCodes -join ', '); $($tampered.Output)"
    Assert-Test ($tamperedCodes -contains 'INPUT_NOT_APPROVED') 'A hash alone cannot mark an input approved.'

    $approvalOnlyHandoffPath = Join-Path $temporaryRoot 'approval-only-handoff.json'
    $approvalOnlyHandoff = Get-Content -LiteralPath $handoffPath -Raw | ConvertFrom-Json -AsHashtable
    $approvalOnlyHandoff.items[0].status = 'APPROVED'
    $approvalOnlyHandoff.items[0].sha256 = Get-Sha256 -Path (Join-Path $inputRoot 'schema-proposal.json')
    $approvalOnlyHandoff.items[0].approvalEvidenceSha256 = 'a' * 64
    Write-Json -Path $approvalOnlyHandoffPath -Value $approvalOnlyHandoff
    $approvalOnlyResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $tamperedRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-InputManifestPath', $approvalOnlyHandoffPath)
    $approvalOnlyCodes = Get-BlockerCodes -Invocation $approvalOnlyResult
    Assert-Test ($approvalOnlyCodes -contains 'INPUT_APPROVAL_EVIDENCE_MISSING') `
        "An approval hash without an evidence file cannot satisfy the approval handoff. Blockers: $($approvalOnlyCodes -join ', '); $($approvalOnlyResult.Output)"

    $unsafeHandoffPath = Join-Path $temporaryRoot 'unsafe-handoff.json'
    $unsafeRootHandoff = Join-Path $repositoryRoot 'unsafe-input-root'
    New-Handoff -InputRoot $unsafeRootHandoff -Path $unsafeHandoffPath
    $unsafeRootResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $tamperedRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-InputManifestPath', $unsafeHandoffPath)
    Assert-Test ((Get-BlockerCodes -Invocation $unsafeRootResult) -contains 'UNSAFE_HANDOFF_ROOT') `
        'A repository-local external input root is rejected.'

    $traversalHandoffPath = Join-Path $temporaryRoot 'traversal-handoff.json'
    $traversalHandoff = Get-Content -LiteralPath $handoffPath -Raw | ConvertFrom-Json -AsHashtable
    $traversalHandoff.items[0].path = '../outside.json'
    Write-Json -Path $traversalHandoffPath -Value $traversalHandoff
    $traversalResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $tamperedRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1') `
        -Arguments @('-InputManifestPath', $traversalHandoffPath)
    Assert-Test ((Get-BlockerCodes -Invocation $traversalResult) -contains 'UNSAFE_INPUT_PATH') `
        'A relative traversal outside the explicit input root is rejected.'

    $enablementRepo = Join-Path $temporaryRoot 'enablement-repo'
    New-TestRepository -Destination $enablementRepo
    $enablementManifestPath = Join-Path $enablementRepo 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
    $enablementManifest = Get-Content -LiteralPath $enablementManifestPath -Raw | ConvertFrom-Json -AsHashtable
    $enablementManifest.runtimeGates.productionBookingEnabled = $true
    $enablementManifest.runtimeGates.stage2DispatchEnabled = $true
    Write-Json -Path $enablementManifestPath -Value $enablementManifest
    $enablementResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $enablementRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $enablementResult) -contains 'FAIL_CLOSED_ENABLEMENT') `
        'Accidental booking or Stage 2 enablement is rejected.'

    $provenanceRepo = Join-Path $temporaryRoot 'provenance-repo'
    New-TestRepository -Destination $provenanceRepo
    $provenanceManifestPath = Join-Path $provenanceRepo 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
    $provenanceManifest = Get-Content -LiteralPath $provenanceManifestPath -Raw | ConvertFrom-Json -AsHashtable
    $provenanceManifest.integrationSourcePins[0].commit = '0' * 40
    Write-Json -Path $provenanceManifestPath -Value $provenanceManifest
    $provenanceResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $provenanceRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $provenanceResult) -contains 'INTEGRATION_SOURCE_PIN_MISMATCH') `
        'An altered pinned B-02 recovery source commit is rejected.'

    $recoveryRepo = Join-Path $temporaryRoot 'recovery-contract-repo'
    New-TestRepository -Destination $recoveryRepo
    $recoverySchemaPath = Join-Path $recoveryRepo 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json'
    $recoverySchema = Get-Content -LiteralPath $recoverySchemaPath -Raw | ConvertFrom-Json -AsHashtable
    $recoverySchema.recoveryContract.versionCompatibility.receiptFormatVersion = '2'
    Write-Json -Path $recoverySchemaPath -Value $recoverySchema
    $recoveryManifestPath = Join-Path $recoveryRepo 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
    $recoveryManifest = Get-Content -LiteralPath $recoveryManifestPath -Raw | ConvertFrom-Json -AsHashtable
    $recoveryManifest.schemaProposal.sha256 = Get-Sha256 -Path $recoverySchemaPath
    Write-Json -Path $recoveryManifestPath -Value $recoveryManifest
    $recoveryResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $recoveryRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $recoveryResult) -contains 'RECOVERY_CONTRACT_MISMATCH') `
        'An incompatible receipt-format version cannot silently pass recovery validation.'

    $referenceRepo = Join-Path $temporaryRoot 'reference-contract-repo'
    New-TestRepository -Destination $referenceRepo
    $referenceSchemaPath = Join-Path $referenceRepo 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json'
    $referenceSchema = Get-Content -LiteralPath $referenceSchemaPath -Raw | ConvertFrom-Json -AsHashtable
    $referenceSchema.referenceProvenanceContract.cvReferenceVersion = 'candidate-bytes-v1'
    Write-Json -Path $referenceSchemaPath -Value $referenceSchema
    $referenceManifestPath = Join-Path $referenceRepo 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
    $referenceManifest = Get-Content -LiteralPath $referenceManifestPath -Raw | ConvertFrom-Json -AsHashtable
    $referenceManifest.schemaProposal.sha256 = Get-Sha256 -Path $referenceSchemaPath
    Write-Json -Path $referenceManifestPath -Value $referenceManifest
    $referenceResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $referenceRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $referenceResult) -contains 'REFERENCE_PROVENANCE_CONTRACT_MISMATCH') `
        'An altered CV reference version cannot broaden the URL-reference-only contract.'

    $collisionRepo = Join-Path $temporaryRoot 'schema-collision-repo'
    New-TestRepository -Destination $collisionRepo
    $collisionSchemaPath = Join-Path $collisionRepo 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json'
    $collisionSchema = Get-Content -LiteralPath $collisionSchemaPath -Raw | ConvertFrom-Json -AsHashtable
    $collisionSchema.tables[2].logicalName = 'os_sr_cand'
    Write-Json -Path $collisionSchemaPath -Value $collisionSchema
    $collisionManifestPath = Join-Path $collisionRepo 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
    $collisionManifest = Get-Content -LiteralPath $collisionManifestPath -Raw | ConvertFrom-Json -AsHashtable
    $collisionManifest.schemaProposal.sha256 = Get-Sha256 -Path $collisionSchemaPath
    Write-Json -Path $collisionManifestPath -Value $collisionManifest
    $collisionResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $collisionRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $collisionResult) -contains 'SCHEMA_NAME_COLLISION') `
        'A proposed table name colliding with an existing component is rejected.'

    $historicalRepo = Join-Path $temporaryRoot 'historical-pin-repo'
    New-TestRepository -Destination $historicalRepo
    $rollbackManifestPath = Join-Path $historicalRepo 'docs/ROLLBACK_MANIFEST.json'
    [IO.File]::AppendAllText($rollbackManifestPath, "`n")
    $historicalResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $historicalRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $historicalResult) -contains 'HISTORICAL_PIN_DRIFT') `
        'Historical release and rollback pins are immutable inputs to the candidate check.'

    Write-Output "Runtime release candidate checks passed: $checks"
} finally {
    if (Test-Path -LiteralPath $temporaryRoot -PathType Container) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
