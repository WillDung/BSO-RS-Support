$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$temporaryRoot = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) "runtime-release-tests-$([Guid]::NewGuid().ToString('N'))"))
$repositoryPrefix = $repositoryRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
if ($temporaryRoot.StartsWith($repositoryPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Test temporary directory must be outside the repository.'
}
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
        [ordered]@{ id = 'approved-runtime-configuration'; kind = 'nonsecret-runtime-configuration' }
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
        handoffVersion = 1
        sourceProvenance = [ordered]@{
            pr48Commit = '3052cabcb032c3231e811e3e1fa083ebabd394e0'
            pr46Commit = 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8'
        }
        inputRoot = $InputRoot
        items = $items
    }
    Write-Json -Path $Path -Value $handoff
}

try {
    $null = New-Item -ItemType Directory -Path $temporaryRoot -Force

    $schema = Get-Content -LiteralPath (Join-Path $repositoryRoot 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json') -Raw | ConvertFrom-Json -AsHashtable
    $work = @($schema.tables | Where-Object logicalName -CEQ 'os_sr_bkw')
    $expectedColumns = @('nm','corid','cand','usr','scop','rchsh','inrv','rccorid','qcorid','rfhsh','stat','fenc','lsid','lsexp') |
        ForEach-Object { "os_sr_bkw_$_" } | Sort-Object
    Assert-Test ($work.Count -eq 1 -and
        (($work[0].columns.logicalName | Sort-Object) -join ',' -ceq ($expectedColumns -join ','))) `
        'Work-item table and columns match the pinned PR54 source.'
    Assert-Test ($work[0].keys.Count -eq 1 -and $work[0].keys[0].logicalName -ceq 'os_sr_bkw_ak_corid' -and
        $work[0].keys[0].columns.Count -eq 1 -and $work[0].keys[0].columns[0] -ceq 'os_sr_bkw_corid') `
        'The work-item alternate key is solely the PR54 correlation ID.'
    $states = @($work[0].columns | Where-Object logicalName -CEQ 'os_sr_bkw_stat')[0]
    Assert-Test (($states.values -join ',') -ceq 'Requested,Leased,Claimed,ExternalCreated,Indeterminate,Confirmed,Failed' -and
        $null -eq $states.integerValues) 'PR54 state labels are preserved without invented option values.'
    $reservation = @($schema.tables | Where-Object logicalName -CEQ 'os_sr_bkrs')[0]
    $reservationColumns = @('nm','key','origkey','opid','sch','cand','actor','scop','hash','src','kind','mod','rnd','ta','loc','strt','end','relat','relrsn','relcor','relby') |
        ForEach-Object { "os_sr_bkrs_$_" } | Sort-Object
    Assert-Test ((($reservation.columns.logicalName | Sort-Object) -join ',') -ceq ($reservationColumns -join ',')) `
        'Reservation claim columns match the source store.'
    Assert-Test (($reservation.columns.logicalName -contains 'os_sr_bkrs_strt') -and
        ($reservation.columns.logicalName -contains 'os_sr_bkrs_end') -and
        ($reservation.columns.logicalName -notcontains 'os_sr_bkrs_slot') -and
        $reservation.reservationModel.resourceSlots.Contains('[start,end)') -and
        $reservation.reservationModel.resourceSlots.Contains('os_sr_bklk') -and
        $reservation.reservationModel.resourceSlots.Contains('overlapping')) `
        'Reservations describe exact intervals and serialized overlap checks, not buckets.'
    $lock = @($schema.tables | Where-Object logicalName -CEQ 'os_sr_bklk')
    Assert-Test ($lock.Count -eq 1 -and ($lock[0].columns.logicalName -contains 'os_sr_bklk_key') -and
        ($lock[0].columns.logicalName -contains 'os_sr_bklk_tok') -and
        $lock[0].keys.Count -eq 1 -and $lock[0].keys[0].columns.Count -eq 1 -and
        $lock[0].keys[0].columns[0] -ceq 'os_sr_bklk_key') `
        'Reservation lock proposal matches the source lock key and token.'

    $baselineRepo = Join-Path $temporaryRoot 'baseline-repo'
    New-TestRepository -Destination $baselineRepo
    $validatorPath = Join-Path $baselineRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1'
    $builderPath = Join-Path $baselineRepo 'scripts/Build-BsoRsBookingRuntimeCandidate.ps1'
    $baseline = Invoke-PowerShell -ScriptPath $validatorPath
    $baselineCodes = Get-BlockerCodes -Invocation $baseline
    Assert-Test ($baseline.ExitCode -ne 0) 'Missing approved inputs block validation.'
    Assert-Test ($baselineCodes -contains 'INPUT_HANDOFF_MISSING') 'Missing handoff is reported explicitly.'
    Assert-Test ($baseline.Result.deploymentEligible -eq $false -and
        $baseline.Result.sourceBundleBuilt -eq $false) 'Blocked validation makes no package or eligibility claim.'

    $defaultOutput = Join-Path $temporaryRoot 'blocked-candidate.zip'
    $build = Invoke-PowerShell -ScriptPath $builderPath -Arguments @('-OutputPath', $defaultOutput)
    Assert-Test ($build.ExitCode -ne 0) 'Builder refuses to package without an approved handoff.'
    Assert-Test (-not (Test-Path -LiteralPath $defaultOutput)) 'Blocked build creates no archive or placeholder package.'

    $unsafeOutput = Join-Path $baselineRepo 'unsafe-runtime-candidate.zip'
    $unsafeBuild = Invoke-PowerShell -ScriptPath $builderPath -Arguments @('-OutputPath', $unsafeOutput)
    Assert-Test ($unsafeBuild.ExitCode -ne 0 -and
        $unsafeBuild.Error.Contains('outside the repository')) 'Builder rejects an output path inside the repository.'
    Assert-Test (-not (Test-Path -LiteralPath $unsafeOutput)) 'Unsafe output root is not created.'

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
    $unsafeRootHandoff = Join-Path $tamperedRepo 'unsafe-input-root'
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
    Write-Json -Path $enablementManifestPath -Value $enablementManifest
    $enablementResult = Invoke-PowerShell `
        -ScriptPath (Join-Path $enablementRepo 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1')
    Assert-Test ((Get-BlockerCodes -Invocation $enablementResult) -contains 'FAIL_CLOSED_ENABLEMENT') `
        'Accidental booking enablement is rejected.'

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
