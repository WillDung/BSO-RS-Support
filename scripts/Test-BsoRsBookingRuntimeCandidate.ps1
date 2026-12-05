#requires -Version 7.4
[CmdletBinding()]
param(
    [string]$InputManifestPath,
    [switch]$OfflineCombinedSource
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$candidateManifestPath = Join-Path $repositoryRoot 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json'
$schemaProposalPath = Join-Path $repositoryRoot 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json'
$blockers = [Collections.Generic.List[object]]::new()
$verifiedInputs = [Collections.Generic.List[object]]::new()
$requiredIds = @(
    'complete-source-overlay',
    'complete-unmanaged-export',
    'approved-booking-schema',
    'typed-api-plugin-metadata',
    'worker-outbox-source',
    'connector-binding-evidence',
    'approved-runtime-configuration'
)
$expectedKinds = @{
    'complete-source-overlay' = 'exact-pr48-runtime-source'
    'complete-unmanaged-export' = 'solution-export'
    'approved-booking-schema' = 'schema-metadata-export'
    'typed-api-plugin-metadata' = 'custom-api-plugin-step-export'
    'worker-outbox-source' = 'approved-worker-orchestration-source'
    'connector-binding-evidence' = 'connector-identity-and-binding-evidence'
    'approved-runtime-configuration' = 'nonsecret-runtime-configuration'
}
$expectedInputStates = @{
    'complete-source-overlay' = 'PINNED_DEPENDENCY_EXACT_OVERLAY_NOT_APPROVED'
    'complete-unmanaged-export' = 'MISSING_APPROVED_EXPORT'
    'approved-booking-schema' = 'PROPOSAL_ONLY_NOT_APPROVED_OR_EXPORTED'
    'typed-api-plugin-metadata' = 'NOT_PROVIDED_NOT_REGISTERED'
    'worker-outbox-source' = 'NOT_PROVIDED'
    'connector-binding-evidence' = 'NOT_VERIFIED'
    'approved-runtime-configuration' = 'UNCONFIGURED'
}
$expectedSourceDependencies = [ordered]@{
    'docs/CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json' = 'e7fa07618414d2e07ec0b093829a4e90f4f8d2009e590a48bc62aaae9408ef96'
    'docs/CURRENT_STATE.md' = 'f75baa66dbcd41ffb65fc5cab47384b772cf5773d696a2bb16c07e4ef4c0b2a3'
    'docs/DATA_MODEL.md' = 'e6dfba02c5e5d788bedd55dba72801a039a757b9bb9993531936f80be9dbd201'
    'docs/P0_BOOKING_PR46_REVIEW.md' = '207efd50a4398c6f8ffca0231c4be1c65637a814f44c6be8faa22f561fa12a93'
    'solutions/AvailabilityQuery/BookingCapabilityGrantStore.cs' = '2936500d22413c9f21116bf8d8d711b3327a53e730864c3fae9db2b81bfd6621'
    'solutions/AvailabilityQuery/CandidateBookingContractService.cs' = '6457424486fd69e4018340053cd1d259e6a7914acc7f3ac0f756fc78656668c3'
    'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html' = '5b04b546afd835f798c6b1cd0a4b8ba876f27df97573c6c91060aeb200ce6324'
    'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js' = 'de47a76594281b84ae56005fd1227d4de209a77cea903eeab1d96cbf107703a6'
    'tests/BookingPersistence/BookingBridge.cs' = 'c5a76570613c7563a802838e01b81ccba841e2dd01824bc7f5ac6103162b0b3a'
    'tests/BookingPersistence/IntegratedCalendarBooking.cs' = '9dfc85a70f9b58b41a6c49a661d978437420abdf5a4dd24ae0b5c86cc4e68474'
    'tests/BookingPersistence/Program.cs' = 'f6964f81217ef09bbd83b79fb8480a9100dfc9790f1764390f3f5d2248a3d5b2'
    'tests/CandidateConsoleBookingApi.test.cjs' = '24a3e0e31080046ac0c08c49276ae4efad400ddbd5d3faa363044ccff1181ecd'
}
$expectedHistoricalPins = [ordered]@{
    'docs/RELEASE_INPUT_MANIFEST.json' = 'e0a1e4f1a68cb692d213d219f399eac7bdce722f5bbde838b9e80007c95217da'
    'docs/ROLLBACK_MANIFEST.json' = '96d95cae88a4a39e9459d8054a3e2ed0e9cd846241dea1c5411c4045f720a80a'
    'docs/CANDIDATE_ROUND1_1.0.13_RELEASE_MANIFEST.json' = '469721af595b6d22364cabd63c61d06ecaaee0c60b059a3e60d84ac80e3557e3'
    'scripts/Build-BsoRsPortableSolution.ps1' = 'a4fdbb605245b96a03c9b14791e14f1fcd610b7bdc0c31c09070b70d01c13be2'
    'solutions/Other/Solution.xml' = '1b20be566b053a736bf9cd78b26fe6cd3c218ee850452ed958f085c19bc24473'
}
$expectedAllowedRoots = @(
    'solutions/BookingRuntimeMetadata',
    'solutions/AvailabilityQuery',
    'solutions/CandidateCore',
    'solutions/CandidateCorePackage',
    'solutions/Other',
    'solutions/customapis',
    'solutions/pluginpackages'
)
$expectedPins = [ordered]@{
    Pr48 = '3052cabcb032c3231e811e3e1fa083ebabd394e0'
    Pr46 = 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8'
    Main = '58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba'
    Pr48ManifestSha256 = 'c317d5c155c576ba69df507b84892b67156bf8ab68f12fcb625d0e04f802f960'
}

function Add-Blocker {
    param([Parameter(Mandatory)][string]$Code, [Parameter(Mandatory)][string]$Message)
    $script:blockers.Add([ordered]@{ code = $Code; message = $Message })
}

function Get-Sha256 {
    param([Parameter(Mandatory)][string]$Path)
    $stream = [IO.File]::OpenRead($Path)
    try {
        return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)).ToLowerInvariant()
    } finally {
        $stream.Dispose()
    }
}

