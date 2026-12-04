#requires -Version 7.4
[CmdletBinding()]
param(
    [string]$InputManifestPath,
    [ValidateSet('APPROVED_RELEASE', 'SYNTHETIC_OFFLINE')]
    [string]$Mode = 'APPROVED_RELEASE'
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
    'approved-runtime-configuration',
    'integration-source-inventory',
    'console-offline-stage'
)
$expectedKinds = @{
    'complete-source-overlay' = 'exact-pr48-runtime-source'
    'complete-unmanaged-export' = 'solution-export'
    'approved-booking-schema' = 'schema-metadata-export'
    'typed-api-plugin-metadata' = 'custom-api-plugin-step-export'
    'worker-outbox-source' = 'approved-worker-orchestration-source'
    'connector-binding-evidence' = 'connector-identity-and-binding-evidence'
    'approved-runtime-configuration' = 'nonsecret-runtime-configuration'
    'integration-source-inventory' = 'pinned-b02-c02-c03-source-inventory'
    'console-offline-stage' = 'pr60-css-inclusive-offline-stage'
}
$expectedInputStates = @{
    'complete-source-overlay' = 'PINNED_DEPENDENCY_NOT_PRESENT_ON_MAIN_BASE'
    'complete-unmanaged-export' = 'MISSING_APPROVED_EXPORT'
    'approved-booking-schema' = 'PROPOSAL_ONLY_NOT_APPROVED_OR_EXPORTED'
    'typed-api-plugin-metadata' = 'NOT_PROVIDED_NOT_REGISTERED'
    'worker-outbox-source' = 'NOT_PROVIDED'
    'connector-binding-evidence' = 'NOT_VERIFIED'
    'approved-runtime-configuration' = 'UNCONFIGURED'
    'integration-source-inventory' = 'PINNED_PEER_SOURCE_NOT_PRESENT_ON_MAIN_BASE'
    'console-offline-stage' = 'PINNED_STAGE_NOT_SUPPLIED'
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
    Pr54 = 'c38d81bbc56f623ca04cf0ee971786c14a1d2681'
    Pr58 = '28a9071c8d21c537605436c1d7d74b12a2f199bf'
    Pr60 = 'b7e167cf60e8de3959d429e520f9873c25a2f1c5'
    StageInventorySha256 = '14f47e81882b5c888ac09dcf84ab1c7634f717ebae7da501e418d7d9bfa9d8d8'
}
$expectedRecoverySource = [ordered]@{
    'solutions/CandidateCore/BookingRuntime/OutcomeReceiptRecovery.cs' = '8baa5bc316a556932a3e39f2b54a3de0c360732738a67f94d015d2557f57c69c'
}
$expectedRuntimeSources = [ordered]@{
    'solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs' = 'da70ea438940ceab41cdba45706c23dfb5c71febf31b8ce3b08a1f701cd58c7d'
    'docs/P0_RUNTIME_C.md' = '573febbdca46549750eca8da1c5abf50b5ea90b57d9c907df6144b553121d7c3'
    'docs/P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json' = 'cd9a6e7e89cecac4471801c98b490f3abfbafd4cb519916b0ec423211a00ccf9'
    'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json' = '238f2ccfd7fd271f2a35b80d81772a1f62ec28464bb05a69f0eef425b85ec479'
    'solutions/CandidateCore/BookingRuntime/DispatcherBookingCommands.cs' = '5de6274053f53e06a82d22eb7ef618f0f83618a21949e39023cdd0b4f9a0e734'
    'solutions/CandidateCore/BookingRuntime/Stage2BookingTransaction.cs' = 'c7e9edc0078611c45e301e2a7d2c4544d91f77b3ef0f9f61cad1fd44ccd1dfab'
    'solutions/CandidateCore/BookingRuntime/DispatcherDataverseComposition.cs' = '9cfaabc83d8e50b14628c2e67a64b73eaf6b68caf978accd1c8eef60aeb47f8c'
    'solutions/CandidateCore/BookingRuntime/ReferenceSnapshot.cs' = 'ece5604c9b7673c7e918ada706b39e94765b938c60929cf366f17cdfe5a4e046'
    'solutions/AvailabilityQuery/BookingRuntime/ReferenceProvenance.cs' = 'c4ca59a75c87cf3174c7ae9fc5d76037d4d1538754dbe5ee08ec18c36f79535c'
    'tests/RuntimeSnapshot/Program.cs' = 'b0b51eae8dc57a7a986e3f4c7280b5dca69d13849329b9239e041e1da32e57c9'
    'tests/RuntimeCombined/Program.cs' = '5d53d8eabafb3579715dd098c11499d530839b0928eaf301609e434c5e0b1b43'
}
$expectedIntegrationSources = [ordered]@{}
foreach ($source in $expectedRecoverySource.GetEnumerator()) { $expectedIntegrationSources.Add($source.Key, $source.Value) }
foreach ($source in $expectedRuntimeSources.GetEnumerator()) { $expectedIntegrationSources.Add($source.Key, $source.Value) }
$expectedStageResources = [ordered]@{
    'candidate-console-availability.js' = 'a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a'
    'candidate-console-environment.js' = 'bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab'
    'candidate-console-policy.js' = '7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4'
    'candidate-console.css' = '28815d060d8db4037a8751b71ffc21adcd2f9248212e3ba51545860ce695e14b'
    'candidate-console.html' = '63cce58868b7a88809339a5d84b03b5bc7e99d06dfcd854862c8b5e09fa0ca22'
    'candidate-console.js' = '60e8224021eeee1e64b1eda1d8dd3b168c2765a96f203744d1b2cc5d24176ca2'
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

function Test-SourceMethodThrows {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$MethodName,
        [Parameter(Mandatory)][int]$ExpectedCount
    )
    $pattern = "\binternal\s+[^\r\n]+?\s+$([regex]::Escape($MethodName))\s*\([^)]*\)\s*\{(?<body>.*?)\r?\n\s*\}"
    $matches = [regex]::Matches($Source, $pattern, [Text.RegularExpressions.RegexOptions]::Singleline)
    if ($matches.Count -ne $ExpectedCount) { return $false }
    foreach ($match in $matches) {
        if ($match.Groups['body'].Value -notmatch '\bthrow\s+new\s+OperationError\s*\(') {
            return $false
        }
    }
    return $true
}