function Test-ContainedPath {
    param(
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$RelativePath
    )
    if ([IO.Path]::IsPathRooted($RelativePath) -or
        $RelativePath -match '(^|[\\/])\.\.([\\/]|$)' -or
        $RelativePath.Contains(':')) {
        return $false
    }
    $fullRoot = [IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar) +
        [IO.Path]::DirectorySeparatorChar
    $fullPath = [IO.Path]::GetFullPath((Join-Path $Root $RelativePath))
    return $fullPath.StartsWith($fullRoot, [StringComparison]::OrdinalIgnoreCase)
}

function Test-NoReparsePoint {
    param([Parameter(Mandatory)][string]$FullPath)
    $current = [IO.Path]::GetFullPath($FullPath)
    while (-not [string]::IsNullOrWhiteSpace($current)) {
        if ((Test-Path -LiteralPath $current) -and
            (Get-Item -LiteralPath $current -Force).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
            return $false
        }
        $parent = Split-Path -Parent $current
        if ([string]::Equals($current, $parent, [StringComparison]::OrdinalIgnoreCase)) { break }
        $current = $parent
    }
    return $true
}

function Read-JsonFile {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Description)
    try {
        return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -AsHashtable
    } catch {
        Add-Blocker 'INVALID_JSON' "$Description is not valid JSON."
        return $null
    }
}

function Test-CombinedSourceManifest {
        param([Parameter(Mandatory)][hashtable]$Combined, [Parameter(Mandatory)][string]$Root)
        $errors = [Collections.Generic.List[object]]::new()
        $roots = @(
            'solutions/AvailabilityQuery',
            'solutions/CandidateCore',
            'tests/BookingPersistence',
            'tests/BookingTransport',
            'tests/RuntimeApiComposition',
            'tests/RuntimeCombined',
            'tests/RuntimeDispatcher',
            'tests/RuntimeEvidence',
            'tests/RuntimeGraphConnector',
            'tests/RuntimeManualReservation',
            'tests/RuntimeRecovery',
            'tests/RuntimeReferenceProvenance',
            'tests/RuntimeReservation',
            'tests/RuntimeSnapshot',
            'tests/RuntimeStage2Combined',
            'tests/RuntimeStage2Core',
            'tests/RuntimeWorkerComposition'
        )
        $extraFiles = @(
            'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json',
            'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html',
            'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js',
            'tests/AvailabilityQueryOfflineBridge/JavaScriptSerializerShim.cs',
            'tests/CandidateConsoleBookingApi.test.cjs',
            'tests/CandidateConsoleBookingContext.test.cjs',
            'tests/RuntimeStage2Combined/README.md',
            'tests/RuntimeStage2Console.test.cjs',
            'tests/RuntimeWorkerComposition/README.md'
        )
        if ($Combined.manifestVersion -ne 1 -or
            $Combined.status -cne 'OFFLINE_SOURCE_ONLY_NOT_APPROVED' -or
            $Combined.deploymentEligible -ne $false -or
            $Combined.pr48Baseline -cne '3052cabcb032c3231e811e3e1fa083ebabd394e0' -or
            $Combined.pr46Dependency -cne 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8' -or
            [string]::Join('|', @($Combined.sourceRoots)) -cne [string]::Join('|', $roots) -or
            [string]::Join('|', @($Combined.extraFiles)) -cne [string]::Join('|', $extraFiles)) {
            $errors.Add(@{ code = 'COMBINED_MANIFEST_IDENTITY_INVALID'; message = 'Combined source identity, status, scope or historical baseline changed.' })
        }
        $expectedPaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($path in $extraFiles) { $null = $expectedPaths.Add($path) }
        foreach ($rootPath in $roots) {
            $directory = Join-Path $Root $rootPath
            if (-not (Test-Path -LiteralPath $directory -PathType Container) -or
                -not (Test-NoReparsePoint -FullPath $directory)) {
                $errors.Add(@{ code = 'COMBINED_SOURCE_ROOT_MISSING'; message = "Combined source root missing or unsafe: $rootPath" })
                continue
            }
            foreach ($file in @(Get-ChildItem -LiteralPath $directory -File -Recurse)) {
                $relative = [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
                if ($relative -match '(^|/)(bin|obj)/' -or $relative -notmatch '\.(cs|csproj)$') { continue }
                if (-not (Test-NoReparsePoint -FullPath $file.FullName)) {
                    $errors.Add(@{ code = 'COMBINED_SOURCE_UNSAFE'; message = "Combined source path is unsafe: $relative" })
                    continue
                }
                $null = $expectedPaths.Add($relative)
            }
        }
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($file in @($Combined.files)) {
            $path = [string]$file.path
            if (-not $seen.Add($path) -or -not $expectedPaths.Contains($path) -or
                -not (Test-ContainedPath -Root $Root -RelativePath $path)) {
                $errors.Add(@{ code = 'COMBINED_SOURCE_SET_CHANGED'; message = "Unexpected, duplicate or unsafe combined source path: $path" })
                continue
            }
            $fullPath = Join-Path $Root $path
            if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf) -or
                -not (Test-NoReparsePoint -FullPath $fullPath)) {
                $errors.Add(@{ code = 'COMBINED_SOURCE_MISSING'; message = "Combined source missing or unsafe: $path" })
            } elseif ([string]$file.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
                (Get-Sha256 -Path $fullPath) -cne [string]$file.sha256) {
                $errors.Add(@{ code = 'COMBINED_SOURCE_HASH_MISMATCH'; message = "Combined source hash differs: $path" })
            }
        }
        foreach ($path in $expectedPaths) {
            if (-not $seen.Contains($path)) {
                $errors.Add(@{ code = 'COMBINED_SOURCE_SET_CHANGED'; message = "Combined source path is not pinned: $path" })
            }
        }
        return @($errors)
    }

function Test-OfflineSchemaDrift {
    param([Parameter(Mandatory)][hashtable]$Blocker, [AllowNull()][hashtable]$Manifest)
    return ($Blocker.code -ceq 'SCHEMA_HASH_MISMATCH' -and
        $null -ne $Manifest -and
        $Manifest.schemaProposal.path -ceq 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json' -and
        $Manifest.schemaProposal.sha256 -ceq '5d6693056f47636680b277e507b991f1683cb66a184948d1108fd13346b90820')
}

function Test-SchemaNames {
    param([Parameter(Mandatory)][hashtable]$Schema)

    $existingNames = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($component in @($Schema.existingComponents)) {
        if ($component.logicalName) { $null = $existingNames.Add([string]$component.logicalName) }
    }

    $proposedNames = [Collections.Generic.List[string]]::new()
    foreach ($table in @($Schema.tables)) {
        if (-not ([string]$table.logicalName -match '^os_sr_[a-z][a-z0-9_]*$')) {
            Add-Blocker 'INVALID_SCHEMA_NAME' "Schema table name is outside the proposed namespace: $($table.logicalName)"
        }
        if ([string]$table.status -eq 'NEW_PROPOSAL_ONLY') {
            $proposedNames.Add([string]$table.logicalName)
            if ($existingNames.Contains([string]$table.logicalName)) {
                Add-Blocker 'SCHEMA_NAME_COLLISION' "A proposed table name collides with an existing component: $($table.logicalName)"
            }
        }

        $fieldNames = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($column in @($table.columns)) {
            $columnName = [string]$column.logicalName
            if (-not ($columnName -match '^os_sr_[a-z][a-z0-9_]*$')) {
                Add-Blocker 'INVALID_SCHEMA_NAME' "Schema column name is outside the proposed namespace: $columnName"
            }
            if (-not $fieldNames.Add($columnName)) {
                Add-Blocker 'SCHEMA_NAME_COLLISION' "Duplicate column name in $($table.logicalName): $columnName"
            }
        }
        foreach ($key in @($table.keys)) {
            $keyName = [string]$key.logicalName
            if (-not ($keyName -match '^os_sr_[a-z][a-z0-9_]*$')) {
                Add-Blocker 'INVALID_SCHEMA_NAME' "Schema key name is outside the proposed namespace: $keyName"
            }
            $proposedNames.Add($keyName)
        }
    }

    foreach ($api in @($Schema.interfaces.proposedTypedOperations)) {
        $proposedNames.Add([string]$api.name)
    }
    foreach ($step in @($Schema.interfaces.proposedPluginSteps)) {
        $proposedNames.Add([string]$step.name)
    }
    foreach ($name in $proposedNames) {
        if (-not ($name -match '^os_sr_[a-z][a-z0-9_]*$')) {
            Add-Blocker 'INVALID_SCHEMA_NAME' "Proposed component name is outside the namespace: $name"
        }
        if ($existingNames.Contains($name)) {
            Add-Blocker 'SCHEMA_NAME_COLLISION' "Proposed name collides with an existing component: $name"
        }
    }
    $duplicates = @($proposedNames | Group-Object { $_.ToLowerInvariant() } | Where-Object Count -gt 1)
    foreach ($duplicate in $duplicates) {
        Add-Blocker 'SCHEMA_NAME_COLLISION' "Duplicate proposed component name: $($duplicate.Name)"
    }
}