function Test-RuntimeFailClosedSources {
    param([Parameter(Mandatory)][string]$InputRoot)

    $availabilityPath = Join-Path $InputRoot 'source/solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs'
    if (Test-Path -LiteralPath $availabilityPath -PathType Leaf) {
        $availabilitySource = Get-Content -LiteralPath $availabilityPath -Raw
        if ($availabilitySource -notmatch 'public\s+bool\s+IsOperational\s*=>\s*false\s*;') {
            Add-Blocker 'FAIL_CLOSED_SOURCE_CHANGED' 'Pinned availability source does not keep IsOperational false.'
        }
    }
    $stage2Path = Join-Path $InputRoot 'source/solutions/CandidateCore/BookingRuntime/Stage2BookingTransaction.cs'
    if (Test-Path -LiteralPath $stage2Path -PathType Leaf) {
        $stage2Source = Get-Content -LiteralPath $stage2Path -Raw
        foreach ($method in @(
            @{ name = 'TryClaim'; count = 1 },
            @{ name = 'TryCheckpoint'; count = 2 },
            @{ name = 'BindEvidence'; count = 1 },
            @{ name = 'TryCommit'; count = 2 }
        )) {
            if (-not (Test-SourceMethodThrows -Source $stage2Source -MethodName $method.name -ExpectedCount $method.count)) {
                Add-Blocker 'FAIL_CLOSED_SOURCE_CHANGED' "Stage 2 method $($method.name) is not fail-closed in the pinned source."
            }
        }
    }
    $dispatcherPath = Join-Path $InputRoot 'source/solutions/CandidateCore/BookingRuntime/DispatcherBookingCommands.cs'
    if (Test-Path -LiteralPath $dispatcherPath -PathType Leaf) {
        $dispatcherSource = Get-Content -LiteralPath $dispatcherPath -Raw
        foreach ($methodName in @('RecordNonConfirmed', 'Confirm')) {
            if (-not (Test-SourceMethodThrows -Source $dispatcherSource -MethodName $methodName -ExpectedCount 1)) {
                Add-Blocker 'FAIL_CLOSED_SOURCE_CHANGED' "Terminal dispatch method $methodName is not fail-closed in the pinned source."
            }
        }
    }
}