if (-not (Test-Path -LiteralPath $candidateManifestPath -PathType Leaf)) {
    Add-Blocker 'CANDIDATE_MANIFEST_MISSING' 'The checked-in Runtime E release-candidate manifest is missing.'
}
if (-not (Test-Path -LiteralPath $schemaProposalPath -PathType Leaf)) {
    Add-Blocker 'SCHEMA_PROPOSAL_MISSING' 'The checked-in Runtime E schema proposal is missing.'
}

$manifest = if (Test-Path -LiteralPath $candidateManifestPath -PathType Leaf) {
    Read-JsonFile -Path $candidateManifestPath -Description 'Runtime E candidate manifest'
} else { $null }
$schema = if (Test-Path -LiteralPath $schemaProposalPath -PathType Leaf) {
    Read-JsonFile -Path $schemaProposalPath -Description 'Runtime E schema proposal'
} else { $null }

if ($null -ne $manifest) {
    if ($manifest.manifestVersion -ne 1 -or
        $manifest.candidate -cne 'P0_RUNTIME_E_BOOKING_SOURCE_CANDIDATE') {
        Add-Blocker 'MANIFEST_IDENTITY_INVALID' 'The Runtime E candidate manifest identity/version is unsupported.'
    }
    if ($manifest.sourceProvenance.pr48Baseline -cne $expectedPins.Pr48 -or
        $manifest.sourceProvenance.pr46Dependency -cne $expectedPins.Pr46 -or
        $manifest.sourceProvenance.taskBranchBase -cne $expectedPins.Main -or
        $manifest.sourceProvenance.pr48SourceCandidateManifest.sha256 -cne $expectedPins.Pr48ManifestSha256) {
        Add-Blocker 'SOURCE_PROVENANCE_PIN_CHANGED' 'The exact PR48/PR46/main provenance pin changed.'
    }
    if ($manifest.deploymentEligible -ne $false -or
        $manifest.status -cne 'BLOCKED_APPROVED_INPUTS_MISSING' -or
        $manifest.packageBuilt -ne $false -or
        $manifest.candidateOutput.deploymentEligible -ne $false -or
        $manifest.candidateOutput.dataverseSolutionExportBuilt -ne $false -or
        $manifest.candidateOutput.managedPackageBuilt -ne $false -or
        $manifest.candidateOutput.sourceBundleBuilt -ne $false -or
        $manifest.candidateOutput.deploymentOrPublishAllowed -ne $false -or
        $manifest.runtimeGates.productionBookingEnabled -ne $false -or
        $manifest.runtimeGates.isOperational -ne $false -or
        $manifest.runtimeGates.manualScheduling -cne 'UNCHANGED' -or
        $manifest.runtimeGates.b1 -cne 'UNRESOLVED' -or
        $manifest.runtimeGates.b2 -cne 'UNRESOLVED' -or
        $manifest.runtimeGates.bsOPrivilegesChanged -ne $false -or
        $manifest.runtimeGates.flowRegistrationChanged -ne $false -or
        $manifest.runtimeGates.connectorIdentityVerified -ne $false) {
        Add-Blocker 'FAIL_CLOSED_ENABLEMENT' 'Candidate manifest changes an explicitly disabled or unresolved runtime gate.'
    }
    if ([string]::Join('|', @($manifest.allowedRepositoryRoots)) -cne
        [string]::Join('|', $expectedAllowedRoots)) {
        Add-Blocker 'ALLOWED_ROOTS_CHANGED' 'The candidate manifest allowed-root list differs from the fixed source allowlist.'
    }
    $manifestIds = @($manifest.requiredInputHandoffs | ForEach-Object { [string]$_.id })
    if ([string]::Join('|', @($manifestIds | Sort-Object -Unique)) -cne
        [string]::Join('|', @($requiredIds | Sort-Object -Unique)) -or
        $manifestIds.Count -ne $requiredIds.Count) {
        Add-Blocker 'INPUT_SET_CHANGED' 'The candidate manifest required-input set differs from the fixed handoff contract.'
    }
    foreach ($handoff in @($manifest.requiredInputHandoffs)) {
        if (-not $expectedInputStates.ContainsKey([string]$handoff.id) -or
            [string]$handoff.kind -cne [string]$expectedKinds[[string]$handoff.id] -or
            [string]$handoff.status -cne [string]$expectedInputStates[[string]$handoff.id] -or
            $null -ne $handoff.path -or $null -ne $handoff.sha256 -or
            (($handoff.Keys -contains 'approvalEvidencePath') -and
                $null -ne $handoff.approvalEvidencePath) -or
            $null -ne $handoff.approvalEvidenceSha256) {
            Add-Blocker 'HANDOFF_PLACEHOLDER_CHANGED' 'Checked-in handoff entries must remain explicit unresolved placeholders.'
        }
    }
    if ($manifest.schemaProposal.path -cne 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json' -or
        $manifest.schemaProposal.sha256 -cne '5d6693056f47636680b277e507b991f1683cb66a184948d1108fd13346b90820') {
        Add-Blocker 'SCHEMA_HISTORICAL_PIN_CHANGED' 'The historical schema proposal path or SHA-256 pin changed.'
    }
    if (Test-Path -LiteralPath $schemaProposalPath -PathType Leaf) {
        $actualSchemaHash = Get-Sha256 -Path $schemaProposalPath
        if ($actualSchemaHash -cne $manifest.schemaProposal.sha256 -or
            $manifest.schemaProposal.path -cne 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json') {
            Add-Blocker 'SCHEMA_HASH_MISMATCH' 'The schema proposal path or SHA-256 differs from the candidate manifest.'
        }
    }
    if ($null -ne $schema) { Test-SchemaNames -Schema $schema }

    $dependencyPaths = @($manifest.sourceDependencies | ForEach-Object { [string]$_.path })
    if ($dependencyPaths.Count -ne $expectedSourceDependencies.Count -or
        [string]::Join('|', @($dependencyPaths | Sort-Object -Unique)) -cne
        [string]::Join('|', @($expectedSourceDependencies.Keys | Sort-Object))) {
        Add-Blocker 'SOURCE_DEPENDENCY_SET_CHANGED' 'Pinned PR48 dependency paths differ from the exact reviewed manifest.'
    }
    foreach ($dependency in @($manifest.sourceDependencies)) {
        if (-not $expectedSourceDependencies.Contains([string]$dependency.path) -or
            [string]$dependency.sha256 -cne [string]$expectedSourceDependencies[[string]$dependency.path]) {
            Add-Blocker 'SOURCE_DEPENDENCY_SET_CHANGED' 'A pinned PR48 dependency hash differs from the exact reviewed manifest.'
        }
        if (-not (Test-ContainedPath -Root $repositoryRoot -RelativePath ([string]$dependency.path))) {
            Add-Blocker 'UNSAFE_SOURCE_DEPENDENCY' 'A pinned source dependency escapes the repository root.'
            continue
        }
        $dependencyPath = Join-Path $repositoryRoot ([string]$dependency.path)
        if (-not (Test-Path -LiteralPath $dependencyPath -PathType Leaf)) {
            Add-Blocker 'SOURCE_DEPENDENCY_MISSING' "Pinned PR48 source dependency is absent: $($dependency.path)"
        } elseif ((Get-Sha256 -Path $dependencyPath) -cne $dependency.sha256) {
            Add-Blocker 'SOURCE_DEPENDENCY_HASH_MISMATCH' "Pinned PR48 source dependency hash differs: $($dependency.path)"
        }
    }

    if ($manifest.sourceProvenance.pr48SourceCandidateManifest.path -cne
        'docs/P0_BOOKING_SOURCE_CANDIDATE_MANIFEST.json') {
        Add-Blocker 'SOURCE_PROVENANCE_PIN_CHANGED' 'The PR48 source-candidate manifest path changed.'
    }
    $pr48ManifestPath = Join-Path $repositoryRoot 'docs/P0_BOOKING_SOURCE_CANDIDATE_MANIFEST.json'
    if (-not (Test-Path -LiteralPath $pr48ManifestPath -PathType Leaf)) {
        Add-Blocker 'PR48_SOURCE_PIN_MISSING' 'The exact PR48 source-candidate manifest is not present on this branch.'
    } elseif ((Get-Sha256 -Path $pr48ManifestPath) -cne $expectedPins.Pr48ManifestSha256) {
        Add-Blocker 'PR48_SOURCE_PIN_HASH_MISMATCH' 'The PR48 source-candidate manifest does not match the pinned exact baseline.'
    } else {
        $pr48Manifest = Read-JsonFile -Path $pr48ManifestPath -Description 'PR48 source-candidate manifest'
        if ($null -ne $pr48Manifest) {
            foreach ($file in @($pr48Manifest.files)) {
                $sourcePath = Join-Path $repositoryRoot ([string]$file.path)
                if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
                    Add-Blocker 'PR48_INCREMENTAL_SOURCE_MISSING' "Pinned PR48 incremental source is absent: $($file.path)"
                } elseif ((Get-Sha256 -Path $sourcePath) -cne $file.sha256) {
                    Add-Blocker 'PR48_INCREMENTAL_SOURCE_HASH_MISMATCH' "Pinned PR48 incremental source hash differs: $($file.path)"
                }
            }
        }
    }

    $historicalPaths = @($manifest.historicalPins | ForEach-Object { [string]$_.path })
    if ($historicalPaths.Count -ne $expectedHistoricalPins.Count -or
        [string]::Join('|', @($historicalPaths | Sort-Object -Unique)) -cne
        [string]::Join('|', @($expectedHistoricalPins.Keys | Sort-Object))) {
        Add-Blocker 'HISTORICAL_PIN_SET_CHANGED' 'Historical release pin paths differ from the fixed release boundary.'
    }
    foreach ($pin in @($manifest.historicalPins)) {
        if (-not $expectedHistoricalPins.Contains([string]$pin.path) -or
            [string]$pin.sha256 -cne [string]$expectedHistoricalPins[[string]$pin.path]) {
            Add-Blocker 'HISTORICAL_PIN_SET_CHANGED' 'A historical release hash differs from its fixed pin.'
        }
        $pinPath = Join-Path $repositoryRoot ([string]$pin.path)
        if (-not (Test-ContainedPath -Root $repositoryRoot -RelativePath ([string]$pin.path))) {
            Add-Blocker 'UNSAFE_HISTORICAL_PIN' 'A historical pin escapes the repository root.'
        } elseif (-not (Test-Path -LiteralPath $pinPath -PathType Leaf)) {
            Add-Blocker 'HISTORICAL_PIN_MISSING' "A protected historical release input is absent: $($pin.path)"
        } elseif ((Get-Sha256 -Path $pinPath) -cne $pin.sha256) {
            Add-Blocker 'HISTORICAL_PIN_DRIFT' "A protected historical release input changed: $($pin.path)"
        }
    }
}

if ($OfflineCombinedSource -or [string]::IsNullOrWhiteSpace($InputManifestPath)) {
    Add-Blocker 'INPUT_HANDOFF_MISSING' 'No externally approved input handoff was supplied.'
} else {
    try {
        $fullHandoffPath = [IO.Path]::GetFullPath($InputManifestPath)
        $repoPrefix = [IO.Path]::GetFullPath($repositoryRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) +
            [IO.Path]::DirectorySeparatorChar
        if ($fullHandoffPath.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase)) {
            Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Handoff manifest must remain outside the repository.'
        } elseif (-not (Test-Path -LiteralPath $fullHandoffPath -PathType Leaf)) {
            Add-Blocker 'INPUT_HANDOFF_MISSING' 'The external input handoff file does not exist.'
        } elseif (-not (Test-NoReparsePoint -FullPath $fullHandoffPath)) {
            Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Handoff manifest must not be a reparse point.'
        } else {
            $handoff = Read-JsonFile -Path $fullHandoffPath -Description 'External approved input handoff'
            if ($null -ne $handoff) {
                if ($handoff.handoffVersion -ne 1 -or
                    $handoff.sourceProvenance.pr48Commit -cne $expectedPins.Pr48 -or
                    $handoff.sourceProvenance.pr46Commit -cne $expectedPins.Pr46) {
                    Add-Blocker 'HANDOFF_PROVENANCE_MISMATCH' 'External input handoff does not bind to the pinned source baseline.'
                }
                $inputRoot = [string]$handoff.inputRoot
                if ([string]::IsNullOrWhiteSpace($inputRoot) -or
                    -not [IO.Path]::IsPathRooted($inputRoot) -or
                    -not (Test-Path -LiteralPath $inputRoot -PathType Container)) {
                    Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Handoff inputRoot must be an existing absolute directory outside the repository.'
                } else {
                    $fullInputRoot = [IO.Path]::GetFullPath($inputRoot)
                    if ($fullInputRoot.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase) -or
                        -not (Test-NoReparsePoint -FullPath $fullInputRoot)) {
                        Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Handoff inputRoot is inside the repository or traverses a reparse point.'
                    }
                    $items = @($handoff.items)
                    [long]$totalInputBytes = 0
                    $ids = @($items | ForEach-Object { [string]$_.id })
                    if ([string]::Join('|', @($ids | Sort-Object -Unique)) -cne
                        [string]::Join('|', @($requiredIds | Sort-Object -Unique)) -or
                        $ids.Count -ne $requiredIds.Count) {
                        Add-Blocker 'INPUT_SET_CHANGED' 'External handoff item IDs must exactly match the required input set.'
                    }
                    foreach ($item in $items) {
                        if (-not $expectedKinds.ContainsKey([string]$item.id) -or
                            [string]$item.kind -cne [string]$expectedKinds[[string]$item.id]) {
                            Add-Blocker 'INPUT_KIND_MISMATCH' "Required input kind does not match the fixed handoff contract: $($item.id)"
                        }
                        if ([string]$item.status -cne 'APPROVED' -or
                            [string]$item.approvalEvidenceSha256 -notmatch '^[0-9a-f]{64}$') {
                            Add-Blocker 'INPUT_NOT_APPROVED' "Required input is not accompanied by approved evidence: $($item.id)"
                        } else {
                            $approvalPath = [string]$item.approvalEvidencePath
                            if ([string]::IsNullOrWhiteSpace($approvalPath) -or
                                -not (Test-ContainedPath -Root $fullInputRoot -RelativePath $approvalPath)) {
                                Add-Blocker 'INPUT_APPROVAL_EVIDENCE_MISSING' "Approval evidence path is missing or unsafe: $($item.id)"
                            } else {
                                $fullApprovalPath = [IO.Path]::GetFullPath((Join-Path $fullInputRoot $approvalPath))
                                if (-not (Test-Path -LiteralPath $fullApprovalPath -PathType Leaf) -or
                                    -not (Test-NoReparsePoint -FullPath $fullApprovalPath)) {
                                    Add-Blocker 'INPUT_APPROVAL_EVIDENCE_MISSING' "Approval evidence file is missing or unsafe: $($item.id)"
                                } elseif ((Get-Item -LiteralPath $fullApprovalPath).Length -gt 10MB) {
                                    Add-Blocker 'INPUT_APPROVAL_EVIDENCE_TOO_LARGE' "Approval evidence exceeds the 10 MiB limit: $($item.id)"
                                } elseif ((Get-Sha256 -Path $fullApprovalPath) -cne [string]$item.approvalEvidenceSha256) {
                                    Add-Blocker 'INPUT_APPROVAL_EVIDENCE_HASH_MISMATCH' "Approval evidence SHA-256 does not match the handoff: $($item.id)"
                                }
                            }
                        }
                        $relativePath = [string]$item.path
                        if (-not (Test-ContainedPath -Root $fullInputRoot -RelativePath $relativePath)) {
                            Add-Blocker 'UNSAFE_INPUT_PATH' "Input escapes its approved root: $($item.id)"
                            continue
                        }
                        $inputPath = [IO.Path]::GetFullPath((Join-Path $fullInputRoot $relativePath))
                        if (-not (Test-Path -LiteralPath $inputPath -PathType Leaf)) {
                            Add-Blocker 'INPUT_FILE_MISSING' "Required handoff file is missing: $($item.id)"
                            continue
                        }
                        if (-not (Test-NoReparsePoint -FullPath $inputPath)) {
                            Add-Blocker 'UNSAFE_INPUT_PATH' "Input path traverses a reparse point: $($item.id)"
                            continue
                        }
                        $inputLength = (Get-Item -LiteralPath $inputPath).Length
                        if ($inputLength -gt 100MB) {
                            Add-Blocker 'INPUT_TOO_LARGE' "Input exceeds the 100 MiB source-bundle limit: $($item.id)"
                            continue
                        }
                        $totalInputBytes += $inputLength
                        if ($totalInputBytes -gt 500MB) {
                            Add-Blocker 'INPUTS_TOO_LARGE' 'Inputs exceed the 500 MiB source-bundle limit.'
                            continue
                        }
                        if ([string]$item.sha256 -notmatch '^[0-9a-f]{64}$') {
                            Add-Blocker 'INPUT_HASH_INVALID' "Input SHA-256 is missing or malformed: $($item.id)"
                            continue
                        }
                        $actualInputHash = Get-Sha256 -Path $inputPath
                        if ($actualInputHash -cne [string]$item.sha256) {
                            Add-Blocker 'INPUT_HASH_MISMATCH' "Input SHA-256 does not match the handoff: $($item.id)"
                            continue
                        }
                        $verifiedInputs.Add([ordered]@{
                            id = [string]$item.id
                            path = $relativePath
                            sha256 = $actualInputHash
                        })
                    }
                }
            }
        }
    } catch {
        Add-Blocker 'HANDOFF_INVALID' "External handoff could not be safely resolved: $($_.Exception.GetType().Name)"
    }
}