function Test-SyntheticHandoff {
    param([Parameter(Mandatory)][string]$ManifestPath)

    $fullHandoffPath = [IO.Path]::GetFullPath($ManifestPath)
    $repoPrefix = [IO.Path]::GetFullPath($repositoryRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) +
        [IO.Path]::DirectorySeparatorChar
    if ($fullHandoffPath.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        -not (Test-NoReparsePoint -FullPath $fullHandoffPath)) {
        Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Synthetic handoff manifest must be outside the repository and must not traverse a reparse point.'
        return
    }
    if (-not (Test-Path -LiteralPath $fullHandoffPath -PathType Leaf)) {
        Add-Blocker 'INPUT_HANDOFF_MISSING' 'The external synthetic handoff manifest does not exist.'
        return
    }

    $handoff = Read-JsonFile -Path $fullHandoffPath -Description 'Synthetic offline input handoff'
    if ($null -eq $handoff) { return }
    if ($handoff.handoffVersion -ne 2 -or $handoff.mode -cne 'SYNTHETIC_OFFLINE' -or
        $handoff.sourceProvenance.pr48Commit -cne $expectedPins.Pr48 -or
        $handoff.sourceProvenance.pr46Commit -cne $expectedPins.Pr46 -or
        $handoff.sourceProvenance.pr54Commit -cne $expectedPins.Pr54 -or
        $handoff.sourceProvenance.pr58Commit -cne $expectedPins.Pr58 -or
        $handoff.sourceProvenance.pr60Commit -cne $expectedPins.Pr60) {
        Add-Blocker 'HANDOFF_PROVENANCE_MISMATCH' 'Synthetic handoff must bind the exact PR48/46/54/58/60 source pins.'
        return
    }
    $inputRoot = [string]$handoff.inputRoot
    if ([string]::IsNullOrWhiteSpace($inputRoot) -or
        -not [IO.Path]::IsPathRooted($inputRoot) -or
        -not (Test-Path -LiteralPath $inputRoot -PathType Container)) {
        Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Synthetic inputRoot must be an existing absolute directory outside the repository.'
        return
    }
    $fullInputRoot = [IO.Path]::GetFullPath($inputRoot)
    if ($fullInputRoot.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        -not (Test-NoReparsePoint -FullPath $fullInputRoot)) {
        Add-Blocker 'UNSAFE_HANDOFF_ROOT' 'Synthetic inputRoot is inside the repository or traverses a reparse point.'
        return
    }
    $expectedRootItems = @('console-stage', 'source', 'source-inventory.json', 'synthetic-fixture.json')
    $actualRootItems = @(Get-ChildItem -LiteralPath $fullInputRoot -Force | ForEach-Object Name | Sort-Object)
    if ([string]::Join('|', $actualRootItems) -cne [string]::Join('|', @($expectedRootItems | Sort-Object))) {
        Add-Blocker 'SYNTHETIC_INPUT_SET_MISMATCH' 'Synthetic input root must contain only the pinned source, console stage, inventory, and sanitized fixture.'
        return
    }

    $sourceInventoryPath = Join-Path $fullInputRoot 'source-inventory.json'
    if (-not (Test-Path -LiteralPath $sourceInventoryPath -PathType Leaf)) {
        Add-Blocker 'INTEGRATION_SOURCE_INVENTORY_MISSING' 'Pinned integration source inventory is missing.'
        return
    }
    if (-not (Test-NoReparsePoint -FullPath $sourceInventoryPath)) {
        Add-Blocker 'UNSAFE_INPUT_PATH' 'Integration source inventory traverses a reparse point.'
    }
    if ((Test-Path -LiteralPath $sourceInventoryPath -PathType Leaf) -and
        (Get-Item -LiteralPath $sourceInventoryPath).Length -gt 1MB) {
        Add-Blocker 'INPUT_TOO_LARGE' 'Integration source inventory exceeds the 1 MiB limit.'
        return
    }
    $sourceInventory = Read-JsonFile -Path $sourceInventoryPath -Description 'Pinned integration source inventory'
    if ($null -ne $sourceInventory) {
        $sourceInventoryHash = Get-Sha256 -Path $sourceInventoryPath
        $verifiedInputs.Add([ordered]@{
            id = 'source-inventory'
            path = 'source-inventory.json'
            sha256 = $sourceInventoryHash
        })
        if ($sourceInventory.version -ne 1 -or
            $sourceInventory.sourceProvenance.pr54Commit -cne $expectedPins.Pr54 -or
            $sourceInventory.sourceProvenance.pr58Commit -cne $expectedPins.Pr58 -or
            $sourceInventory.sourceProvenance.pr60Commit -cne $expectedPins.Pr60) {
            Add-Blocker 'INTEGRATION_SOURCE_PROVENANCE_MISMATCH' 'Integration source inventory does not bind to the exact peer commits.'
        }
        $sourceEntries = @($sourceInventory.files)
        $sourcePaths = @($sourceEntries | ForEach-Object { [string]$_.path })
        if ($sourcePaths.Count -ne $expectedIntegrationSources.Count -or
            [string]::Join('|', @($sourcePaths | Sort-Object -Unique)) -cne
            [string]::Join('|', @($expectedIntegrationSources.Keys | Sort-Object)) -or
            $sourcePaths.Count -ne @($sourcePaths | Select-Object -Unique).Count) {
            Add-Blocker 'INTEGRATION_SOURCE_SET_MISMATCH' 'Integration source inventory must contain the exact pinned file set with no duplicates or extras.'
        }
        foreach ($entry in $sourceEntries) {
            $relativeSourcePath = [string]$entry.path
            if (-not $expectedIntegrationSources.Contains($relativeSourcePath) -or
                [string]$entry.sha256 -cne [string]$expectedIntegrationSources[$relativeSourcePath]) {
                Add-Blocker 'INTEGRATION_SOURCE_PIN_MISMATCH' "Integration source pin differs from the reviewed contract: $relativeSourcePath"
                continue
            }
            $relativeInputPath = "source/$relativeSourcePath"
            if (-not (Test-ContainedPath -Root $fullInputRoot -RelativePath $relativeInputPath)) {
                Add-Blocker 'UNSAFE_INPUT_PATH' "Pinned integration source escapes the external input root: $relativeSourcePath"
                continue
            }
            $sourcePath = Join-Path $fullInputRoot $relativeInputPath
            if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
                Add-Blocker 'INTEGRATION_SOURCE_MISSING' "Pinned integration source is missing: $relativeSourcePath"
                continue
            }
            if (-not (Test-NoReparsePoint -FullPath $sourcePath)) {
                Add-Blocker 'UNSAFE_INPUT_PATH' "Pinned integration source traverses a reparse point: $relativeSourcePath"
                continue
            }
            if ((Get-Item -LiteralPath $sourcePath).Length -gt 100MB) {
                Add-Blocker 'INPUT_TOO_LARGE' "Pinned integration source exceeds the 100 MiB limit: $relativeSourcePath"
                continue
            }
            $sourceHash = Get-Sha256 -Path $sourcePath
            if ($sourceHash -cne [string]$expectedIntegrationSources[$relativeSourcePath]) {
                Add-Blocker 'INTEGRATION_SOURCE_HASH_MISMATCH' "Pinned integration source hash differs: $relativeSourcePath"
                continue
            }
            $verifiedInputs.Add([ordered]@{ id = "source:$relativeSourcePath"; path = $relativeInputPath; sha256 = $sourceHash })
        }
    }

    $sourceRoot = Join-Path $fullInputRoot 'source'
    if (Test-Path -LiteralPath $sourceRoot -PathType Container) {
        $actualSourceFiles = @(Get-ChildItem -LiteralPath $sourceRoot -File -Recurse -Force)
        $actualSourcePaths = @($actualSourceFiles | ForEach-Object {
            [IO.Path]::GetRelativePath($sourceRoot, $_.FullName).Replace('\', '/')
        })
        if ($actualSourcePaths.Count -ne $expectedIntegrationSources.Count -or
            [string]::Join('|', @($actualSourcePaths | Sort-Object -Unique)) -cne
            [string]::Join('|', @($expectedIntegrationSources.Keys | Sort-Object))) {
            Add-Blocker 'INTEGRATION_SOURCE_SET_MISMATCH' 'External source directory contains missing or extra files.'
        }
        $expectedSourceDirectories = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($sourcePath in $expectedIntegrationSources.Keys) {
            $parentPath = [IO.Path]::GetDirectoryName([string]$sourcePath).Replace('\', '/')
            while (-not [string]::IsNullOrWhiteSpace($parentPath)) {
                $null = $expectedSourceDirectories.Add($parentPath)
                $parentPath = [IO.Path]::GetDirectoryName($parentPath)
                if ($null -ne $parentPath) { $parentPath = $parentPath.Replace('\', '/') }
            }
        }
        $actualSourceDirectories = @(Get-ChildItem -LiteralPath $sourceRoot -Directory -Recurse -Force | ForEach-Object {
            [IO.Path]::GetRelativePath($sourceRoot, $_.FullName).Replace('\', '/')
        })
        if ($actualSourceDirectories.Count -ne $expectedSourceDirectories.Count -or
            [string]::Join('|', @($actualSourceDirectories | Sort-Object -Unique)) -cne
            [string]::Join('|', @($expectedSourceDirectories | Sort-Object))) {
            Add-Blocker 'INTEGRATION_SOURCE_SET_MISMATCH' 'External source directory contains unexpected or missing directories.'
        }
        foreach ($sourceItem in @(Get-ChildItem -LiteralPath $sourceRoot -Recurse -Force)) {
            if (-not (Test-NoReparsePoint -FullPath $sourceItem.FullName)) {
                Add-Blocker 'UNSAFE_INPUT_PATH' 'External source directory contains a reparse point.'
                break
            }
        }
    }
    Test-RuntimeFailClosedSources -InputRoot $fullInputRoot

    $stageRoot = Join-Path $fullInputRoot 'console-stage'
    $expectedStageFiles = @('inventory.json') + @($expectedStageResources.Keys)
    if (-not (Test-Path -LiteralPath $stageRoot -PathType Container) -or
        -not (Test-NoReparsePoint -FullPath $stageRoot)) {
        Add-Blocker 'CONSOLE_STAGE_MISSING' 'The PR60 offline stage directory is missing or unsafe.'
    } else {
        $stageItems = @(Get-ChildItem -LiteralPath $stageRoot -Force)
        $stageFileNames = @($stageItems | ForEach-Object Name)
        if ($stageFileNames.Count -ne $expectedStageFiles.Count -or
            [string]::Join('|', @($stageFileNames | Sort-Object -Unique)) -cne
            [string]::Join('|', @($expectedStageFiles | Sort-Object)) -or
            @($stageItems | Where-Object { $_.PSIsContainer }).Count -gt 0) {
            $missingStageFiles = @($expectedStageFiles | Where-Object { $_ -notin $stageFileNames })
            $extraStageFiles = @($stageFileNames | Where-Object { $_ -notin $expectedStageFiles })
            if ($missingStageFiles.Count -gt 0) {
                Add-Blocker 'CONSOLE_STAGE_RESOURCE_MISSING' "PR60 stage resources are missing: $($missingStageFiles -join ', ')"
            }
            if ($extraStageFiles.Count -gt 0) {
                Add-Blocker 'CONSOLE_STAGE_RESOURCE_EXTRA' "PR60 stage contains unpinned resources: $($extraStageFiles -join ', ')"
            }
        }
        foreach ($stageItem in $stageItems) {
            if (-not (Test-NoReparsePoint -FullPath $stageItem.FullName)) {
                Add-Blocker 'UNSAFE_INPUT_PATH' 'PR60 stage contains a reparse point.'
            }
        }
        $inventoryPath = Join-Path $stageRoot 'inventory.json'
        if ((Test-Path -LiteralPath $inventoryPath -PathType Leaf) -and
            (Test-NoReparsePoint -FullPath $inventoryPath)) {
            $inventoryHash = Get-Sha256 -Path $inventoryPath
            if ($inventoryHash -cne $expectedPins.StageInventorySha256 -or
                [string]$handoff.consoleStageInventorySha256 -cne $expectedPins.StageInventorySha256) {
                Add-Blocker 'CONSOLE_STAGE_INVENTORY_HASH_MISMATCH' 'PR60 stage inventory hash differs from the pinned six-resource inventory.'
            }
            $inventory = Read-JsonFile -Path $inventoryPath -Description 'PR60 CSS-inclusive console stage inventory'
            if ($null -ne $inventory) {
                $resourceEntries = @($inventory.resources)
                $resourcePaths = @($resourceEntries | ForEach-Object { [string]$_.path })
                if ($inventory.classification -cne 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE' -or
                    $resourcePaths.Count -ne $expectedStageResources.Count -or
                    [string]::Join('|', @($resourcePaths | Sort-Object -Unique)) -cne
                    [string]::Join('|', @($expectedStageResources.Keys | Sort-Object)) -or
                    $resourcePaths.Count -ne @($resourcePaths | Select-Object -Unique).Count) {
                    Add-Blocker 'CONSOLE_STAGE_INVENTORY_MISMATCH' 'PR60 inventory must exactly describe the six pinned offline resources.'
                }
                foreach ($entry in $resourceEntries) {
                    $resourceName = [string]$entry.path
                    if (-not $expectedStageResources.Contains($resourceName) -or
                        [string]$entry.sha256 -cne [string]$expectedStageResources[$resourceName]) {
                        Add-Blocker 'CONSOLE_STAGE_RESOURCE_PIN_MISMATCH' "PR60 resource inventory pin differs: $resourceName"
                        continue
                    }
                    $resourcePath = Join-Path $stageRoot $resourceName
                    if (-not (Test-Path -LiteralPath $resourcePath -PathType Leaf)) {
                        continue
                    }
                    if (-not (Test-NoReparsePoint -FullPath $resourcePath)) {
                        Add-Blocker 'UNSAFE_INPUT_PATH' "PR60 resource traverses a reparse point: $resourceName"
                        continue
                    }
                    if ((Get-Item -LiteralPath $resourcePath).Length -gt 100MB) {
                        Add-Blocker 'INPUT_TOO_LARGE' "PR60 resource exceeds the 100 MiB limit: $resourceName"
                        continue
                    }
                    $resourceHash = Get-Sha256 -Path $resourcePath
                    if ($resourceHash -cne [string]$expectedStageResources[$resourceName]) {
                        Add-Blocker 'CONSOLE_STAGE_RESOURCE_HASH_MISMATCH' "PR60 resource hash differs: $resourceName"
                        continue
                    }
                    $verifiedInputs.Add([ordered]@{
                        id = "console-stage:$resourceName"
                        path = "console-stage/$resourceName"
                        sha256 = $resourceHash
                    })
                }
            }
            $verifiedInputs.Add([ordered]@{
                id = 'console-stage:inventory'
                path = 'console-stage/inventory.json'
                sha256 = $inventoryHash
            })
        } else {
            Add-Blocker 'CONSOLE_STAGE_INVENTORY_MISSING' 'PR60 stage inventory.json is missing.'
        }
    }

    $fixturePath = Join-Path $fullInputRoot 'synthetic-fixture.json'
    $fixture = if ((Test-Path -LiteralPath $fixturePath -PathType Leaf) -and
        (Test-NoReparsePoint -FullPath $fixturePath)) {
        Read-JsonFile -Path $fixturePath -Description 'Sanitized synthetic fixture'
    } else { $null }
    if ((Test-Path -LiteralPath $fixturePath -PathType Leaf) -and
        (Get-Item -LiteralPath $fixturePath).Length -gt 1MB) {
        Add-Blocker 'INPUT_TOO_LARGE' 'Synthetic fixture exceeds the 1 MiB limit.'
        return
    }
    if ($null -eq $fixture -or
        [string]$fixture.classification -cne 'SYNTHETIC_NO_PERSONAL_DATA' -or
        $fixture.fixtureVersion -ne 1 -or
        [string]$fixture.recovery.receiptFormatVersion -cne '1' -or
        [string]$fixture.recovery.action -cne 'CreateCandidate' -or
        [string]$fixture.recovery.correlationId -notmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$fixture.recovery.requestFingerprint -notmatch '^[0-9a-f]{64}$' -or
        [string]::Join('|', @($fixture.Keys | Sort-Object)) -cne 'classification|fixtureVersion|recovery' -or
        [string]::Join('|', @($fixture.recovery.Keys | Sort-Object)) -cne
        'action|correlationId|receiptFormatVersion|requestFingerprint') {
        Add-Blocker 'SYNTHETIC_FIXTURE_INVALID' 'Synthetic fixture must contain only the exact nonpersonal recovery-binding fields.'
    } elseif (-not (Test-NoReparsePoint -FullPath $fixturePath)) {
        Add-Blocker 'UNSAFE_INPUT_PATH' 'Synthetic fixture traverses a reparse point.'
    } else {
        $fixtureHash = Get-Sha256 -Path $fixturePath
        if ($fixtureHash -cne [string]$handoff.syntheticFixtureSha256) {
            Add-Blocker 'SYNTHETIC_FIXTURE_HASH_MISMATCH' 'Synthetic fixture hash differs from the handoff.'
        } else {
            $verifiedInputs.Add([ordered]@{ id = 'synthetic-fixture'; path = 'synthetic-fixture.json'; sha256 = $fixtureHash })
        }
    }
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
        $manifest.sourceProvenance.pr54RecoverySource -cne $expectedPins.Pr54 -or
        $manifest.sourceProvenance.pr58RuntimeSource -cne $expectedPins.Pr58 -or
        $manifest.sourceProvenance.pr60ConsoleStageSource -cne $expectedPins.Pr60 -or
        $manifest.sourceProvenance.pr48SourceCandidateManifest.sha256 -cne $expectedPins.Pr48ManifestSha256) {
        Add-Blocker 'SOURCE_PROVENANCE_PIN_CHANGED' 'The exact PR48/PR46/54/58/60 and main provenance pins changed.'
    }
    if ($manifest.handoffContract.version -ne 2 -or
        [string]::Join('|', @($manifest.handoffContract.validationModes)) -cne 'APPROVED_RELEASE|SYNTHETIC_OFFLINE') {
        Add-Blocker 'HANDOFF_CONTRACT_VERSION_MISMATCH' 'The candidate handoff contract version or supported validation modes changed.'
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
        $manifest.runtimeGates.connectorIdentityVerified -ne $false -or
        $manifest.runtimeGates.stage2DispatchEnabled -ne $false -or
        $manifest.runtimeGates.terminalDispatchEnabled -ne $false -or
        $manifest.runtimeGates.schemaApproved -ne $false -or
        $manifest.runtimeGates.identityBound -ne $false -or
        $manifest.runtimeGates.apiRegistrationEnabled -ne $false -or
        $manifest.runtimeGates.recoveryEnabled -ne $false) {
        Add-Blocker 'FAIL_CLOSED_ENABLEMENT' 'Candidate manifest changes an explicitly disabled or unresolved runtime gate.'
    }
    $peerPinExpected = @{
        'B-02' = [ordered]@{
            commit = $expectedPins.Pr54
            contractVersion = 'UNVERSIONED_EXACT_SOURCE_PIN'
            files = $expectedRecoverySource
        }
        'C-02-C-03' = [ordered]@{
            commit = $expectedPins.Pr58
            contractVersion = 'UNVERSIONED_EXACT_SOURCE_PIN'
            files = $expectedRuntimeSources
        }
    }
    $integrationPins = @($manifest.integrationSourcePins)
    if ($integrationPins.Count -ne 3) {
        Add-Blocker 'INTEGRATION_SOURCE_PIN_MISMATCH' 'Manifest must contain exactly the B-02, C-02/C-03, and A-02 source pin records.'
    }
    foreach ($workstream in @('B-02', 'C-02-C-03')) {
        $pin = @($integrationPins | Where-Object { [string]$_.workstream -ceq $workstream })
        if ($pin.Count -ne 1 -or
            [string]$pin[0].commit -cne $peerPinExpected[$workstream].commit -or
            [string]$pin[0].contractVersion -cne $peerPinExpected[$workstream].contractVersion) {
            Add-Blocker 'INTEGRATION_SOURCE_PIN_MISMATCH' "Pinned source provenance or contract version differs for $workstream."
            continue
        }
        $pinFiles = @($pin[0].files)
        $pinPaths = @($pinFiles | ForEach-Object { [string]$_.path })
        $expectedFiles = $peerPinExpected[$workstream].files
        if ($pinPaths.Count -ne $expectedFiles.Count -or
            [string]::Join('|', @($pinPaths | Sort-Object -Unique)) -cne
            [string]::Join('|', @($expectedFiles.Keys | Sort-Object))) {
            Add-Blocker 'INTEGRATION_SOURCE_PIN_MISMATCH' "Pinned source file set differs for $workstream."
        } else {
            foreach ($pinFile in $pinFiles) {
                if (-not $expectedFiles.Contains([string]$pinFile.path) -or
                    [string]$pinFile.sha256 -cne [string]$expectedFiles[[string]$pinFile.path]) {
                    Add-Blocker 'INTEGRATION_SOURCE_PIN_MISMATCH' "Pinned source hash differs for $workstream."
                }
            }
        }
        $a02Pin = @($integrationPins | Where-Object { [string]$_.workstream -ceq 'A-02' })
        if ($a02Pin.Count -ne 1 -or
            [string]$a02Pin[0].commit -cne $expectedPins.Pr60 -or
            [string]$a02Pin[0].contractVersion -cne 'OFFLINE_STAGE_INVENTORY_V1' -or
            [string]$a02Pin[0].stageScript.path -cne 'scripts/New-BsoRsCandidateConsoleOfflineStage.ps1' -or
            [string]$a02Pin[0].stageScript.sha256 -cne 'cc6044cc6b89e456ec248d17c842fee901936c2b0bfb59cd23d2bd0298ab99da' -or
            [string]$a02Pin[0].stageTests.path -cne 'tests/CandidateConsoleOfflineStage.Tests.ps1' -or
            [string]$a02Pin[0].stageTests.sha256 -cne 'c04e103e026e5b861bbcb2cb2e9223ab5a433b80032e2283a64ea2d0f757a98f') {
            Add-Blocker 'INTEGRATION_SOURCE_PIN_MISMATCH' 'A-02 staging source, test, or inventory contract differs from the verified pin.'
        }
    }
    $stageResources = @($manifest.consoleStageInventory.resources)
    $stageResourcePaths = @($stageResources | ForEach-Object { [string]$_.path })
    if ($manifest.consoleStageInventory.sha256 -cne $expectedPins.StageInventorySha256 -or
        $manifest.consoleStageInventory.classification -cne 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE' -or
        $manifest.consoleStageInventory.resourceCount -ne $expectedStageResources.Count -or
        $stageResourcePaths.Count -ne $expectedStageResources.Count -or
        [string]::Join('|', @($stageResourcePaths | Sort-Object -Unique)) -cne
        [string]::Join('|', @($expectedStageResources.Keys | Sort-Object))) {
        Add-Blocker 'CONSOLE_STAGE_INVENTORY_MISMATCH' 'Manifest must pin exactly the verified PR60 six-resource inventory, including CSS.'
    } else {
        foreach ($resource in $stageResources) {
            if (-not $expectedStageResources.Contains([string]$resource.path) -or
                [string]$resource.sha256 -cne [string]$expectedStageResources[[string]$resource.path]) {
                Add-Blocker 'CONSOLE_STAGE_INVENTORY_MISMATCH' 'Manifest contains an unpinned PR60 resource or resource hash.'
            }
        }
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
    if (Test-Path -LiteralPath $schemaProposalPath -PathType Leaf) {
        $actualSchemaHash = Get-Sha256 -Path $schemaProposalPath
        if ($actualSchemaHash -cne $manifest.schemaProposal.sha256 -or
            $manifest.schemaProposal.path -cne 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json') {
            Add-Blocker 'SCHEMA_HASH_MISMATCH' 'The schema proposal path or SHA-256 differs from the candidate manifest.'
        }
    }
    if ($null -ne $schema) {
        Test-SchemaNames -Schema $schema
        $recovery = $schema.recoveryContract
        $requiredRecoveryInputs = @(
            'operation correlation ID',
            'canonical action and request fingerprint',
            'receipt format version',
            'authenticated actor, organization, and scope identifiers',
            'original Candidate ID when known; otherwise the eventual receipt-bound Candidate ID',
            'expected row version and original server validation outcome',
            'opaque handle identifier, creation/expiry times, and integrity protection'
        )
        if ($recovery.status -cne 'PROPOSAL_ONLY_NOT_APPROVED' -or
            [string]$recovery.runtimeEContractVersion -cne '1' -or
            [string]$recovery.versionCompatibility.b02SourceCommit -cne $expectedPins.Pr54 -or
            [string]$recovery.versionCompatibility.b02SourcePath -cne 'solutions/CandidateCore/BookingRuntime/OutcomeReceiptRecovery.cs' -or
            [string]$recovery.versionCompatibility.b02SourceSha256 -cne $expectedRecoverySource['solutions/CandidateCore/BookingRuntime/OutcomeReceiptRecovery.cs'] -or
            [string]$recovery.versionCompatibility.b02DeclaredContractVersion -cne 'UNVERSIONED_EXACT_SOURCE_PIN' -or
            [string]$recovery.versionCompatibility.receiptFormatVersion -cne '1' -or
            [string]$recovery.observedB02Behavior.missingReceipt -cne 'Unresolved; absence is not evidence that the transaction did not execute and must never authorize retry.' -or
            [string]$recovery.observedB02Behavior.durableRequestSnapshot -cne 'Not supplied by the pinned B-02 adapter. No durable original-request snapshot or handle is evidenced by this dependency.' -or
            [string]::Join('|', @($recovery.proposedDurableBinding.minimumBinding)) -cne
            [string]::Join('|', $requiredRecoveryInputs) -or
            [string]$recovery.legacyReceiptMigration.unboundReceipt -notmatch 'Unresolved' -or
            [string]$recovery.privacyAuthorizationAndAudit.retention -notmatch 'unresolved') {
            Add-Blocker 'RECOVERY_CONTRACT_MISMATCH' 'Recovery version, receipt compatibility, durable binding, legacy handling, or retention requirements differ from the pinned proposal.'
        }
        $referenceContract = $schema.referenceProvenanceContract
        if ($referenceContract.status -cne 'SOURCE_OBSERVED_PROPOSAL_ONLY_NOT_APPROVED' -or
            [string]$referenceContract.sourceCommit -cne $expectedPins.Pr58 -or
            [string]$referenceContract.sourcePath -cne 'solutions/AvailabilityQuery/BookingRuntime/ReferenceProvenance.cs' -or
            [string]$referenceContract.sourceSha256 -cne $expectedRuntimeSources['solutions/AvailabilityQuery/BookingRuntime/ReferenceProvenance.cs'] -or
            [string]$referenceContract.bindingDomain -cne 'bso-reference-provenance-url-v3' -or
            [string]$referenceContract.cvReferenceVersion -cne 'candidate-url-v1' -or
            [string]$referenceContract.scope -cne 'URL_REFERENCE_ONLY') {
            Add-Blocker 'REFERENCE_PROVENANCE_CONTRACT_MISMATCH' 'The URL-reference-only version contract differs from the exact pinned C-02/C-03 source.'
        }
    }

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

if ([string]::IsNullOrWhiteSpace($InputManifestPath)) {
    Add-Blocker 'INPUT_HANDOFF_MISSING' 'No external input handoff was supplied.'
} elseif ($Mode -eq 'SYNTHETIC_OFFLINE') {
    try {
        Test-SyntheticHandoff -ManifestPath $InputManifestPath
    } catch {
        Add-Blocker 'HANDOFF_INVALID' "Synthetic handoff could not be safely resolved: $($_.Exception.GetType().Name)"
    }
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
                if ($handoff.handoffVersion -ne 2 -or
                    $handoff.mode -cne 'APPROVED_RELEASE' -or
                    $handoff.sourceProvenance.pr48Commit -cne $expectedPins.Pr48 -or
                    $handoff.sourceProvenance.pr46Commit -cne $expectedPins.Pr46 -or
                    $handoff.sourceProvenance.pr54Commit -cne $expectedPins.Pr54 -or
                    $handoff.sourceProvenance.pr58Commit -cne $expectedPins.Pr58 -or
                    $handoff.sourceProvenance.pr60Commit -cne $expectedPins.Pr60) {
                    Add-Blocker 'HANDOFF_PROVENANCE_MISMATCH' 'External approved release handoff does not bind to the exact pinned source baseline.'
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

$result = [ordered]@{
    result = if ($blockers.Count -eq 0 -and $Mode -eq 'SYNTHETIC_OFFLINE') {
        'SYNTHETIC_OFFLINE_VALIDATION_PASSED'
    } elseif ($blockers.Count -eq 0) {
        'SOURCE_CANDIDATE_VALIDATION_PASSED'
    } else {
        'SOURCE_CANDIDATE_BLOCKED'
    }
    mode = $Mode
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