if ($OfflineCombinedSource) {
    $liveBlockers = @($blockers)
    $offlineBlockers = [Collections.Generic.List[object]]::new()
    foreach ($blocker in $liveBlockers) {
        # A newer proposal is checked against the separate offline inventory below;
        # never treat a changed historical path or pin as ordinary source drift.
        if (Test-OfflineSchemaDrift -Blocker $blocker -Manifest $manifest) {
            continue
        }
        if ($blocker.code -cnotin @('SOURCE_DEPENDENCY_HASH_MISMATCH',
                'PR48_INCREMENTAL_SOURCE_HASH_MISMATCH', 'INPUT_HANDOFF_MISSING')) {
            $offlineBlockers.Add($blocker)
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($InputManifestPath)) {
        $offlineBlockers.Add(@{ code = 'COMBINED_HANDOFF_NOT_ALLOWED'; message = 'Offline provenance does not validate or approve external handoffs.' })
    }
    if ($null -ne $manifest -and
        (-not $manifest.ContainsKey('combinedSourceProvenance') -or
         $null -eq $manifest.combinedSourceProvenance -or
         $manifest.combinedSourceProvenance.path -cne 'docs/P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json' -or
         $manifest.combinedSourceProvenance.status -cne 'OFFLINE_SOURCE_ONLY_NOT_APPROVED')) {
        $offlineBlockers.Add(@{ code = 'COMBINED_MANIFEST_IDENTITY_INVALID'; message = 'Combined source manifest reference or status changed.' })
    }
    $combinedPath = Join-Path $repositoryRoot 'docs/P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json'
    if (-not (Test-Path -LiteralPath $combinedPath -PathType Leaf)) {
        $offlineBlockers.Add(@{ code = 'COMBINED_MANIFEST_MISSING'; message = 'The combined source manifest is missing.' })
    } else {
        $combined = Read-JsonFile -Path $combinedPath -Description 'Combined source manifest'
        if ($null -eq $combined) {
            $offlineBlockers.Add(@{ code = 'COMBINED_MANIFEST_INVALID'; message = 'The combined source manifest is not valid JSON.' })
        } else {
            foreach ($combinedError in @(Test-CombinedSourceManifest -Combined $combined -Root $repositoryRoot)) {
                $offlineBlockers.Add($combinedError)
            }
        }
    }
    $result = [ordered]@{
        result = if ($offlineBlockers.Count -eq 0) { 'COMBINED_SOURCE_PROVENANCE_PASSED' } else { 'COMBINED_SOURCE_PROVENANCE_BLOCKED' }
        deploymentEligible = $false
        dataverseSolutionExportBuilt = $false
        managedPackageBuilt = $false
        sourceBundleBuilt = $false
        blockers = @($offlineBlockers)
        liveValidationResult = 'SOURCE_CANDIDATE_BLOCKED'
        liveBlockers = $liveBlockers
    }
    $result | ConvertTo-Json -Depth 12 -Compress
    if ($offlineBlockers.Count -gt 0) { exit 1 }
    exit 0
}

$result = [ordered]@{
    result = if ($blockers.Count -eq 0) { 'SOURCE_CANDIDATE_VALIDATION_PASSED' } else { 'SOURCE_CANDIDATE_BLOCKED' }
    deploymentEligible = $false
    dataverseSolutionExportBuilt = $false
    managedPackageBuilt = $false
    sourceBundleBuilt = $false
    blockers = @($blockers)
    verifiedInputCount = $verifiedInputs.Count
    verifiedInputs = @($verifiedInputs)
}
$result | ConvertTo-Json -Depth 12 -Compress
if ($blockers.Count -gt 0) { exit 1 }
exit 0
