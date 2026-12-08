#requires -Version 7.4
[CmdletBinding()]
param(
    [switch]$Apply,
    [switch]$Continue,
    [switch]$RefreshExisting,
    [switch]$ReleaseNeutralProfile,
    [switch]$DevelopmentSourceAhead,
    [switch]$Scheduling24UiOnlyCompatibility,
    [string]$NormalReferenceSelectorsReleaseManifestPath,
    [string]$NormalModeReleaseManifestPath,
    [string]$CandidateConsoleReleaseManifestPath,
    [string]$CandidateConsolePhase22AReleaseManifestPath,
    [string]$CandidateConsolePhase22BReleaseManifestPath,
    [string]$CandidateConsolePhase22CReleaseManifestPath,
    [string]$CandidateConsoleMinutePreciseReleaseManifestPath,
    [string]$CandidateConsoleScheduling24ReleaseManifestPath,
    [Alias('RecordCallReleaseManifestPath', 'SchedulingUiReleaseManifestPath', 'Round1SchedulingReleaseManifestPath')][string]$CandidatePaginationReleaseManifestPath,
    [switch]$PublishOnly,
    [switch]$ReconcilePublishOnly,
    [switch]$RestoreFromRecoveryBackup,
    [string]$RollbackApprovalCommit,
    [switch]$InspectPhase22BIdentity,
    [switch]$ResumePhase22BPublishOnly,
    [switch]$ExclusivePublishingWindowConfirmed,
    [string]$RecoveryBackupManifestPath,
    [string]$RecoveryBackupOutputDirectoryPath,
    [switch]$CreateNewResources,
    [ValidateSet(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js',
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    )]
    [string[]]$RefreshResourceNames = @(),
    [string]$EnvironmentConfigurationPath,
    [string]$EnvironmentHtmlPath,
    [string]$PreviousEnvironmentHtmlPath,
    [string]$BaselineSnapshotPath,
    [Parameter(Mandatory)][string]$EnvironmentName,
    [Parameter(Mandatory)][string]$OrganizationUrl,
    [Parameter(Mandatory)][string]$ExpectedEnvironmentId,
    [Parameter(Mandatory)][string]$ExpectedOrganizationId,
    [Parameter(Mandatory)][string]$EvidencePath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$target = [ordered]@{
    EnvironmentName = 'VN LMV IT'
    OrganizationUrl = 'https://org14938ec2.crm4.dynamics.com'
    EnvironmentId = '92e44afb-6c3a-eb1a-8154-4ed51e1e6e42'
    OrganizationId = '0706072c-54ea-f011-872b-000d3ab60060'
    SolutionUniqueName = 'os_sr_bso_rs_support'
    AppId = '3709bb7c-28cd-f111-a05c-70a8a581cbfa'
    AppUniqueName = 'srapp'
    SiteMapId = '6a02d640-2ccd-f111-a05a-000d3a64b349'
    SiteMapUniqueName = 'srapp'
    WebResourceEntitySet = 'webresourceset'
    WebResourceObjectTypeCode = 61
    WebResourceIdentities = @{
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
    NavigationId = 'subarea_bso_candidate_management'
}
$acceptedPublicationHashes = @{
    'os_/bso/candidate-console-environment.js' = '94a26871f7149458b2d7930049f2e06c2c3914d280ca40bcfc543fbfb9a00117'
    'os_/bso/candidate-console.html' = 'f28b26fa4b7c72ce7cd3fa08d9f25d831334633f0e411fe715d5aa4c7393ef79'
    'os_/bso/candidate-console-policy.js' = 'fbefadd65caa40f2e7f50aaeeb06be2b499822a0e7bc8522ebd131c14f61c0fd'
}
$allResources = @(
    [pscustomobject]@{
        Name = 'os_/bso/candidate-console.html'
        DisplayName = 'Candidate Management Console'
        Type = 1
        Path = Join-Path $PSScriptRoot '..\solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
    }
    [pscustomobject]@{
        Name = 'os_/bso/candidate-console.css'
        DisplayName = 'Candidate Management Console Styles'
        Type = 2
        Path = Join-Path $PSScriptRoot '..\solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
    }
    [pscustomobject]@{
        Name = 'os_/bso/candidate-console.js'
        DisplayName = 'Candidate Management Console Script'
        Type = 3
        Path = Join-Path $PSScriptRoot '..\solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
    }
    [pscustomobject]@{
        Name = 'os_/bso/candidate-console-environment.js'
        DisplayName = 'Candidate Management Environment Configuration'
        Type = 3
        Path = Join-Path $PSScriptRoot '..\solutions\CandidateConsole\WebResources\os_\bso\candidate-console-environment.js'
    }
    [pscustomobject]@{
        Name = 'os_/bso/candidate-console-policy.js'
        DisplayName = 'Candidate Management Environment Policy'
        Type = 3
        Path = Join-Path $PSScriptRoot '..\solutions\CandidateConsole\WebResources\os_\bso\candidate-console-policy.js'
    }
)
$resources = @($allResources | Where-Object {
    $_.Name -notin @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    )
})
$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not [string]::IsNullOrWhiteSpace($CandidateConsoleReleaseManifestPath)) {
    if (-not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22CReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsoleMinutePreciseReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsoleScheduling24ReleaseManifestPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_AMBIGUOUS'
    }
    $genericManifestPath = [IO.Path]::GetFullPath($CandidateConsoleReleaseManifestPath)
    $approvedPhase22BPath = [IO.Path]::GetFullPath((Join-Path $repositoryRoot `
        'docs\CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json'))
    $approvedPhase22CPath = [IO.Path]::GetFullPath((Join-Path $repositoryRoot `
        'docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'))
    $approvedPolishPath = [IO.Path]::GetFullPath((Join-Path $repositoryRoot `
        'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'))
    $approvedMinutePrecisePath = [IO.Path]::GetFullPath((Join-Path $repositoryRoot `
        'docs\CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'))
    $approvedScheduling24Path = [IO.Path]::GetFullPath((Join-Path $repositoryRoot `
        'docs\CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json'))
    if ($genericManifestPath -ceq $approvedPhase22BPath) {
        $CandidateConsolePhase22BReleaseManifestPath = $genericManifestPath
    } elseif ($genericManifestPath -ceq $approvedPhase22CPath) {
        $CandidateConsolePhase22CReleaseManifestPath = $genericManifestPath
    } elseif ($genericManifestPath -ceq $approvedPolishPath) {
        $CandidateConsolePhase22CReleaseManifestPath = $genericManifestPath
    } elseif ($genericManifestPath -ceq $approvedMinutePrecisePath) {
        $CandidateConsoleMinutePreciseReleaseManifestPath = $genericManifestPath
    } elseif ($genericManifestPath -ceq $approvedScheduling24Path) {
        $CandidateConsoleScheduling24ReleaseManifestPath = $genericManifestPath
    } else {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED'
    }
}
$releaseManifest = Get-Content -LiteralPath (
    Join-Path $repositoryRoot 'docs\RELEASE_INPUT_MANIFEST.json'
) -Raw | ConvertFrom-Json
$componentInventory = Get-Content -LiteralPath (
    Join-Path $repositoryRoot 'docs\SOLUTION_COMPONENT_INVENTORY.json'
) -Raw | ConvertFrom-Json
$solutionXmlPath = Join-Path $repositoryRoot 'solutions\Other\Solution.xml'
$solutionXmlSettings = [System.Xml.XmlReaderSettings]::new()
$solutionXmlSettings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
$solutionXmlSettings.XmlResolver = $null
$solutionXmlReader = [System.Xml.XmlReader]::Create($solutionXmlPath, $solutionXmlSettings)
try { $solutionDocument = [xml]::new(); $solutionDocument.Load($solutionXmlReader) }
finally { $solutionXmlReader.Dispose() }
$candidateConsolePrefix = 'os_/bso/candidate-console'
$canonicalCandidateConsoleNames = @(
    $releaseManifest.candidateConsole.PSObject.Properties.Name |
        ForEach-Object { "os_/bso/$_" } |
        Sort-Object
)
$inventoryCandidateConsoleNames = @(
    $componentInventory.components |
        Where-Object {
            [int]$_.type -eq $target.WebResourceObjectTypeCode -and
            [string]$_.schemaName -like "$candidateConsolePrefix*"
        } |
        ForEach-Object { [string]$_.schemaName } |
        Sort-Object
)
$solutionCandidateConsoleNames = @(
    $solutionDocument.ImportExportXml.SolutionManifest.RootComponents.RootComponent |
        Where-Object {
            [int]$_.type -eq $target.WebResourceObjectTypeCode -and
            [string]$_.schemaName -like "$candidateConsolePrefix*"
        } |
        ForEach-Object { [string]$_.schemaName } |
        Sort-Object
)
$sourceCandidateConsoleNames = @(
    Get-ChildItem -LiteralPath (
        Join-Path $repositoryRoot 'solutions\CandidateConsole\WebResources\os_\bso'
    ) -File |
        Where-Object {
            $_.Name -Like 'candidate-console*' -and
            $_.Name -cne 'candidate-console-availability.js'
        } |
        ForEach-Object { "os_/bso/$($_.Name)" } |
        Sort-Object
)
$metadataCandidateConsoleNames = [System.Collections.Generic.List[string]]::new()
$metadataDirectory = Join-Path $repositoryRoot 'solutions\WebResources\os_\bso'
foreach ($metadataFile in Get-ChildItem -LiteralPath $metadataDirectory -Filter 'candidate-console*.data.xml' -File) {
    $metadataReader = [System.Xml.XmlReader]::Create($metadataFile.FullName, $solutionXmlSettings)
    try { $metadataDocument = [xml]::new(); $metadataDocument.Load($metadataReader) }
    finally { $metadataReader.Dispose() }
    $metadataCandidateConsoleNames.Add([string]$metadataDocument.WebResource.Name)
}
$metadataCandidateConsoleNames = @($metadataCandidateConsoleNames | Sort-Object)
$declaredCandidateConsoleNames = @($allResources | ForEach-Object Name | Sort-Object)
$candidateConsoleNameSets = @(
    $canonicalCandidateConsoleNames,
    $inventoryCandidateConsoleNames,
    $solutionCandidateConsoleNames,
    $sourceCandidateConsoleNames,
    $metadataCandidateConsoleNames,
    $declaredCandidateConsoleNames
)
$candidateConsoleInventoryDrift = $canonicalCandidateConsoleNames.Count -ne 5
foreach ($nameSet in $candidateConsoleNameSets) {
    if (@($nameSet | Select-Object -Unique).Count -ne 5 -or
        [string]::Join('|', $nameSet) -cne [string]::Join('|', $canonicalCandidateConsoleNames)) {
        $candidateConsoleInventoryDrift = $true
    }
}
if ($candidateConsoleInventoryDrift) {
    throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
}
$expectedCandidateConsoleHashes = @{}
foreach ($fileName in $releaseManifest.candidateConsole.PSObject.Properties.Name) {
    $expectedCandidateConsoleHashes["os_/bso/$fileName"] =
        [string]$releaseManifest.candidateConsole.PSObject.Properties[$fileName].Value
}
foreach ($resourceName in $acceptedPublicationHashes.Keys) {
    $expectedCandidateConsoleHashes[$resourceName] = [string]$acceptedPublicationHashes[$resourceName]
}
$developmentSourceAheadHashes = @{
    'os_/bso/candidate-console.html' = 'b432193ef8e6dff640847867d680fbfbd851a7e7548eee99b9281920da29e12d'
    'os_/bso/candidate-console-policy.js' = 'fbefadd65caa40f2e7f50aaeeb06be2b499822a0e7bc8522ebd131c14f61c0fd'
    'os_/bso/candidate-console.js' = 'd926e4ddc15ff33524b6cb33582d0bad527294b17eee6a58d8c27015ca9684e8'
}
$developmentSourceAheadUnchangedNames = @(
    'os_/bso/candidate-console-environment.js'
)
$normalReferenceRelease = $null
$normalOnlyRelease = $false
$normalModeRelease = $null
$candidatePaginationRelease = $null
$phase22AUiRelease = $null
$phase22BUiRelease = $null
$phase22CReleasePlan = $null
$isPolishRelease = $false
$isMinutePreciseRelease = $false
$isScheduling24Release = $false
$phase22CReleasePath = Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
$candidateConsoleReleaseVersion = '2.2B'
$phase22UiRelease = $null
$sourceAheadRelease = $null
$phase22BWindowCheck = $null
$phase22BWindowEvidence = $null

function Get-Phase22BWindowEvidence {
    param([Parameter(Mandatory)][string]$ManifestJson)

    $document = [System.Text.Json.JsonDocument]::Parse($ManifestJson)
    try {
        $window = $document.RootElement.GetProperty('exclusivePublishingWindowDetails')
        [pscustomobject]@{
            start = $window.GetProperty('start').GetString()
            end = $window.GetProperty('end').GetString()
            timeZone = $window.GetProperty('timeZone').GetString()
            exclusivePublisherCoordination = $window.GetProperty('exclusivePublisherCoordination').GetString()
            coordinationEvidence = $window.GetProperty('coordinationEvidence').GetString()
            coordinationReceiptTimestampLocal = $window.GetProperty('coordinationReceiptTimestampLocal').GetString()
            coordinationObservedAtUtc = $window.GetProperty('coordinationObservedAtUtc').GetString()
        }
    } finally {
        $document.Dispose()
    }
}

function Get-Phase22BWindowCheck {
    param(
        [Parameter(Mandatory)][pscustomobject]$Window,
        [Parameter(Mandatory)][string]$PublishingWindow
    )

    $isoTimestampPattern = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,7})?(?:Z|[+-]\d{2}:\d{2})$'
    $start = [DateTimeOffset]::MinValue
    $end = [DateTimeOffset]::MinValue
    $observedAt = [DateTimeOffset]::MinValue
    $receiptLocal = [DateTimeOffset]::MinValue
    $styles = [Globalization.DateTimeStyles]::RoundtripKind
    $culture = [Globalization.CultureInfo]::InvariantCulture
    if ($PublishingWindow -cne 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE' -or
        $Window.timeZone -cne 'Asia/Ho_Chi_Minh' -or
        $Window.exclusivePublisherCoordination -cne
            'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT' -or
        $Window.coordinationEvidence -cne 'OWNER_CONFIRMATION_IN_DEPLOYMENT_REQUEST' -or
        [string]$Window.start -cnotmatch $isoTimestampPattern -or
        [string]$Window.end -cnotmatch $isoTimestampPattern -or
        [string]$Window.coordinationReceiptTimestampLocal -cnotmatch $isoTimestampPattern -or
        [string]$Window.coordinationObservedAtUtc -cnotmatch $isoTimestampPattern -or
        [string]$Window.coordinationObservedAtUtc -cnotmatch 'Z$' -or
        -not [DateTimeOffset]::TryParse(
            [string]$Window.start, $culture, $styles, [ref]$start
        ) -or
        -not [DateTimeOffset]::TryParse(
            [string]$Window.end, $culture, $styles, [ref]$end
        ) -or
        -not [DateTimeOffset]::TryParse(
            [string]$Window.coordinationObservedAtUtc, $culture, $styles, [ref]$observedAt
        ) -or
        -not [DateTimeOffset]::TryParse(
            [string]$Window.coordinationReceiptTimestampLocal, $culture, $styles, [ref]$receiptLocal
        ) -or
        $start.Offset -ne [TimeSpan]::FromHours(7) -or
        $end.Offset -ne [TimeSpan]::FromHours(7) -or
        $receiptLocal.Offset -ne [TimeSpan]::FromHours(7) -or
        $receiptLocal.ToUniversalTime() -ne $observedAt.ToUniversalTime()) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID'
    }

    $checkedAt = [DateTimeOffset]::UtcNow
    if ($start.ToUniversalTime() -gt $checkedAt -or
        $checkedAt -ge $end.ToUniversalTime() -or
        $observedAt -gt $checkedAt -or
        $observedAt -ge $end.ToUniversalTime()) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_EXCLUSIVE_WINDOW_INACTIVE'
    }
    if (($checkedAt - $observedAt) -gt [TimeSpan]::FromMinutes(15)) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_COORDINATION_ATTESTATION_STALE'
    }

    [pscustomobject]@{
        CheckedAtUtc = $checkedAt.ToString('o')
        Start = $start
        End = $end
        StartUtc = $start.ToUniversalTime().ToString('o')
        EndUtc = $end.ToUniversalTime().ToString('o')
        CoordinationObservedAtUtc = $observedAt.ToUniversalTime().ToString('o')
    }
}

if (-not [string]::IsNullOrWhiteSpace($NormalReferenceSelectorsReleaseManifestPath)) {
    if (-not [string]::IsNullOrWhiteSpace($NormalModeReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22AReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidatePaginationReleaseManifestPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_AMBIGUOUS'
    }
    $expectedManifestPaths = @(
        (Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_NORMAL_REFERENCES_RELEASE_MANIFEST.json'),
        (Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_MODE_BINDING_RELEASE_MANIFEST.json'),
        (Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json')
    )
    if (-not $DevelopmentSourceAhead -or
        [IO.Path]::GetFullPath($NormalReferenceSelectorsReleaseManifestPath) -notin $expectedManifestPaths) {
        throw 'NORMAL_REFERENCE_RELEASE_AUTHORIZATION_REQUIRED'
    }
    $normalOnlyManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json'
    $normalOnlyRelease = [IO.Path]::GetFullPath($NormalReferenceSelectorsReleaseManifestPath) -ieq
        [IO.Path]::GetFullPath($normalOnlyManifestPath)
    $normalReferenceRelease = Get-Content -LiteralPath $NormalReferenceSelectorsReleaseManifestPath -Raw | ConvertFrom-Json
    $normalNames = @('os_/bso/candidate-console.html', 'os_/bso/candidate-console.js')
    $normalReferenceScopes = if ($normalOnlyRelease) {
        @('NORMAL_ONLY_OWNER_UI')
    } else {
        @('NORMAL_REFERENCE_SELECTORS_ONLY')
    }
    if ($normalReferenceRelease.scope -cnotin $normalReferenceScopes -or
        $normalReferenceRelease.customApiChanges -ne 0 -or
        $normalReferenceRelease.environmentConfigurationChanges -ne 0 -or
        @($normalReferenceRelease.resources).Count -ne 2 -or
        [string]::Join('|', @($normalReferenceRelease.resources.name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $normalNames)) {
        throw 'NORMAL_REFERENCE_RELEASE_AUTHORIZATION_REQUIRED'
    }
    if ($normalOnlyRelease -and
        ($normalReferenceRelease.uiContract.dataModeSelectorRemoved -isnot [bool] -or
            $normalReferenceRelease.uiContract.dataModeSelectorRemoved -ne $true -or
            $normalReferenceRelease.uiContract.defaultReferenceMode -cne 'NORMAL' -or
            $normalReferenceRelease.uiContract.devDirectWriteFallbackEnabled -isnot [bool] -or
            $normalReferenceRelease.uiContract.devDirectWriteFallbackEnabled -ne $false -or
            $normalReferenceRelease.outlookAvailability.providerTrust -cne 'BLOCKED' -or
            $normalReferenceRelease.outlookAvailability.availabilityRequestsEnabled -isnot [bool] -or
            $normalReferenceRelease.outlookAvailability.availabilityRequestsEnabled -ne $false -or
            $normalReferenceRelease.outlookAvailability.automaticScheduleSaveEnabled -isnot [bool] -or
            $normalReferenceRelease.outlookAvailability.automaticScheduleSaveEnabled -ne $false)) {
        throw 'NORMAL_ONLY_UI_RELEASE_AUTHORIZATION_REQUIRED'
    }
    $developmentSourceAheadHashes = @{}
    foreach ($resource in $normalReferenceRelease.resources) {
        if ($normalOnlyRelease -and $resource.name -ceq 'os_/bso/candidate-console.html') {
            if ($resource.sha256 -cne 'EXTERNAL_TARGET_HTML' -or
                $resource.templateSha256 -cnotmatch '^[0-9a-f]{64}$' -or
                $resource.previousSha256 -cnotmatch '^[0-9a-f]{64}$') {
                throw 'NORMAL_ONLY_UI_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = [string]$resource.templateSha256
        } else {
            if ($resource.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
                $resource.previousSha256 -cnotmatch '^[0-9a-f]{64}$') {
                throw 'NORMAL_REFERENCE_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = [string]$resource.sha256
        }
    }
    $developmentSourceAheadUnchangedNames += 'os_/bso/candidate-console-policy.js'
    $sourceAheadRelease = $normalReferenceRelease
}
if (-not [string]::IsNullOrWhiteSpace($NormalModeReleaseManifestPath)) {
    $expectedManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json'
    if (-not $DevelopmentSourceAhead -or
        [IO.Path]::GetFullPath($NormalModeReleaseManifestPath) -cne $expectedManifestPath -or
        -not [string]::IsNullOrWhiteSpace($NormalReferenceSelectorsReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22AReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidatePaginationReleaseManifestPath)) {
        throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
    }
    $normalModeRelease = Get-Content -LiteralPath $NormalModeReleaseManifestPath -Raw | ConvertFrom-Json
    $normalModeNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console-policy.js',
        'os_/bso/candidate-console.js'
    ) | Sort-Object -CaseSensitive
    if ($normalModeRelease.scope -cne 'NORMAL_MODE_SINGLEUSERDEV_PRESERVING' -or
        $normalModeRelease.customApiChanges -ne 0 -or
        $normalModeRelease.environmentConfigurationChanges -ne 1 -or
        @($normalModeRelease.resources).Count -ne 4 -or
        [string]::Join('|', @($normalModeRelease.resources.name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $normalModeNames)) {
        throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
    }
    $developmentSourceAheadHashes = @{}
    foreach ($resource in $normalModeRelease.resources) {
        if ($resource.previousSha256 -cnotmatch '^[0-9a-f]{64}$') {
            throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
        }
        if ($resource.name -ceq 'os_/bso/candidate-console-environment.js') {
            if ($resource.sha256 -cne 'EXTERNAL_TARGET_CONFIGURATION') {
                throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = 'EXTERNAL_TARGET_CONFIGURATION'
        } elseif ($resource.name -ceq 'os_/bso/candidate-console.html') {
            if ($resource.sha256 -cne 'EXTERNAL_TARGET_HTML' -or
                $resource.templateSha256 -cnotmatch '^[0-9a-f]{64}$') {
                throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = [string]$resource.templateSha256
        } else {
            if ($resource.sha256 -cnotmatch '^[0-9a-f]{64}$') {
                throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = [string]$resource.sha256
        }
    }
    $developmentSourceAheadUnchangedNames = @()
    $sourceAheadRelease = $normalModeRelease
}
if (-not [string]::IsNullOrWhiteSpace($CandidatePaginationReleaseManifestPath)) {
    $expectedManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_CORE_PAGINATION_1.0.10_RELEASE_MANIFEST.json'
    $recordCallManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_CORE_RECORD_CALL_1.0.11_RELEASE_MANIFEST.json'
    $schedulingUiManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_SCHEDULING_UI_RELEASE_MANIFEST.json'
    $schedulingEngineManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_ROUND1_1.0.12_RELEASE_MANIFEST.json'
    $manualSchedulingManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_ROUND1_1.0.13_RELEASE_MANIFEST.json'
    $manualSaveFeedbackManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_MANUAL_SAVE_FEEDBACK_RELEASE_MANIFEST.json'
    $manualSaveValidationManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_MANUAL_SAVE_VALIDATION_RELEASE_MANIFEST.json'
    $recordCallPatch = [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -ceq $recordCallManifestPath
    $schedulingUiPatch = [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -ceq $schedulingUiManifestPath
    $schedulingEnginePatch = [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -ceq $schedulingEngineManifestPath
    $manualSaveFeedbackPatch = [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -ceq $manualSaveFeedbackManifestPath
    $manualSaveValidationPatch = [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -ceq $manualSaveValidationManifestPath
    $manualSchedulingPatch = $manualSaveValidationPatch -or $manualSaveFeedbackPatch -or
        [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -ceq $manualSchedulingManifestPath
    if (-not $DevelopmentSourceAhead -or
        (-not $recordCallPatch -and -not $schedulingUiPatch -and -not $schedulingEnginePatch -and -not $manualSchedulingPatch -and
            [IO.Path]::GetFullPath($CandidatePaginationReleaseManifestPath) -cne $expectedManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($NormalReferenceSelectorsReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($NormalModeReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22AReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath)) {
        throw 'CANDIDATE_PAGINATION_RELEASE_AUTHORIZATION_REQUIRED'
    }
    $candidatePaginationRelease = Get-Content -LiteralPath $CandidatePaginationReleaseManifestPath -Raw | ConvertFrom-Json
    $paginationResourceNames = @('os_/bso/candidate-console.html', 'os_/bso/candidate-console.js') |
        Sort-Object -CaseSensitive
    $expectedScope = if ($manualSaveValidationPatch) { 'MANUAL_SAVE_INPUT_VALIDATION_CORE_UNCHANGED_1.0.13' } elseif ($manualSaveFeedbackPatch) { 'MANUAL_SAVE_FEEDBACK_ONLY_CORE_UNCHANGED_1.0.13' } elseif ($manualSchedulingPatch) { 'ROUND1_AUTHORIZED_MANUAL_FALLBACK_1.0.13' } elseif ($schedulingEnginePatch) { 'ROUND1_ENGINE_AND_UI_PROVIDER_BLOCKED_1.0.12' } elseif ($schedulingUiPatch) { 'ROOM_TA_SCHEDULING_UI_PROVIDER_BLOCKED' } elseif ($recordCallPatch) {
        'RECORD_CALL_CORRECTION_1.0.11'
    } else {
        'CANDIDATE_LIST_PAGINATION_AND_ANSWERED_TO_SCHEDULING'
    }
    $expectedApiChanges = if ($recordCallPatch -or $schedulingUiPatch -or $schedulingEnginePatch -or $manualSchedulingPatch) { 0 } else { 5 }
    if ($candidatePaginationRelease.scope -cne $expectedScope -or
        $candidatePaginationRelease.customApiChanges -ne $expectedApiChanges -or
        $candidatePaginationRelease.environmentConfigurationChanges -ne 0 -or
        @($candidatePaginationRelease.resources).Count -ne 2 -or
        [string]::Join('|', @($candidatePaginationRelease.resources.name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $paginationResourceNames)) {
        throw 'CANDIDATE_PAGINATION_RELEASE_AUTHORIZATION_REQUIRED'
    }
    if (($schedulingUiPatch -or $schedulingEnginePatch -or $manualSchedulingPatch) -and
        ($candidatePaginationRelease.normalScheduling.providerTrust -cne 'BLOCKED' -or
            $candidatePaginationRelease.normalScheduling.availabilityRequestsEnabled -isnot [bool] -or
            $candidatePaginationRelease.normalScheduling.availabilityRequestsEnabled -ne $false -or
            $candidatePaginationRelease.normalScheduling.scheduleSaveEnabled -isnot [bool] -or
            $candidatePaginationRelease.normalScheduling.scheduleSaveEnabled -ne $false)) {
        throw 'SCHEDULING_PROVIDER_BLOCKED_RELEASE_REQUIRED'
    }
    if ($manualSchedulingPatch -and
        ($candidatePaginationRelease.normalScheduling.manualScheduling.enabled -isnot [bool] -or
            $candidatePaginationRelease.normalScheduling.manualScheduling.enabled -ne $true -or
            $candidatePaginationRelease.normalScheduling.manualScheduling.action -cne 'RecordManualRound1Schedule' -or
            $candidatePaginationRelease.flowChanges -ne 0 -or
            $candidatePaginationRelease.securityMetadataChanges -ne 0)) {
        throw 'EXPLICIT_MANUAL_SCHEDULING_RELEASE_REQUIRED'
    }
    $developmentSourceAheadHashes = @{}
    foreach ($resource in $candidatePaginationRelease.resources) {
        if ($resource.name -ceq 'os_/bso/candidate-console.html') {
            if ($resource.sha256 -cne 'EXTERNAL_TARGET_HTML' -or
                $resource.templateSha256 -cnotmatch '^[0-9a-f]{64}$' -or
                $resource.previousSha256 -cne 'EXTERNAL_TARGET_BASELINE' -or
                $resource.previousTemplateSha256 -cnotmatch '^[0-9a-f]{64}$') {
                throw 'CANDIDATE_PAGINATION_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = [string]$resource.templateSha256
        } elseif ($resource.name -ceq 'os_/bso/candidate-console.js') {
            if ($resource.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
                $resource.previousSha256 -cnotmatch '^[0-9a-f]{64}$') {
                throw 'CANDIDATE_PAGINATION_RELEASE_AUTHORIZATION_REQUIRED'
            }
            $developmentSourceAheadHashes[$resource.name] = [string]$resource.sha256
        } else {
            throw 'CANDIDATE_PAGINATION_RELEASE_AUTHORIZATION_REQUIRED'
        }
    }
    $sourceAheadRelease = $candidatePaginationRelease
    $developmentSourceAheadUnchangedNames += 'os_/bso/candidate-console-policy.js'
}
if (-not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22AReleaseManifestPath)) {
    $expectedManifestPath = Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json'
    $expectedNames = @(
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.js'
    )
    $phase22AUiRelease = Get-Content -LiteralPath $CandidateConsolePhase22AReleaseManifestPath -Raw |
        ConvertFrom-Json
    $actualNames = @($phase22AUiRelease.resources | ForEach-Object { [string]$_.name } | Sort-Object -CaseSensitive)
    if (-not $DevelopmentSourceAhead -or
        [IO.Path]::GetFullPath($CandidateConsolePhase22AReleaseManifestPath) -cne $expectedManifestPath -or
        -not [string]::IsNullOrWhiteSpace($NormalReferenceSelectorsReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($NormalModeReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidatePaginationReleaseManifestPath) -or
        $phase22AUiRelease.manifestVersion -ne 1 -or
        $phase22AUiRelease.scope -cne 'PHASE_2_2A_UNIFIED_ROUND1_UI' -or
        $phase22AUiRelease.environmentName -cne $target.EnvironmentName -or
        $phase22AUiRelease.appUniqueName -cne $target.AppUniqueName -or
        $phase22AUiRelease.solutionUniqueName -cne $target.SolutionUniqueName -or
        $phase22AUiRelease.ownerAuthorization -cne 'APPROVED_IN_DEPLOYMENT_REQUEST' -or
        $phase22AUiRelease.customApiChanges -ne 0 -or
        $phase22AUiRelease.environmentConfigurationChanges -ne 0 -or
        $phase22AUiRelease.flowChanges -ne 0 -or
        $phase22AUiRelease.backendChanges -ne 0 -or
        $phase22AUiRelease.schemaChanges -ne 0 -or
        $phase22AUiRelease.securityMetadataChanges -ne 0 -or
        @($phase22AUiRelease.resources).Count -ne 3 -or
        [string]::Join('|', $actualNames) -cne [string]::Join('|', $expectedNames) -or
        [string]::Join('|', @($phase22AUiRelease.uiContract.fieldOrder)) -cne
            'Interview Type|Interview Date|Meeting Room|Interviewer / TA|Availability status|30-minute time blocks|Confirm Booking' -or
        $phase22AUiRelease.uiContract.dateControlCount -ne 1 -or
        $phase22AUiRelease.uiContract.onlineHidesAndClearsRoom -ne $true -or
        $phase22AUiRelease.uiContract.offlineRequiresRoom -ne $true -or
        $phase22AUiRelease.uiContract.authorizedCandidateAndTAContextPreserved -ne $true -or
        $phase22AUiRelease.uiContract.unverifiedAvailabilitySelectable -ne $false -or
        $phase22AUiRelease.uiContract.staleAvailabilityInvalidatedOnInputChange -ne $true -or
        $phase22AUiRelease.uiContract.manualSchedulingPreserved -ne $true -or
        $phase22AUiRelease.uiContract.candidateDashboardAndHistoryPreserved -ne $true -or
        $phase22AUiRelease.normalScheduling.providerTrust -cne 'BLOCKED' -or
        $phase22AUiRelease.normalScheduling.availabilityRequestsEnabled -ne $false -or
        $phase22AUiRelease.normalScheduling.slotSelectionEnabled -ne $false -or
        $phase22AUiRelease.normalScheduling.automaticScheduleSaveEnabled -ne $false -or
        $phase22AUiRelease.normalScheduling.confirmBookingEnabled -ne $false -or
        $phase22AUiRelease.normalScheduling.onlineScheduleWritesEnabled -ne $false -or
        $phase22AUiRelease.deployment.resourceCount -ne 3 -or
        $phase22AUiRelease.deployment.publishAllXml -ne 0 -or
        $phase22AUiRelease.deployment.siteMapChanges -ne 0 -or
        $phase22AUiRelease.deployment.automaticRetries -ne 0 -or
        $phase22AUiRelease.deployment.candidateOrScheduleWrites -ne 0 -or
        $phase22AUiRelease.deployment.providerCalls -ne 0 -or
        $phase22AUiRelease.deployment.invitations -ne 0) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_AUTHORIZATION_REQUIRED'
    }
    $developmentSourceAheadHashes = @{}
    foreach ($resource in $phase22AUiRelease.resources) {
        if ($resource.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            $resource.previousSha256 -cnotmatch '^[0-9a-f]{64}$') {
            throw 'CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_AUTHORIZATION_REQUIRED'
        }
        $developmentSourceAheadHashes[[string]$resource.name] = [string]$resource.sha256
    }
    $developmentSourceAheadUnchangedNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    )
    $sourceAheadRelease = $phase22AUiRelease
    $phase22UiRelease = $phase22AUiRelease
}
if (-not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath) -or
    -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22CReleaseManifestPath) -or
    -not [string]::IsNullOrWhiteSpace($CandidateConsoleMinutePreciseReleaseManifestPath) -or
    -not [string]::IsNullOrWhiteSpace($CandidateConsoleScheduling24ReleaseManifestPath)) {
    Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleReleaseManifest.psm1') -Force
    $expectedNames = @(
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.js'
    )
    $isScheduling24Release = -not [string]::IsNullOrWhiteSpace(
        $CandidateConsoleScheduling24ReleaseManifestPath
    )
    $isMinutePreciseRelease = $isScheduling24Release -or -not [string]::IsNullOrWhiteSpace(
        $CandidateConsoleMinutePreciseReleaseManifestPath
    )
    $isPhase22CRelease = -not [string]::IsNullOrWhiteSpace(
        $CandidateConsolePhase22CReleaseManifestPath
    )
    $selectedManifestCount = @(
        $isMinutePreciseRelease
        $isPhase22CRelease
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22BReleaseManifestPath)
    ).Where({ $_ }).Count
    if ($selectedManifestCount -ne 1) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_AMBIGUOUS'
    }
    $candidateConsoleReleaseVersion = if ($isScheduling24Release) {
        '2.4'
    } elseif ($isMinutePreciseRelease) {
        '2.3'
    } elseif ($isPhase22CRelease) {
        '2.2C'
    } else { '2.2B' }
    $isPolishRelease = $isPhase22CRelease -and
        [IO.Path]::GetFullPath($CandidateConsolePhase22CReleaseManifestPath) -ceq
            [IO.Path]::GetFullPath((Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'))
    $expectedManifestPath = if ($isScheduling24Release) {
        Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json'
    } elseif ($isMinutePreciseRelease) {
        Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
    } elseif ($isPolishRelease) {
        Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'
    } elseif ($isPhase22CRelease) {
        Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
    } else {
        Join-Path $repositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json'
    }
    $selectedManifestPath = if ($isScheduling24Release) {
        $CandidateConsoleScheduling24ReleaseManifestPath
    } elseif ($isMinutePreciseRelease) {
        $CandidateConsoleMinutePreciseReleaseManifestPath
    } elseif ($isPhase22CRelease) {
        $CandidateConsolePhase22CReleaseManifestPath
    } else {
        $CandidateConsolePhase22BReleaseManifestPath
    }
    if ((-not $DevelopmentSourceAhead -and -not $InspectPhase22BIdentity -and
            -not $ResumePhase22BPublishOnly) -or
        ($isPhase22CRelease -and $InspectPhase22BIdentity) -or
        ($isMinutePreciseRelease -and ($InspectPhase22BIdentity -or $ResumePhase22BPublishOnly)) -or
        [IO.Path]::GetFullPath($selectedManifestPath) -cne $expectedManifestPath -or
        -not [string]::IsNullOrWhiteSpace($NormalReferenceSelectorsReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($NormalModeReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidateConsolePhase22AReleaseManifestPath) -or
        -not [string]::IsNullOrWhiteSpace($CandidatePaginationReleaseManifestPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_AMBIGUOUS'
    }
    if ($isScheduling24Release) {
        $scheduling24SourcePaths = @{
            'os_/bso/candidate-console.html' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
            'os_/bso/candidate-console.css' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
            'os_/bso/candidate-console.js' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
        }
        $scheduling24ReleasePlan = Get-CandidateConsoleMinutePreciseReleasePlan `
            -ManifestPath $selectedManifestPath `
            -RepositoryRoot $repositoryRoot `
            -ResourceIdentities $target.WebResourceIdentities `
            -SourcePaths $scheduling24SourcePaths `
            -Scheduling24Release `
            -Scheduling24UiOnlyCompatibility:$Scheduling24UiOnlyCompatibility
        $phase22BUiRelease = $scheduling24ReleasePlan.Manifest
        $phase22BManifestRaw = ConvertTo-Json -InputObject $phase22BUiRelease -Depth 24
    } elseif ($isMinutePreciseRelease) {
        $minutePreciseSourcePaths = @{
            'os_/bso/candidate-console.html' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
            'os_/bso/candidate-console.css' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
            'os_/bso/candidate-console.js' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
        }
        $minutePreciseReleasePlan = Get-CandidateConsoleMinutePreciseReleasePlan `
            -ManifestPath $selectedManifestPath `
            -RepositoryRoot $repositoryRoot `
            -ResourceIdentities $target.WebResourceIdentities `
            -SourcePaths $minutePreciseSourcePaths
        $phase22BUiRelease = $minutePreciseReleasePlan.Manifest
        $phase22BManifestRaw = ConvertTo-Json -InputObject $phase22BUiRelease -Depth 20
    } elseif ($isPhase22CRelease) {
        $phase22CSourcePaths = @{
            'os_/bso/candidate-console.html' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
            'os_/bso/candidate-console.css' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
            'os_/bso/candidate-console.js' = Join-Path $repositoryRoot `
                'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
        }
        $phase22CReleasePlan = if ($isPolishRelease) {
            Get-CandidateConsolePolishReleasePlan -ManifestPath $selectedManifestPath `
                -RepositoryRoot $repositoryRoot -ResourceIdentities $target.WebResourceIdentities `
                -SourcePaths $phase22CSourcePaths
        } else {
            Get-CandidateConsolePhase22CReleasePlan -ManifestPath $selectedManifestPath `
                -RepositoryRoot $repositoryRoot -ResourceIdentities $target.WebResourceIdentities `
                -SourcePaths $phase22CSourcePaths -Phase22BManifestPath (Join-Path $repositoryRoot `
                    'docs\CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json')
        }
        $phase22BUiRelease = $phase22CReleasePlan.Manifest
        $phase22BManifestRaw = ConvertTo-Json -InputObject $phase22BUiRelease -Depth 20
    } else {
        $phase22BManifestRaw = Get-Content -LiteralPath $selectedManifestPath -Raw
        $phase22BUiRelease = $phase22BManifestRaw | ConvertFrom-Json
    }
    if ($Scheduling24UiOnlyCompatibility -and -not $isScheduling24Release) {
        throw 'CANDIDATE_CONSOLE_SCHEDULING_2_4_COMPATIBILITY_MODE_INVALID'
    }
    $phase22BWindowEvidence = Get-Phase22BWindowEvidence -ManifestJson $phase22BManifestRaw
    $phase22ABaselinePath = Join-Path $repositoryRoot (
        'docs\' + [string]$phase22BUiRelease.baseline.manifest
    )
    $phase22ABaseline = Get-Content -LiteralPath $phase22ABaselinePath -Raw | ConvertFrom-Json
    $phase22BResourceMap = @{}
    foreach ($resource in $phase22BUiRelease.resources) {
        $phase22BResourceMap[[string]$resource.name] = $resource
    }
    $phase22BBaselineMap = @{}
    foreach ($resource in $phase22BUiRelease.baseline.resources) {
        $phase22BBaselineMap[[string]$resource.name] = $resource
    }
    $phase22ABaselineMap = @{}
    foreach ($resource in $phase22ABaseline.resources) {
        $phase22ABaselineMap[[string]$resource.name] = $resource
    }
    $actualNames = @($phase22BResourceMap.Keys | Sort-Object -CaseSensitive)
    $baselineNames = @($phase22BBaselineMap.Keys | Sort-Object -CaseSensitive)
    $expectedReleaseScope = if ($isScheduling24Release) {
        'P0_FINAL_SCHEDULING_DEMO_UI_ONLY'
    } elseif ($isPolishRelease) {
        'PHASE_2_2C_UI_POLISH_ONLY'
    } elseif ($isMinutePreciseRelease) {
        'P0_MINUTE_PRECISE_SCHEDULING_UI_ONLY'
    } elseif ($isPhase22CRelease) {
        'PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UI_ONLY'
    } else {
        'PHASE_2_2B_INTERVIEW_TYPE_SEGMENTED_UI'
    }
    $expectedCompatibility = if ($isScheduling24Release) {
        'SUPPORTED_SCHEDULING_2_4_MANIFEST'
    } elseif ($isPolishRelease) {
        'SUPPORTED_PHASE_2_2C_POLISH_MANIFEST'
    } elseif ($isMinutePreciseRelease) {
        'SUPPORTED_MINUTE_PRECISE_SCHEDULING_MANIFEST'
    } elseif ($isPhase22CRelease) {
        'SUPPORTED_PHASE_2_2C_MANIFEST'
    } else {
        'SUPPORTED_PHASE_2_2B_MANIFEST'
    }
    $expectedBaselineRelease = if ($isScheduling24Release) {
        '2.3'
    } elseif ($isPolishRelease -or $isMinutePreciseRelease) {
        'PHASE_2_2C'
    } elseif ($isPhase22CRelease) { 'PHASE_2_2B' } else { 'PHASE_2_2A' }
    $expectedBaselineManifest = if ($isScheduling24Release) {
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
    } elseif ($isMinutePreciseRelease) {
        'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json'
    } elseif ($isPolishRelease) {
        'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
    } elseif ($isPhase22CRelease) {
        'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json'
    } else {
        'CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json'
    }
    $ownerApprovalValid = Test-CandidateConsoleReleaseOwnerApproval `
        -Status ([string]$phase22BUiRelease.status) `
        -OwnerDeploymentApproval ([string]$phase22BUiRelease.ownerDeploymentApproval) `
        -MinutePreciseRelease:$isMinutePreciseRelease
    $releaseUiContractValid = if ($isScheduling24Release) {
        $phase22BUiRelease.uiContract.finalFlow -ceq
            'Talent Acquisition > Meeting Room > Interview Date > Load Availability > Select Time > Confirm Schedule' -and
        [string]::Join('|', @($phase22BUiRelease.uiContract.selectionModes)) -ceq
            'CONTIGUOUS_15_MINUTE_FREE_SLOTS|COMMON_FREE_WINDOWS_EXACT_MINUTE' -and
        [string]::Join('|', @($phase22BUiRelease.uiContract.autoRefreshOn)) -ceq 'TA|Room|Date' -and
        $phase22BUiRelease.uiContract.detailedIntervalsUnmerged -eq $true -and
        $phase22BUiRelease.uiContract.exactMinuteProviderTimestamps -eq $true -and
        $phase22BUiRelease.uiContract.exactIntervalRevalidation -eq $true -and
        $phase22BUiRelease.uiContract.singleConfirmationAction -eq $true -and
        $phase22BUiRelease.uiContract.manualScheduleOperation -ceq 'RecordManualRound1Schedule' -and
        $phase22BUiRelease.uiContract.separateManualSchedulingWorkflow -eq $true -and
        $phase22BUiRelease.uiContract.manualFallbackPreservedUntilProviderOperational -eq $true -and
        $phase22BUiRelease.uiContract.availabilityRequestsEnabled -eq $true -and
        $phase22BUiRelease.uiContract.providerOperational -eq $false -and
        $phase22BUiRelease.uiContract.externalBookingEnabled -eq $false -and
        $phase22BUiRelease.uiContract.candidateDashboardListDetailsAndHistoryPreserved -eq $true
    } else {
        $phase22BUiRelease.uiContract.control -ceq
            'Required native radio group inside fieldset/legend, styled as a segmented control' -and
        [string]::Join('|', @($phase22BUiRelease.uiContract.options)) -ceq 'Online|Offline' -and
        $phase22BUiRelease.uiContract.keyboardOperable -eq $true -and
        $phase22BUiRelease.uiContract.selectedAndFocusVisibleStyles -eq $true -and
        $phase22BUiRelease.uiContract.onlineHidesAndClearsRoom -eq $true -and
        $phase22BUiRelease.uiContract.offlineShowsAndRequiresRoom -eq $true -and
        $phase22BUiRelease.uiContract.candidateDateAndTaContextPreserved -eq $true -and
        $phase22BUiRelease.uiContract.modeChangeInvalidatesAvailabilityEvidenceAndSelectedSlots -eq $true -and
        $phase22BUiRelease.uiContract.confirmBookingEnabled -eq $false -and
        $phase22BUiRelease.uiContract.onlineScheduleWritesEnabled -eq $false -and
        $phase22BUiRelease.uiContract.availabilityProviderCallsEnabled -eq $false -and
        $phase22BUiRelease.uiContract.manualSchedulingPreserved -eq $true -and
        $phase22BUiRelease.uiContract.candidateDashboardListDetailsAndHistoryPreserved -eq $true
    }
    if ($phase22BUiRelease.manifestVersion -ne 1 -or
        $phase22BUiRelease.scope -cne $expectedReleaseScope -or
        $phase22BUiRelease.status -cnotin @(
            'PREPARED_BLOCKED', 'READY_FOR_DEPLOYMENT', 'PUBLISHED'
        ) -or
        $phase22BUiRelease.environmentName -cne $target.EnvironmentName -or
        $phase22BUiRelease.appUniqueName -cne $target.AppUniqueName -or
        $phase22BUiRelease.solutionUniqueName -cne $target.SolutionUniqueName -or
        -not $ownerApprovalValid -or
        $phase22BUiRelease.deploymentHelperCompatibility -cne $expectedCompatibility -or
        $phase22BUiRelease.exclusivePublishingWindow -cnotin @(
            'NOT_CONFIRMED_FOR_THIS_RELEASE',
            'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
        ) -or
        @($phase22BUiRelease.resources).Count -ne 3 -or
        [string]::Join('|', $actualNames) -cne [string]::Join('|', $expectedNames) -or
        $phase22BUiRelease.baseline.release -cne $expectedBaselineRelease -or
        $phase22BUiRelease.baseline.manifest -cne $expectedBaselineManifest -or
        @($phase22BUiRelease.baseline.resources).Count -ne 3 -or
        [string]::Join('|', $baselineNames) -cne [string]::Join('|', $expectedNames) -or
        $phase22BUiRelease.baseline.allCurrentPublishedServedMatch -ne $true -or
        $phase22BUiRelease.baseline.allDraftCountsZero -ne $true -or
        @($phase22ABaseline.resources).Count -ne 3 -or
        [string]::Join('|', @($phase22ABaseline.resources.name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $expectedNames) -or
        -not $releaseUiContractValid -or
        $phase22BUiRelease.deployment.resourceCount -ne 3 -or
        [string]::Join('|', @($phase22BUiRelease.deployment.allowedResources | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $expectedNames) -or
        $phase22BUiRelease.deployment.publishAllXml -ne 0 -or
        $phase22BUiRelease.deployment.siteMapChanges -ne 0 -or
        $phase22BUiRelease.deployment.automaticRetries -ne 0 -or
        $phase22BUiRelease.deployment.candidateOrScheduleWrites -ne 0 -or
        $phase22BUiRelease.deployment.providerCalls -ne 0 -or
        $phase22BUiRelease.deployment.invitations -ne 0 -or
        (($phase22BUiRelease.status -in @('READY_FOR_DEPLOYMENT', 'PUBLISHED')) -and
            $phase22BUiRelease.rollback.backupCapturedReadOnly -ne $true) -or
        $phase22BUiRelease.rollback.liveRollbackTested -ne $false -or
        $phase22BUiRelease.rollback.requiresSeparateApprovalAndFreshEtags -ne $true -or
        (($phase22BUiRelease.status -in @('READY_FOR_DEPLOYMENT', 'PUBLISHED')) -and
            $phase22BUiRelease.rollback.backupManifestSha256 -cnotmatch '^[0-9a-f]{64}$')) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST_INVALID'
    }
    foreach ($resourceName in $expectedNames) {
        $pin = $phase22BResourceMap[$resourceName]
        $baselinePin = $phase22BBaselineMap[$resourceName]
        $phase22APin = $phase22ABaselineMap[$resourceName]
        $identity = $target.WebResourceIdentities[$resourceName]
        if ($null -eq $pin -or $null -eq $baselinePin -or $null -eq $phase22APin -or
            $null -eq $identity -or
            $pin.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            $pin.previousSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            $pin.previousSha256 -cne $phase22APin.sha256 -or
            $baselinePin.sha256 -cne $pin.previousSha256 -or
            $baselinePin.currentSha256 -cne $pin.previousSha256 -or
            $baselinePin.publishedSha256 -cne $pin.previousSha256 -or
            $baselinePin.servedSha256 -cne $pin.previousSha256 -or
            $baselinePin.draftCount -ne 0 -or
            $baselinePin.webResourceId -cne $identity.WebResourceId -or
            ($candidateConsoleReleaseVersion -eq '2.2B' -and
                $baselinePin.webResourceIdUnique -cne $identity.WebResourceIdUnique) -or
            $baselinePin.publishedVersion -cnotmatch '^[0-9]+$') {
            throw 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PIN_INVALID'
        }
    }
    $htmlPin = $phase22BResourceMap['os_/bso/candidate-console.html']
    $cssPin = $phase22BResourceMap['os_/bso/candidate-console.css']
    $jsPin = $phase22BResourceMap['os_/bso/candidate-console.js']
    if ($htmlPin.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
        $cssPin.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
        $jsPin.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
        $cssPin.cacheToken -cne $cssPin.sha256.Substring(0, 12) -or
        $jsPin.cacheToken -cne $jsPin.sha256.Substring(0, 12) -or
        $htmlPin.cacheReferences.javascript -cne
            "candidate-console.js?v=$($jsPin.sha256.Substring(0, 12))" -or
        $htmlPin.cacheReferences.stylesheet -cne
            "candidate-console.css?v=$($cssPin.sha256.Substring(0, 12))") {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_CACHE_PIN_INVALID'
    }
    if ($ExclusivePublishingWindowConfirmed) {
        $phase22BWindowCheck = Get-Phase22BWindowCheck `
            -Window $phase22BWindowEvidence `
            -PublishingWindow ([string]$phase22BUiRelease.exclusivePublishingWindow)
    }
    if ($Apply -and
        (-not $ExclusivePublishingWindowConfirmed -or
         $phase22BUiRelease.exclusivePublishingWindow -cne 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE')) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_EXCLUSIVE_WINDOW_REQUIRED'
    }
    if ($Apply -and
        (($RestoreFromRecoveryBackup -and $phase22BUiRelease.status -cne 'PUBLISHED') -or
         (-not $RestoreFromRecoveryBackup -and
             $phase22BUiRelease.status -cne 'READY_FOR_DEPLOYMENT'))) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_NOT_READY'
    }
    if ($ExclusivePublishingWindowConfirmed -and $null -eq $phase22BUiRelease) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_ATTESTATION_OUT_OF_SCOPE'
    }
    if ($ExclusivePublishingWindowConfirmed -and
        $phase22BUiRelease.exclusivePublishingWindow -cne 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE') {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_EXCLUSIVE_WINDOW_EVIDENCE_REQUIRED'
    }
    $developmentSourceAheadHashes = @{}
    foreach ($resource in $phase22BUiRelease.resources) {
        $developmentSourceAheadHashes[[string]$resource.name] = [string]$resource.sha256
    }
    $developmentSourceAheadUnchangedNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    )
    $sourceAheadRelease = $phase22BUiRelease
    $phase22UiRelease = $phase22BUiRelease
    if ($InspectPhase22BIdentity -or $ResumePhase22BPublishOnly) {
        foreach ($resource in $phase22BUiRelease.resources) {
            $expectedCandidateConsoleHashes[[string]$resource.name] = [string]$resource.sha256
        }
    }
}
if (-not $candidatePaginationRelease -and -not [string]::IsNullOrWhiteSpace($PreviousEnvironmentHtmlPath)) {
    throw 'Previous HTML evidence is accepted only for the Candidate pagination release.'
}
if ($DevelopmentSourceAhead) {
    $selectedDevelopmentNames = @($RefreshResourceNames | Sort-Object -CaseSensitive)
    $allowedDevelopmentNames = @($developmentSourceAheadHashes.Keys | Sort-Object -CaseSensitive)
    if (-not $RefreshExisting -or $Continue -or $CreateNewResources -or
        $ReleaseNeutralProfile -or $PublishOnly -or $ReconcilePublishOnly -or
        $RefreshResourceNames.Count -ne $allowedDevelopmentNames.Count -or
        [string]::Join('|', $selectedDevelopmentNames) -cne
            [string]::Join('|', $allowedDevelopmentNames) -or
        ($phase22UiRelease -and
            (-not [string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath) -or
             -not [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath))) -or
        (-not $phase22UiRelease -and
            ([string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath) -or
             [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath))) -or
        ($null -eq $phase22UiRelease -and
            -not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath))) {
        if ($phase22UiRelease) {
            throw 'Phase 2.2A/2.2B source-ahead refresh requires the exact reviewed three-resource set and no external configuration replacement.'
        }
        throw 'Development source-ahead refresh requires the exact reviewed resource set and matching external DEV configuration.'
    }
    foreach ($resourceName in $allowedDevelopmentNames) {
        if ($normalModeRelease -and
            $resourceName -ceq 'os_/bso/candidate-console-environment.js') {
            continue
        }
        $resource = @($allResources | Where-Object Name -CEQ $resourceName)
        if ($resource.Count -ne 1) { throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT' }
        $sourceHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($resource[0].Path))
        ).ToLowerInvariant()
        if ($sourceHash -cne $developmentSourceAheadHashes[$resourceName]) {
            throw 'CANDIDATE_CONSOLE_SOURCE_CONTENT_DRIFT'
        }
        $expectedCandidateConsoleHashes[$resourceName] = $sourceHash
    }
    if ($phase22UiRelease) {
        $html = [IO.File]::ReadAllText(
            [string]@($allResources | Where-Object Name -CEQ 'os_/bso/candidate-console.html')[0].Path
        )
        $jsHash = [string]$developmentSourceAheadHashes['os_/bso/candidate-console.js']
        $cssHash = [string]$developmentSourceAheadHashes['os_/bso/candidate-console.css']
        $jsTokens = [regex]::Matches($html, 'candidate-console\.js\?v=([0-9a-f]{12})')
        $cssTokens = [regex]::Matches($html, 'candidate-console\.css\?v=([0-9a-f]{12})')
        if ($jsTokens.Count -ne 1 -or $cssTokens.Count -ne 1 -or
            [string]$jsTokens[0].Groups[1].Value -cne $jsHash.Substring(0, 12) -or
            [string]$cssTokens[0].Groups[1].Value -cne $cssHash.Substring(0, 12)) {
            $cacheError = if ($null -ne $phase22BUiRelease) {
                'CANDIDATE_CONSOLE_PHASE_2_2B_CACHE_TOKEN_MISMATCH'
            } else {
                'CANDIDATE_CONSOLE_PHASE_2_2A_CACHE_TOKEN_MISMATCH'
            }
            throw $cacheError
        }
    }
}
foreach ($resourceName in $canonicalCandidateConsoleNames) {
    if ($normalModeRelease -and
        $resourceName -ceq 'os_/bso/candidate-console-environment.js') {
        continue
    }
    if ($expectedCandidateConsoleHashes[$resourceName] -notmatch '^[0-9a-f]{64}$') {
        throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
    }
    $unchangedSourceAheadResource = $DevelopmentSourceAhead -and
        $resourceName -cin $developmentSourceAheadUnchangedNames
    if ($resourceName -notin $acceptedPublicationHashes.Keys -and
        -not $unchangedSourceAheadResource) {
        $sourceResource = @($allResources | Where-Object Name -CEQ $resourceName)
        if ($sourceResource.Count -ne 1) {
            throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
        }
        $sourceHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($sourceResource[0].Path))
        ).ToLowerInvariant()
        if ($sourceHash -cne $expectedCandidateConsoleHashes[$resourceName]) {
            throw 'RELEASE_INPUT_INTEGRITY_FAILURE'
        }
    }
}
$script:ApiRoot = $target.OrganizationUrl + '/api/data/v9.2/'
$relativeEvidencePath = [IO.Path]::GetRelativePath($repositoryRoot, [IO.Path]::GetFullPath($EvidencePath))
$script:AccessToken = $null
$script:Counts = @{ GET = 0; POST = 0; PATCH = 0; SERVED_GET = 0 }
$script:Journal = $null
$script:JournalPath = $EvidencePath
$script:RefreshContentChecks = [System.Collections.Generic.List[object]]::new()
$script:RefreshBaselineResources = [System.Collections.Generic.List[object]]::new()
$capturedRecoveryBackup = $null

if ($EnvironmentName -cne $target.EnvironmentName -or
    $OrganizationUrl.TrimEnd('/') -cne $target.OrganizationUrl -or
    $ExpectedEnvironmentId -ine $target.EnvironmentId -or
    $ExpectedOrganizationId -ine $target.OrganizationId -or
    ($RefreshExisting -and $CreateNewResources) -or
    ($PublishOnly -and (-not $Apply -or -not $RefreshExisting -or -not $ReleaseNeutralProfile -or
        $Continue -or $CreateNewResources -or $RefreshResourceNames.Count -ne 5)) -or
    ($CreateNewResources -and ($Continue -or $RefreshResourceNames.Count -ne 2)) -or
    ($isMinutePreciseRelease -and
        ($PublishOnly -or $ReconcilePublishOnly -or $ResumePhase22BPublishOnly -or
         $InspectPhase22BIdentity)) -or
    ($RestoreFromRecoveryBackup -and
        (-not $Apply -or -not $RefreshExisting -or -not $isMinutePreciseRelease -or
         $Continue -or $ReleaseNeutralProfile -or $DevelopmentSourceAhead -or
         $PublishOnly -or $ReconcilePublishOnly -or $ResumePhase22BPublishOnly -or
         $InspectPhase22BIdentity -or $CreateNewResources -or
         $RefreshResourceNames.Count -ne 3 -or
         $phase22BUiRelease.status -cne 'PUBLISHED' -or
         [string]::IsNullOrWhiteSpace($RecoveryBackupManifestPath) -or
         [string]$RollbackApprovalCommit -cnotmatch '^[0-9a-f]{40}$')) -or
    (-not $RestoreFromRecoveryBackup -and
        -not [string]::IsNullOrWhiteSpace($RollbackApprovalCommit)) -or
    ($InspectPhase22BIdentity -and
        (-not $RefreshExisting -or $Apply -or $Continue -or $ReleaseNeutralProfile -or
         $DevelopmentSourceAhead -or $PublishOnly -or $ReconcilePublishOnly -or
         $ResumePhase22BPublishOnly -or
         $CreateNewResources -or $ExclusivePublishingWindowConfirmed -or
         $RefreshResourceNames.Count -ne 3 -or
         $null -eq $phase22BUiRelease -or
         -not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath) -or
         -not [string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath) -or
         -not [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath))) -or
    (-not $ResumePhase22BPublishOnly -and
        ($candidateConsoleReleaseVersion -notin @('2.2C', '2.3', '2.4') -or -not $Apply) -and
        -not [string]::IsNullOrWhiteSpace($RecoveryBackupManifestPath)) -or
    ($Apply -and $candidateConsoleReleaseVersion -in @('2.2C', '2.3', '2.4') -and
        -not $ResumePhase22BPublishOnly -and
        [string]::IsNullOrWhiteSpace($RecoveryBackupManifestPath)) -or
    ($ResumePhase22BPublishOnly -and
        (-not $Apply -or -not $RefreshExisting -or $Continue -or $ReleaseNeutralProfile -or
         $DevelopmentSourceAhead -or $PublishOnly -or $ReconcilePublishOnly -or
         $InspectPhase22BIdentity -or $CreateNewResources -or
         -not $ExclusivePublishingWindowConfirmed -or
         $RefreshResourceNames.Count -ne 3 -or
         $null -eq $phase22BUiRelease -or
         -not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath) -or
         [string]::IsNullOrWhiteSpace($RecoveryBackupManifestPath) -or
         -not [string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath) -or
         -not [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath))) -or
    -not [IO.Path]::IsPathFullyQualified($EvidencePath) -or
    $relativeEvidencePath -eq '.' -or
    (-not [IO.Path]::IsPathRooted($relativeEvidencePath) -and $relativeEvidencePath -notmatch '^\.\.(\\|$)') -or
    ((Test-Path -LiteralPath $EvidencePath) -and -not ($Continue -or $ReconcilePublishOnly)) -or
    ($Continue -and (-not (Test-Path -LiteralPath $EvidencePath -PathType Leaf) -or $RefreshExisting)) -or
    ($RefreshExisting -and -not $Apply -and (Test-Path -LiteralPath $EvidencePath) -and
        -not $ReconcilePublishOnly) -or
    ($ReconcilePublishOnly -and -not (Test-Path -LiteralPath $EvidencePath -PathType Leaf))) {
    throw 'Candidate Console target or new evidence path is not exact.'
}
if ($RefreshResourceNames.Count -gt 0) {
    if ($Continue -or (-not $RefreshExisting -and -not $CreateNewResources)) {
        throw 'Exact resource selection is supported only by a fresh refresh or new-resource creation.'
    }
    $uniqueRefreshResourceNames = @($RefreshResourceNames | Select-Object -Unique)
    if ($uniqueRefreshResourceNames.Count -ne $RefreshResourceNames.Count) {
        throw 'Exact refresh resource selection contains duplicates.'
    }
    $resources = @($allResources | Where-Object { $RefreshResourceNames -ccontains $_.Name })
    if ($resources.Count -ne $RefreshResourceNames.Count) {
        throw 'Exact refresh resource selection did not resolve every requested resource.'
    }
}
if ($InspectPhase22BIdentity -and
    [string]::Join('|', @($RefreshResourceNames | Sort-Object -CaseSensitive)) -cne
        [string]::Join('|', @($phase22BUiRelease.resources | ForEach-Object name | Sort-Object -CaseSensitive))) {
    throw 'Phase 2.2B identity inspection requires exactly the three approved Candidate Console resources.'
}
if ($ResumePhase22BPublishOnly -and
    [string]::Join('|', @($RefreshResourceNames | Sort-Object -CaseSensitive)) -cne
        [string]::Join('|', @($phase22BUiRelease.resources | ForEach-Object name | Sort-Object -CaseSensitive))) {
    throw 'Phase 2.2B publish-only recovery requires exactly the three approved Candidate Console resources.'
}
if ($PublishOnly) {
    $selectedResourceNames = @($resources | ForEach-Object Name | Sort-Object)
    if ([string]::Join('|', $selectedResourceNames) -cne
        [string]::Join('|', $canonicalCandidateConsoleNames)) {
        throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
    }
    if (-not [string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath) -or
        -not [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath) -or
        -not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath)) {
        throw 'Publish-only mode does not accept replacement content or a baseline snapshot path.'
    }
}
if ($ReconcilePublishOnly) {
    $selectedResourceNames = @($resources | ForEach-Object Name | Sort-Object)
    if ($Apply -or $PublishOnly -or $Continue -or $CreateNewResources -or
        $RefreshResourceNames.Count -ne 5 -or
        [string]::Join('|', $selectedResourceNames) -cne
            [string]::Join('|', $canonicalCandidateConsoleNames) -or
        -not [string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath) -or
        -not [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath) -or
        -not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath)) {
        throw 'Read-only publication reconciliation requires the exact five-resource set and an existing journal.'
    }
}
if ($ReleaseNeutralProfile -and -not $PublishOnly -and -not $ReconcilePublishOnly) {
    $releaseNeutralResourceNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console.html'
    )
    $selectedResourceNames = @($resources | ForEach-Object Name | Sort-Object)
    $expectedResourceNames = @($releaseNeutralResourceNames | Sort-Object)
    if (-not $RefreshExisting -or $Continue -or $CreateNewResources -or
        $RefreshResourceNames.Count -ne 2 -or
        [string]::Join('|', $selectedResourceNames) -cne [string]::Join('|', $expectedResourceNames)) {
        throw 'Release-neutral refresh is restricted to the existing environment configuration and matching HTML resources.'
    }
}
if (-not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath)) {
    $baselineFullPath = [IO.Path]::GetFullPath($BaselineSnapshotPath)
    $relativeBaselinePath = [IO.Path]::GetRelativePath($repositoryRoot, $baselineFullPath)
    $phase22BaselineCapture = $null -ne $phase22UiRelease -and
        $DevelopmentSourceAhead -and $RefreshExisting -and -not $Apply -and -not $Continue -and
        $resources.Count -eq 3
    if ((-not $ReleaseNeutralProfile -and -not $phase22BaselineCapture) -or
        -not $RefreshExisting -or $Apply -or $Continue -or
        $relativeBaselinePath -eq '.' -or
        (-not [IO.Path]::IsPathRooted($relativeBaselinePath) -and
         $relativeBaselinePath -notmatch '^\.\.(\\|$)') -or
        (Test-Path -LiteralPath $baselineFullPath) -or
        -not (Test-Path -LiteralPath (Split-Path -Parent $baselineFullPath) -PathType Container)) {
        throw 'Baseline snapshot capture requires a new external path and a read-only release-neutral or exact Phase 2.2A/2.2B existing-resource preflight.'
    }
    if (-not [string]::IsNullOrWhiteSpace($RecoveryBackupOutputDirectoryPath)) {
        $recoveryOutputFullPath = [IO.Path]::GetFullPath($RecoveryBackupOutputDirectoryPath)
        $relativeRecoveryOutputPath = [IO.Path]::GetRelativePath(
            $repositoryRoot,
            $recoveryOutputFullPath
        )
        if ($candidateConsoleReleaseVersion -notin @('2.2C', '2.3', '2.4') -or
            -not $DevelopmentSourceAhead -or -not $RefreshExisting -or $Apply -or $Continue -or
            $ResumePhase22BPublishOnly -or
            [string]::IsNullOrWhiteSpace($BaselineSnapshotPath) -or
            $relativeRecoveryOutputPath -eq '.' -or
            (-not [IO.Path]::IsPathRooted($relativeRecoveryOutputPath) -and
             $relativeRecoveryOutputPath -notmatch '^\.\.(\\|$)') -or
            (Test-Path -LiteralPath $recoveryOutputFullPath) -or
            -not (Test-Path -LiteralPath (Split-Path -Parent $recoveryOutputFullPath) -PathType Container)) {
            throw 'CANDIDATE_CONSOLE_RECOVERY_BACKUP_OUTPUT_PATH_INVALID'
        }
    }
}
if ($CreateNewResources) {
    $newResourceAllowlist = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    )
    if ($resources.Count -ne 2 -or
        @($resources | Where-Object { $_.Name -notin $newResourceAllowlist }).Count -ne 0 -or
        @($resources | ForEach-Object Name | Select-Object -Unique).Count -ne 2) {
        throw 'New-resource creation is restricted to the two exact Candidate Console configuration resources.'
    }
}
function Assert-ExternalResourcePath {
    param([Parameter(Mandatory)][string]$Path)
    $fullPath = [IO.Path]::GetFullPath($Path)
    $relativePath = [IO.Path]::GetRelativePath($repositoryRoot, $fullPath)
    if ($relativePath -eq '.' -or
        (-not [IO.Path]::IsPathRooted($relativePath) -and
         $relativePath -notmatch '^\.\.(\\|$)')) {
        throw 'Generated environment files must remain outside the repository.'
    }
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw 'An external generated environment file is missing.'
    }
    return $fullPath
}

$hasEnvironmentResource = $resources.Name -ccontains 'os_/bso/candidate-console-environment.js'
$hasHtmlResource = $resources.Name -ccontains 'os_/bso/candidate-console.html'
$environmentConfiguration = $null
$configurationHash = $null
if (-not ($PublishOnly -or $ReconcilePublishOnly) -and
    ($hasEnvironmentResource -or $hasHtmlResource) -and -not $phase22UiRelease) {
    if ([string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath)) {
        throw 'The selected configuration or HTML refresh requires an externally generated environment configuration.'
    }
    $EnvironmentConfigurationPath = Assert-ExternalResourcePath -Path $EnvironmentConfigurationPath
    $configurationSource = [IO.File]::ReadAllText($EnvironmentConfigurationPath)
    $configurationMatch = [regex]::Match(
        $configurationSource,
        '(?s)const configuration = (?<json>\{.*?\});'
    )
    if (-not $configurationMatch.Success) {
        throw 'The external environment configuration does not match the generated resource format.'
    }
    try { $environmentConfiguration = $configurationMatch.Groups['json'].Value | ConvertFrom-Json }
    catch { throw 'The external environment configuration is invalid JSON.' }
    if ($ReleaseNeutralProfile) {
        $expectedConfigurationProperties = @(
            'mode', 'environmentId', 'organizationId', 'organizationUrl',
            'candidateCoreEnabled', 'syntheticDataOnly',
            'normalModeEnabled', 'devDirectWriteFallbackEnabled', 'diagnosticsMode'
        )
        $actualConfigurationProperties = @($environmentConfiguration.PSObject.Properties.Name | Sort-Object)
        $expectedConfigurationProperties = @($expectedConfigurationProperties | Sort-Object)
        if ([string]::Join('|', $actualConfigurationProperties) -cne
                [string]::Join('|', $expectedConfigurationProperties) -or
            [string]$environmentConfiguration.mode -cne 'UNCONFIGURED' -or
            -not [string]::IsNullOrWhiteSpace([string]$environmentConfiguration.environmentId) -or
            -not [string]::IsNullOrWhiteSpace([string]$environmentConfiguration.organizationId) -or
            -not [string]::IsNullOrWhiteSpace([string]$environmentConfiguration.organizationUrl) -or
            $environmentConfiguration.candidateCoreEnabled -ne $false -or
            $environmentConfiguration.syntheticDataOnly -ne $true -or
            $environmentConfiguration.normalModeEnabled -ne $false -or
            $environmentConfiguration.devDirectWriteFallbackEnabled -ne $false -or
            [string]$environmentConfiguration.diagnosticsMode -cne 'OFF') {
            throw 'The generated environment configuration does not match the fail-closed release-neutral policy.'
        }
    } elseif ([string]$environmentConfiguration.mode -cne 'DEV' -or
        [string]$environmentConfiguration.environmentId -ine $target.EnvironmentId -or
        [string]$environmentConfiguration.organizationId -ine $target.OrganizationId -or
        [string]$environmentConfiguration.organizationUrl.TrimEnd('/') -cne $target.OrganizationUrl -or
        $environmentConfiguration.candidateCoreEnabled -ne $true -or
        $environmentConfiguration.syntheticDataOnly -ne $true -or
        $environmentConfiguration.devDirectWriteFallbackEnabled -isnot [bool] -or
        [string]$environmentConfiguration.diagnosticsMode -notin @('OFF', 'SAFE') -or
        [string]$environmentConfiguration.candidateOperationMode -notin @('', 'BsoSynthetic', 'SingleUserDev') -or
        [string]$environmentConfiguration.candidateOperationMode -ceq 'SingleUserDev' -and
        ($environmentConfiguration.devDirectWriteFallbackEnabled -ne $false -or
         [string]$environmentConfiguration.diagnosticsMode -cne 'OFF' -or
         ($null -ne $environmentConfiguration.PSObject.Properties['availabilityEnabled'] -and
          ($environmentConfiguration.PSObject.Properties['availabilityEnabled'].Value -isnot [bool] -or
           $environmentConfiguration.PSObject.Properties['availabilityEnabled'].Value)))) {
        throw 'The generated environment configuration does not match the guarded DEV policy.'
    }
    if ($normalModeRelease -and
        ($environmentConfiguration.normalModeEnabled -isnot [bool] -or
         $environmentConfiguration.normalModeEnabled -ne $true -or
         [string]$environmentConfiguration.candidateOperationMode -cne 'SingleUserDev' -or
         [string]$environmentConfiguration.diagnosticsMode -cne 'OFF' -or
         $environmentConfiguration.devDirectWriteFallbackEnabled -ne $false -or
         ($null -ne $environmentConfiguration.PSObject.Properties['availabilityEnabled'] -and
          ($environmentConfiguration.PSObject.Properties['availabilityEnabled'].Value -isnot [bool] -or
           $environmentConfiguration.PSObject.Properties['availabilityEnabled'].Value)))) {
        throw 'The generated configuration does not preserve SingleUserDev while enabling explicit NORMAL mode.'
    }
    if ($normalOnlyRelease -and
        ($environmentConfiguration.normalModeEnabled -isnot [bool] -or
         $environmentConfiguration.normalModeEnabled -ne $true -or
         [string]$environmentConfiguration.candidateOperationMode -cne 'SingleUserDev' -or
         $environmentConfiguration.devDirectWriteFallbackEnabled -ne $false -or
         [string]$environmentConfiguration.diagnosticsMode -cne 'OFF' -or
         ($null -ne $environmentConfiguration.PSObject.Properties['availabilityEnabled'] -and
          ($environmentConfiguration.PSObject.Properties['availabilityEnabled'].Value -isnot [bool] -or
           $environmentConfiguration.PSObject.Properties['availabilityEnabled'].Value)))) {
        throw 'The generated configuration does not preserve NORMAL, SingleUserDev and disabled availability.'
    }
    $configurationHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($EnvironmentConfigurationPath))
    ).ToLowerInvariant()
    if ($normalModeRelease) {
        $environmentResourceName = 'os_/bso/candidate-console-environment.js'
        $developmentSourceAheadHashes[$environmentResourceName] = $configurationHash
        $expectedCandidateConsoleHashes[$environmentResourceName] = $configurationHash
        $environmentPin = @($normalModeRelease.resources | Where-Object name -CEQ $environmentResourceName)
        if ($environmentPin.Count -ne 1) {
            throw 'NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED'
        }
        $environmentPin[0].sha256 = $configurationHash
    }
    if ($candidatePaginationRelease -and
        ($environmentConfiguration.normalModeEnabled -isnot [bool] -or
         $environmentConfiguration.normalModeEnabled -ne $true -or
         [string]$environmentConfiguration.candidateOperationMode -cne 'SingleUserDev' -or
         $environmentConfiguration.devDirectWriteFallbackEnabled -ne $false -or
         [string]$environmentConfiguration.diagnosticsMode -cne 'OFF')) {
        throw 'CANDIDATE_PAGINATION_CONFIGURATION_NOT_PRESERVED'
    }
    if ($hasEnvironmentResource) {
        $environmentResource = @($resources | Where-Object Name -CEQ 'os_/bso/candidate-console-environment.js')
        if ($environmentResource.Count -ne 1) {
            throw 'The environment configuration resource selection is ambiguous.'
        }
        $environmentResource[0].Path = $EnvironmentConfigurationPath
    }
} elseif (-not ($PublishOnly -or $ReconcilePublishOnly) -and
    -not [string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath)) {
    throw 'An external environment configuration is accepted only for its resource or its matching HTML refresh.'
}
if (-not ($PublishOnly -or $ReconcilePublishOnly) -and $hasHtmlResource -and
    -not $phase22UiRelease) {
    if ([string]::IsNullOrWhiteSpace($EnvironmentHtmlPath)) {
        throw 'The HTML refresh requires an externally generated cache-busted HTML file.'
    }
    $EnvironmentHtmlPath = Assert-ExternalResourcePath -Path $EnvironmentHtmlPath
    $htmlResource = @($resources | Where-Object Name -CEQ 'os_/bso/candidate-console.html')
    if ($htmlResource.Count -ne 1) {
        throw 'The HTML resource selection is ambiguous.'
    }
    $templateHtml = [IO.File]::ReadAllText($htmlResource[0].Path)
    $configScriptPattern = 'candidate-console-environment\.js\?v=[0-9a-f]+'
    if ([regex]::Matches($templateHtml, $configScriptPattern).Count -ne 1) {
        throw 'Source HTML must contain exactly one versioned environment configuration script.'
    }
    $expectedHtml = [regex]::Replace(
        $templateHtml,
        $configScriptPattern,
        "candidate-console-environment.js?v=$($configurationHash.Substring(0, 12))"
    )
    if ([IO.File]::ReadAllText($EnvironmentHtmlPath) -cne $expectedHtml) {
        throw 'Generated HTML differs from the checked-in source except for the verified environment cache token.'
    }
    $htmlResource[0].Path = $EnvironmentHtmlPath
    if ($normalModeRelease -or $candidatePaginationRelease -or $normalOnlyRelease) {
        $htmlResourceName = 'os_/bso/candidate-console.html'
        $generatedHtmlHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($EnvironmentHtmlPath))
        ).ToLowerInvariant()
        $expectedCandidateConsoleHashes[$htmlResourceName] = $generatedHtmlHash
        $htmlPin = @($sourceAheadRelease.resources | Where-Object name -CEQ $htmlResourceName)
        if ($htmlPin.Count -ne 1) {
            throw 'CANDIDATE_CONSOLE_RELEASE_AUTHORIZATION_REQUIRED'
        }
        if ($normalOnlyRelease -and
            ($htmlPin[0].sha256 -cne 'EXTERNAL_TARGET_HTML' -or
                $htmlPin[0].templateSha256 -cnotmatch '^[0-9a-f]{64}$')) {
            throw 'NORMAL_ONLY_UI_RELEASE_AUTHORIZATION_REQUIRED'
        }
        $htmlPin[0].sha256 = $generatedHtmlHash
        if ($candidatePaginationRelease) {
            $developmentSourceAheadHashes[$htmlResourceName] = [string]$htmlPin[0].templateSha256
            if ([string]::IsNullOrWhiteSpace($PreviousEnvironmentHtmlPath)) {
                throw 'CANDIDATE_PAGINATION_PREVIOUS_HTML_REQUIRED'
            }
            $PreviousEnvironmentHtmlPath = Assert-ExternalResourcePath -Path $PreviousEnvironmentHtmlPath
            $previousHtml = [IO.File]::ReadAllText($PreviousEnvironmentHtmlPath)
            $templateToken = [regex]::Match($templateHtml, $configScriptPattern).Value
            if ([regex]::Matches($previousHtml, $configScriptPattern).Count -ne 1) {
                throw 'CANDIDATE_PAGINATION_PREVIOUS_HTML_INVALID'
            }
            $previousTemplate = [regex]::Replace($previousHtml, $configScriptPattern, $templateToken)
            $previousTemplateHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
                [Text.Encoding]::UTF8.GetBytes($previousTemplate))).ToLowerInvariant()
            if ($previousTemplateHash -cne [string]$htmlPin[0].previousTemplateSha256) {
                throw 'CANDIDATE_PAGINATION_PREVIOUS_HTML_INVALID'
            }
            $htmlPin[0].previousSha256 = [Convert]::ToHexString(
                [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($PreviousEnvironmentHtmlPath))
            ).ToLowerInvariant()
        } elseif ($normalOnlyRelease) {
            $developmentSourceAheadHashes[$htmlResourceName] = [string]$htmlPin[0].templateSha256
        }
    }
} elseif (-not ($PublishOnly -or $ReconcilePublishOnly) -and
    -not [string]::IsNullOrWhiteSpace($EnvironmentHtmlPath)) {
    throw 'An external HTML resource is accepted only when that exact HTML resource is selected.'
}
$publishLabel = "$($resources.Count) exact web resources scoped PublishXml"
$finalDispatchName = if ($CreateNewResources -or $RefreshExisting) {
    $publishLabel
} else {
    'srapp sitemap + scoped PublishXml'
}
foreach ($resource in $resources) {
    $resource.Path = [IO.Path]::GetFullPath($resource.Path)
    if (-not (Test-Path -LiteralPath $resource.Path -PathType Leaf)) {
        throw "Candidate Console local resource is missing: $($resource.Name)"
    }
}

function Save-Journal {
    if ($null -eq $script:Journal) { return }
    $temporaryPath = $script:JournalPath + '.tmp'
    [IO.File]::WriteAllText(
        $temporaryPath,
        (ConvertTo-Json -InputObject $script:Journal -Depth 20),
        [Text.UTF8Encoding]::new($false)
    )
    if (Test-Path -LiteralPath $script:JournalPath) {
        [IO.File]::Move($temporaryPath, $script:JournalPath, $true)
    } else {
        [IO.File]::Move($temporaryPath, $script:JournalPath)
    }
}

function Stop-PublishOnlyPreflight {
    param([Parameter(Mandatory)][string]$FailureCode)
    if ($null -ne $script:Journal -and $script:Journal.PublishXml -ceq 'NOT_DISPATCHED') {
        $script:Journal.Result = 'PUBLISH_ONLY_PREFLIGHT_BLOCKED'
        $script:Journal.PreflightFailure = $FailureCode
        $script:Journal.RequestCounts = $script:Counts
        foreach ($entry in $script:Journal.Dispatches) {
            if ($entry.State -in @('PLANNED', 'PREPUBLISH_GET_RECONCILED')) {
                $entry.State = 'BLOCKED_BEFORE_DISPATCH'
            }
        }
        Save-Journal
    }
    throw $FailureCode
}

function Invoke-DataverseRequest {
    param(
        [Parameter(Mandatory)][ValidateSet('GET', 'POST', 'PATCH')][string]$Method,
        [Parameter(Mandatory)][string]$Path,
        [object]$Body,
        [switch]$WithSolutionHeader,
        [string]$ETag
    )
    $uri = [Uri]($script:ApiRoot + $Path)
    if ($uri.Scheme -cne 'https' -or
        $uri.Authority -ine ([Uri]$target.OrganizationUrl).Authority -or
        $uri.AbsolutePath -notmatch '^/api/data/v9\.2/' -or $uri.UserInfo -or $uri.Fragment) {
        throw 'Candidate Console request is outside the verified VN LMV IT Web API.'
    }
    $headers = @{
        Authorization = "Bearer $script:AccessToken"
        Accept = 'application/json'
        'OData-Version' = '4.0'
        'OData-MaxVersion' = '4.0'
        Consistency = 'Strong'
    }
    if ($WithSolutionHeader) { $headers['MSCRM.SolutionUniqueName'] = $target.SolutionUniqueName }
    if ($ETag) { $headers['If-Match'] = $ETag }
    $arguments = @{
        Uri = $uri
        Method = $Method
        Headers = $headers
        MaximumRetryCount = 0
        MaximumRedirection = 0
        TimeoutSec = 120
        SkipHttpErrorCheck = $true
    }
    if ($Method -ne 'GET') {
        if ($null -eq $Body) { throw 'Candidate Console write requires an exact body.' }
        $arguments.Body = ConvertTo-Json -InputObject $Body -Depth 20 -Compress
        $arguments.ContentType = 'application/json; charset=utf-8'
        $script:Counts[$Method]++
    } else { $script:Counts.GET++ }
    try { Invoke-WebRequest @arguments }
    catch {
        if ($Method -ne 'GET') {
            throw 'Candidate Console write outcome is uncertain; stop without retry.'
        }
        throw 'Candidate Console read failed.'
    }
}

function Get-DataverseJson {
    param([string]$Path)
    $response = Invoke-DataverseRequest -Method GET -Path $Path
    if ([int]$response.StatusCode -lt 200 -or [int]$response.StatusCode -ge 300) {
        throw 'Candidate Console preflight/reconciliation GET returned an unsuccessful status.'
    }
    if ([string]::IsNullOrWhiteSpace([string]$response.Content)) { return $null }
    $response.Content | ConvertFrom-Json
}

function Get-ServedWebResourceState {
    param([Parameter(Mandatory)][pscustomobject]$Resource)
    $expectedHash = [string]$expectedCandidateConsoleHashes[$Resource.Name]
    $query = if ($expectedHash -match '^[0-9a-f]{64}$') {
        "?v=$($expectedHash.Substring(0, 12))"
    } else {
        ''
    }
    $uri = [Uri]("$($target.OrganizationUrl.TrimEnd('/'))/WebResources/$($Resource.Name)$query")
    if ($uri.Scheme -cne 'https' -or
        $uri.Authority -ine ([Uri]$target.OrganizationUrl).Authority -or
        $uri.AbsolutePath -cne "/WebResources/$($Resource.Name)" -or
        $uri.UserInfo -or $uri.Fragment) {
        throw 'Candidate Console served-resource request is outside the verified VN LMV IT origin.'
    }
    try {
        $response = Invoke-WebRequest -Uri $uri -Method GET -Headers @{
            Authorization = "Bearer $script:AccessToken"
            'Cache-Control' = 'no-cache'
        } -MaximumRetryCount 0 -MaximumRedirection 0 -TimeoutSec 120 -SkipHttpErrorCheck
    } catch {
        throw 'Candidate Console served-resource read failed.'
    }
    $script:Counts.SERVED_GET++
    if ([int]$response.StatusCode -lt 200 -or [int]$response.StatusCode -ge 300) {
        throw 'Candidate Console served-resource read returned an unsuccessful status.'
    }
    $bytes = [byte[]]$response.RawContentStream.ToArray()
    if ($bytes.Length -eq 0) {
        throw 'Candidate Console served-resource response was empty.'
    }
    [pscustomobject]@{
        Sha256 = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData($bytes)
        ).ToLowerInvariant()
        CacheControl = [string]$response.Headers['Cache-Control']
        ETag = [string]$response.Headers['ETag']
        LastModified = [string]$response.Headers['Last-Modified']
    }
}

function Get-CurrentWebResource {
    param([Parameter(Mandatory)][string]$ResourceId)
    $currentVersions = Get-DataverseJson -Path (
        "$($target.WebResourceEntitySet)/Microsoft.Dynamics.CRM.RetrieveUnpublishedMultiple()?" +
        "%24select=webresourceid,webresourceidunique,name,displayname,webresourcetype,content,componentstate,modifiedon,versionnumber&" +
        "%24filter=webresourceid%20eq%20$ResourceId"
    )
    $currentRows = @($currentVersions.value | Where-Object {
        [string]$_.webresourceid -ieq $ResourceId
    })
    if ($currentRows.Count -ne 1) {
        throw 'Current Candidate Console web resource evidence is missing or ambiguous.'
    }
    [pscustomobject]@{ ReadPath = 'RetrieveUnpublishedMultiple'; Row = $currentRows[0] }
}

function Test-WebResourceLayerEquivalence {
    param(
        [AllowNull()][string]$PublishedSha256,
        [AllowNull()][string]$CurrentSha256,
        [AllowNull()][string]$EffectiveSha256,
        [Parameter(Mandatory)][string]$ExpectedSha256
    )
    $hashPattern = '^[0-9a-f]{64}$'
    $publishedPresent = $PublishedSha256 -match $hashPattern
    $currentPresent = $CurrentSha256 -match $hashPattern
    $effectivePresent = $EffectiveSha256 -match $hashPattern
    [pscustomobject]@{
        PublishedEvidencePresent = $publishedPresent
        CurrentEvidencePresent = $currentPresent
        EffectiveEvidencePresent = $effectivePresent
        PublishedMatchesCurrent = $publishedPresent -and $currentPresent -and
            $PublishedSha256 -ieq $CurrentSha256
        PublishedMatchesExpected = $publishedPresent -and
            $PublishedSha256 -ieq $ExpectedSha256
        CurrentMatchesExpected = $currentPresent -and
            $CurrentSha256 -ieq $ExpectedSha256
        EffectiveMatchesPublished = $effectivePresent -and $publishedPresent -and
            $EffectiveSha256 -ieq $PublishedSha256
        EffectiveMatchesExpected = $effectivePresent -and
            $EffectiveSha256 -ieq $ExpectedSha256
        IsReconciled = $publishedPresent -and $currentPresent -and
            $effectivePresent -and
            $PublishedSha256 -ieq $CurrentSha256 -and
            $PublishedSha256 -ieq $ExpectedSha256 -and
            $CurrentSha256 -ieq $ExpectedSha256 -and
            $EffectiveSha256 -ieq $ExpectedSha256
    }
}

function Test-WebResourceDefinitionEquivalence {
    param(
        [AllowNull()][string]$PublishedSha256,
        [AllowNull()][string]$CurrentSha256,
        [Parameter(Mandatory)][string]$ExpectedSha256
    )
    $hashPattern = '^[0-9a-f]{64}$'
    $publishedPresent = $PublishedSha256 -match $hashPattern
    $currentPresent = $CurrentSha256 -match $hashPattern
    [pscustomobject]@{
        PublishedEvidencePresent = $publishedPresent
        CurrentEvidencePresent = $currentPresent
        IsReconciled = $publishedPresent -and $currentPresent -and
            $PublishedSha256 -ieq $CurrentSha256 -and
            $PublishedSha256 -ieq $ExpectedSha256 -and
            $CurrentSha256 -ieq $ExpectedSha256
    }
}

function New-CandidateConsolePublishParameterXml {
    param(
        [Parameter(Mandatory)][string[]]$WebResourceIds
    )
    if ($WebResourceIds.Count -eq 0 -or
        @($WebResourceIds | Select-Object -Unique).Count -ne $WebResourceIds.Count) {
        throw 'Candidate Console PublishXml resource identity list is empty or duplicated.'
    }
    foreach ($resourceId in $WebResourceIds) {
        $resourceGuid = [Guid]::Empty
        if (-not [Guid]::TryParse($resourceId, [ref]$resourceGuid)) {
            throw 'Candidate Console PublishXml WebResource identity is invalid.'
        }
    }
    $webresourceXml = [System.Text.StringBuilder]::new()
    [void]$webresourceXml.Append('<webresources>')
    foreach ($resourceId in $WebResourceIds) {
        [void]$webresourceXml.Append("<webresource>$resourceId</webresource>")
    }
    [void]$webresourceXml.Append('</webresources>')
    "<importexportxml>$($webresourceXml.ToString())</importexportxml>"
}

function Get-ExactWebResourceState {
    param(
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][string]$ResourceId,
        [switch]$AllowDistinctDraftUniqueId,
        [switch]$AllowPublishedUniqueIdChange
    )
    $current = Get-CurrentWebResource -ResourceId $ResourceId
    $published = Get-DataverseJson -Path (
        "$($target.WebResourceEntitySet)($ResourceId)?" +
        "%24select=webresourceid,webresourceidunique,name,displayname,webresourcetype,content,componentstate,modifiedon,versionnumber"
    )
    if ($null -eq $published) {
        throw 'Published Candidate Console web resource evidence is missing.'
    }
    foreach ($row in @($current.Row, $published)) {
        if (-not (Test-Phase22BStableResourceIdentity -Row $row `
                -Resource $Resource -ResourceId $ResourceId)) {
            throw 'Candidate Console web resource identity changed during publish-only reconciliation.'
        }
    }
    $currentUniqueId = [Guid]::Empty
    $publishedUniqueId = [Guid]::Empty
    if (-not [Guid]::TryParse([string]$current.Row.webresourceidunique, [ref]$currentUniqueId) -or
        -not [Guid]::TryParse([string]$published.webresourceidunique, [ref]$publishedUniqueId) -or
        ($currentUniqueId -ne $publishedUniqueId -and -not $AllowDistinctDraftUniqueId)) {
        throw "Published and current Candidate Console web resource unique identities differ: $($Resource.Name); current=$($current.Row.webresourceidunique); published=$($published.webresourceidunique)."
    }
    try {
        $currentBytes = [Convert]::FromBase64String([string]$current.Row.content)
        $publishedBytes = [Convert]::FromBase64String([string]$published.content)
    } catch {
        throw 'Candidate Console web resource content is invalid during publish-only reconciliation.'
    }
    $currentSha256 = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($currentBytes)
    ).ToLowerInvariant()
    $publishedSha256 = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($publishedBytes)
    ).ToLowerInvariant()
    $effectiveSha256 = $null
    $effectiveEvidence = 'NOT_VERIFIED'
    $servedHeaders = $null
    if ($null -ne $phase22UiRelease) {
        $served = Get-ServedWebResourceState -Resource $Resource
        $effectiveSha256 = $served.Sha256
        $effectiveEvidence = 'AUTHENTICATED_DIRECT_WEBRESOURCE_GET'
        $servedHeaders = [ordered]@{
            CacheControl = $served.CacheControl
            ETag = $served.ETag
            LastModified = $served.LastModified
        }
    }
    if ($null -ne $phase22BUiRelease -and
        $phase22BResourceMap.ContainsKey($Resource.Name)) {
        $expectedIdentity = $target.WebResourceIdentities[$Resource.Name]
        if ($null -eq $expectedIdentity -or
            $ResourceId -ine [string]$expectedIdentity.WebResourceId -or
            (-not $AllowPublishedUniqueIdChange -and
                [string]$published.webresourceidunique -ine [string]$expectedIdentity.WebResourceIdUnique)) {
            throw 'CANDIDATE_CONSOLE_PHASE_2_2B_RESOURCE_IDENTITY_MISMATCH'
        }
    }
    [pscustomobject]@{
        Name = $Resource.Name
        DisplayName = $Resource.DisplayName
        Type = $Resource.Type
        WebResourceId = $ResourceId
        CurrentWebResourceIdUnique = [string]$current.Row.webresourceidunique
        PublishedWebResourceIdUnique = [string]$published.webresourceidunique
        WebResourceIdUnique = [string]$published.webresourceidunique
        CurrentReadPath = $current.ReadPath
        CurrentSha256 = $currentSha256
        PublishedSha256 = $publishedSha256
        EffectiveSha256 = $effectiveSha256
        EffectiveEvidence = $effectiveEvidence
        ServedHeaders = $servedHeaders
        CurrentComponentState = $current.Row.componentstate
        PublishedComponentState = $published.componentstate
        CurrentVersionNumber = [string]$current.Row.versionnumber
        PublishedVersionNumber = [string]$published.versionnumber
        CurrentETag = if ($null -ne $current.Row.PSObject.Properties['@odata.etag']) {
            [string]$current.Row.'@odata.etag'
        } else { '' }
        PublishedETag = if ($null -ne $published.PSObject.Properties['@odata.etag']) {
            [string]$published.'@odata.etag'
        } else { '' }
        ServedETag = if ($null -ne $servedHeaders) {
            [string]$servedHeaders.ETag
        } else { '' }
        CurrentModifiedOn = $current.Row.modifiedon
        PublishedModifiedOn = $published.modifiedon
        CurrentContentBase64 = [Convert]::ToBase64String($currentBytes)
        PublishedContentBase64 = [Convert]::ToBase64String($publishedBytes)
        PublishedMatchesCurrent = [Convert]::ToBase64String($currentBytes) -ceq
            [Convert]::ToBase64String($publishedBytes)
    }
}

function Test-Phase22BPublishableDraft {
    param(
        [Parameter(Mandatory)][pscustomobject]$State,
        [Parameter(Mandatory)][string]$ExpectedCurrentSha256,
        [Parameter(Mandatory)][string]$ExpectedPublishedSha256
    )
    $currentVersion = [long]0
    $publishedVersion = [long]0
    $versionsValid = [long]::TryParse([string]$State.CurrentVersionNumber, [ref]$currentVersion) -and
        [long]::TryParse([string]$State.PublishedVersionNumber, [ref]$publishedVersion)
    $failures = [System.Collections.Generic.List[string]]::new()
    if ($State.CurrentSha256 -cne $ExpectedCurrentSha256) {
        [void]$failures.Add('CURRENT_SOURCE_HASH_MISMATCH')
    }
    if ($State.PublishedSha256 -cne $ExpectedPublishedSha256 -or
        $State.EffectiveSha256 -cne $ExpectedPublishedSha256) {
        [void]$failures.Add('PUBLISHED_OR_SERVED_BASELINE_HASH_MISMATCH')
    }
    if ([int]$State.CurrentComponentState -ne 1 -or
        [int]$State.PublishedComponentState -ne 0) {
        [void]$failures.Add('DRAFT_OR_PUBLISHED_COMPONENT_STATE_MISMATCH')
    }
    if (-not $versionsValid -or $currentVersion -ne ($publishedVersion + 1)) {
        [void]$failures.Add('DRAFT_VERSION_IS_NOT_SINGLE_UNPUBLISHED_SUCCESSOR')
    }
    if ([string]::IsNullOrWhiteSpace($State.CurrentETag) -or
        [string]::IsNullOrWhiteSpace($State.PublishedETag) -or
        $State.CurrentETag -cne ('W/"' + $State.CurrentVersionNumber + '"') -or
        $State.PublishedETag -cne ('W/"' + $State.PublishedVersionNumber + '"')) {
        [void]$failures.Add('WEBRESOURCE_ETAG_MISSING_OR_VERSION_MISMATCH')
    }
    [pscustomobject]@{
        IsPublishable = $failures.Count -eq 0
        Failures = @($failures)
    }
}

function Test-Phase22CSourceBaseline {
    param(
        [Parameter(Mandatory)][pscustomobject]$State,
        [Parameter(Mandatory)][string]$ExpectedSha256,
        [Parameter(Mandatory)][string]$ExpectedVersion
    )
    $version = [long]0
    [long]::TryParse($ExpectedVersion, [ref]$version) -and
        $State.CurrentSha256 -ceq $ExpectedSha256 -and
        $State.PublishedSha256 -ceq $ExpectedSha256 -and
        $State.EffectiveSha256 -ceq $ExpectedSha256 -and
        $State.PublishedMatchesCurrent -eq $true -and
        [int]$State.CurrentComponentState -eq 0 -and
        [int]$State.PublishedComponentState -eq 0 -and
        [string]$State.CurrentVersionNumber -ceq $ExpectedVersion -and
        [string]$State.PublishedVersionNumber -ceq $ExpectedVersion -and
        [string]$State.CurrentWebResourceIdUnique -ceq [string]$State.PublishedWebResourceIdUnique -and
        [string]$State.CurrentETag -ceq ('W/"' + $ExpectedVersion + '"') -and
        [string]$State.PublishedETag -ceq ('W/"' + $ExpectedVersion + '"')
}

function Test-Phase22CReconciliationState {
    param(
        [Parameter(Mandatory)][pscustomobject]$State,
        [Parameter(Mandatory)][string]$SourceSha256,
        [Parameter(Mandatory)][string]$BaselineSha256,
        [Parameter(Mandatory)][string]$BaselineVersion,
        [switch]$PublishOnly,
        [switch]$AllowMatchingDrafts
    )
    if ($PublishOnly -or $AllowMatchingDrafts) {
        $matchingDraft = [string]$State.PublishedVersionNumber -ceq $BaselineVersion -and
            (Test-Phase22BPublishableDraft -State $State `
            -ExpectedCurrentSha256 $SourceSha256 `
            -ExpectedPublishedSha256 $BaselineSha256).IsPublishable
        if ($PublishOnly -or $matchingDraft) { return $matchingDraft }
    }
    Test-Phase22CSourceBaseline -State $State -ExpectedSha256 $BaselineSha256 `
        -ExpectedVersion $BaselineVersion
}

function Test-Phase22BStableResourceIdentity {
    param(
        [Parameter(Mandatory)][pscustomobject]$Row,
        [Parameter(Mandatory)][pscustomobject]$Resource,
        [Parameter(Mandatory)][string]$ResourceId
    )
    [string]$Row.webresourceid -ieq $ResourceId -and
        [string]$Row.name -ceq $Resource.Name -and
        [string]$Row.displayname -ceq $Resource.DisplayName -and
        [int]$Row.webresourcetype -eq $Resource.Type
}

function Test-Phase22BRecoveryBackup {
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$ExpectedEnvironment,
        [Parameter(Mandatory)][string]$ExpectedApp,
        [Parameter(Mandatory)][string]$ExpectedSolution,
        [Parameter(Mandatory)][string]$ExpectedManifestSha256,
        [string]$ExpectedCapturePurpose = 'Read-only Phase 2.2B LIVE pre-release rollback capture',
        [Parameter(Mandatory)][hashtable]$ResourceIdentities,
        [Parameter(Mandatory)][hashtable]$ReleaseResources,
        [Parameter(Mandatory)][string[]]$ResourceNames,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [switch]$AllowPublishedLayerUniqueIdDifference
    )
    if (-not [IO.Path]::IsPathFullyQualified($ManifestPath) -or
        -not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        throw 'PHASE_2_2B_RECOVERY_BACKUP_MANIFEST_MISSING'
    }
    $fullManifestPath = [IO.Path]::GetFullPath($ManifestPath)
    $fullRepositoryRoot = [IO.Path]::GetFullPath($RepositoryRoot).TrimEnd('\') + '\'
    if ($fullManifestPath.StartsWith($fullRepositoryRoot, [StringComparison]::OrdinalIgnoreCase) -or
        ([IO.File]::GetAttributes($fullManifestPath) -band [IO.FileAttributes]::ReadOnly) -eq 0) {
        throw 'PHASE_2_2B_RECOVERY_BACKUP_MANIFEST_LOCATION_OR_ATTRIBUTE_INVALID'
    }
    $manifestBytes = [IO.File]::ReadAllBytes($fullManifestPath)
    $manifestHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($manifestBytes)
    ).ToLowerInvariant()
    if ($ExpectedManifestSha256 -notmatch '^[0-9a-f]{64}$' -or
        $manifestHash -cne $ExpectedManifestSha256) {
        throw 'PHASE_2_2B_RECOVERY_BACKUP_MANIFEST_HASH_MISMATCH'
    }
    $backup = [Text.Encoding]::UTF8.GetString($manifestBytes) | ConvertFrom-Json
    $expectedResourceNames = @($ResourceNames)
    $expectedNames = @($expectedResourceNames | Sort-Object -CaseSensitive)
    $backupNames = @($backup.Resources | ForEach-Object { [string]$_.Name } | Sort-Object -CaseSensitive)
    $expectedIds = @(
        $expectedResourceNames |
            ForEach-Object { [string]$ResourceIdentities[$_].WebResourceId }
    )
    $backupUniqueIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    $expectedPublishXml = if ($AllowPublishedLayerUniqueIdDifference) {
        New-CandidateConsoleReleasePublishXml -WebResourceIds $expectedIds
    } else {
        New-CandidateConsolePublishParameterXml -WebResourceIds $expectedIds
    }
    if ($backup.SchemaVersion -ne 1 -or
        $backup.CapturePurpose -cne $ExpectedCapturePurpose -or
        $backup.EnvironmentName -cne $ExpectedEnvironment -or
        $backup.AppUniqueName -cne $ExpectedApp -or
        $backup.SolutionUniqueName -cne $ExpectedSolution -or
        $backup.NoProductionWrites -ne $true -or
        $backup.ResourceCount -ne 3 -or
        @($backup.Resources).Count -ne 3 -or
        [string]::Join('|', $backupNames) -cne [string]::Join('|', $expectedNames) -or
        [string]$backup.ScopedPublishXmlDryRun -cne $expectedPublishXml -or
        $backup.CapturePathIsCreateNew -ne $true -or
        $backup.ResourceFilesMarkedReadOnly -ne $true -or
        @($backup.RestoreProcedure | Where-Object { $_ -match 'separate owner approval' }).Count -ne 1 -or
        @($backup.RestoreProcedure | Where-Object { $_ -match 'does not prove a LIVE restore' }).Count -ne 1) {
        throw 'PHASE_2_2B_RECOVERY_BACKUP_MANIFEST_MISMATCH'
    }
    $backupDirectory = Split-Path -Parent $fullManifestPath
    foreach ($resourceName in $expectedResourceNames) {
        $row = @($backup.Resources | Where-Object Name -CEQ $resourceName)
        $identity = $ResourceIdentities[$resourceName]
        $release = $ReleaseResources[$resourceName]
        $expectedFileName = $resourceName.Split('/')[-1]
        if ($row.Count -ne 1 -or $null -eq $identity -or $null -eq $release -or
            [string]$row[0].File -cne $expectedFileName -or
            [string]$row[0].WebResourceId -ine [string]$identity.WebResourceId -or
            [string]$row[0].WebResourceIdUnique -notmatch
                '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -or
            -not $backupUniqueIds.Add([string]$row[0].WebResourceIdUnique) -or
            (-not $AllowPublishedLayerUniqueIdDifference -and
                [string]$row[0].WebResourceIdUnique -ine [string]$identity.WebResourceIdUnique) -or
            [string]$row[0].WebResourceIdUnique -notmatch
                '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -or
            [string]$row[0].PublishedSha256 -cne [string]$release.previousSha256 -or
            [string]$row[0].CurrentSha256 -cne [string]$release.previousSha256 -or
            [string]$row[0].ServedSha256 -cne [string]$release.previousSha256 -or
            [string]$row[0].BackupSha256 -cne [string]$release.previousSha256 -or
            [int]$row[0].CurrentComponentState -ne 0 -or
            [int]$row[0].PublishedComponentState -ne 0 -or
            [int]$row[0].DraftCount -ne 0) {
            throw "PHASE_2_2B_RECOVERY_BACKUP_RESOURCE_MAPPING_MISMATCH:$resourceName"
        }
        $backupPath = Join-Path $backupDirectory $expectedFileName
        if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf) -or
            ([IO.File]::GetAttributes($backupPath) -band [IO.FileAttributes]::ReadOnly) -eq 0) {
            throw "PHASE_2_2B_RECOVERY_BACKUP_RESOURCE_MISSING_OR_WRITABLE:$resourceName"
        }
        $backupContent = [IO.File]::ReadAllBytes($backupPath)
        $backupContentHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData($backupContent)
        ).ToLowerInvariant()
        if ($backupContentHash -cne [string]$release.previousSha256 -or
            $backupContentHash -cne [string]$row[0].BackupSha256 -or
            $backupContent.LongLength -ne [long]$row[0].Bytes) {
            throw "PHASE_2_2B_RECOVERY_BACKUP_BYTES_MISMATCH:$resourceName"
        }
    }
    [pscustomobject]@{
        ManifestPath = $fullManifestPath
        ManifestSha256 = $manifestHash
        ResourceCount = 3
        ResourceNames = $expectedResourceNames
        ScopeVerified = $true
        BackupBytesVerified = $true
        LiveRollbackTested = $false
    }
}

function Get-SolutionMembershipFingerprint {
    param([Parameter(Mandatory)][object[]]$Components)
    $membershipLines = @(
        $Components |
            ForEach-Object { "$([int]$_.componenttype)|$([string]$_.objectid)" } |
            Sort-Object
    )
    $membershipText = [string]::Join("`n", $membershipLines)
    [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData(
            [Text.UTF8Encoding]::new($false).GetBytes($membershipText)
        )
    ).ToLowerInvariant()
}

function Assert-PublishedWebResourceReadback {
    foreach ($resource in $resources) {
        $entries = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)
        if ($entries.Count -ne 1 -or
            [string]$entries[0].WebResourceId -notmatch '^[0-9a-fA-F-]{36}$') {
            throw "Published Candidate Console resource identity is missing or ambiguous: $($resource.Name)"
        }
        $resourceId = [string]$entries[0].WebResourceId
        $readback = Get-DataverseJson -Path (
            "$($target.WebResourceEntitySet)($resourceId)?" +
            "%24select=webresourceid,name,displayname,webresourcetype,content"
        )
        $expectedContent = [Convert]::ToBase64String([IO.File]::ReadAllBytes($resource.Path))
        if ([string]$readback.webresourceid -ine $resourceId -or
            [string]$readback.name -cne $resource.Name -or
            [string]$readback.displayname -cne $resource.DisplayName -or
            [int]$readback.webresourcetype -ne $resource.Type -or
            [string]$readback.content -cne $expectedContent) {
            $entries[0].State = 'PUBLISHED_GET_RECONCILIATION_FAILED'
            $script:Journal.Result = 'PUBLISH_ACCEPTED_RECONCILIATION_FAILED'
            Save-Journal
            throw "Scoped publication was accepted but published web resource readback differs: $($resource.Name)"
        }
        if ($null -ne $phase22UiRelease) {
            $state = Get-ExactWebResourceState -Resource $resource -ResourceId $resourceId `
                -AllowDistinctDraftUniqueId:($null -ne $phase22BUiRelease) `
                -AllowPublishedUniqueIdChange:($null -ne $phase22BUiRelease)
            $expectedSha256 = [Convert]::ToHexString(
                [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($resource.Path))
            ).ToLowerInvariant()
            if ($state.CurrentSha256 -cne $expectedSha256 -or
                $state.PublishedSha256 -cne $expectedSha256 -or
                $state.EffectiveSha256 -cne $expectedSha256 -or
                [int]$state.CurrentComponentState -ne 0 -or
                [int]$state.PublishedComponentState -ne 0 -or
                [string]::IsNullOrWhiteSpace($state.CurrentVersionNumber) -or
                [string]::IsNullOrWhiteSpace($state.PublishedVersionNumber)) {
                $entries[0].State = 'CURRENT_PUBLISHED_SERVED_GET_RECONCILIATION_FAILED'
                $script:Journal.Result = 'PUBLISH_ACCEPTED_RECONCILIATION_FAILED'
                Save-Journal
                $releaseLabel = if ($null -ne $phase22BUiRelease) {
                    $candidateConsoleReleaseVersion
                } else { '2.2A' }
                throw "Published, current, or served Phase $releaseLabel resource readback differs: $($resource.Name)"
            }
            $script:Journal.PostPublishState[$resource.Name] = [ordered]@{
                WebResourceId = $resourceId
                CurrentVersionNumber = $state.CurrentVersionNumber
                PublishedVersionNumber = $state.PublishedVersionNumber
                CurrentComponentState = $state.CurrentComponentState
                PublishedComponentState = $state.PublishedComponentState
                CurrentSha256 = $state.CurrentSha256
                PublishedSha256 = $state.PublishedSha256
                ServedSha256 = $state.EffectiveSha256
                ServedEvidence = $state.EffectiveEvidence
                ServedHeaders = $state.ServedHeaders
                ExpectedSha256 = $expectedSha256
            }
            $entries[0].State = 'CURRENT_PUBLISHED_SERVED_GET_RECONCILED'
        } else {
            $entries[0].State = 'PUBLISHED_GET_RECONCILED'
        }
        Save-Journal
    }
}

function Assert-PacTarget {
    $output = @(& pac org who --environment $target.OrganizationUrl --json 2>&1)
    if ($LASTEXITCODE -ne 0) {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'PAC identity check failed; no sign-in or environment switch was attempted.'
    }
    $identity = ($output -join "`n") | ConvertFrom-Json
    if ([string]$identity.OrgUrl.TrimEnd('/') -cne $target.OrganizationUrl -or
        [string]$identity.EnvironmentId -ine $target.EnvironmentId -or
        [string]$identity.OrgId -ine $target.OrganizationId) {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'PAC identity differs from the fixed Candidate Console target.'
    }
    $identity
}

function Assert-RollbackApprovalCommit {
    param([Parameter(Mandatory)][string]$Commit)

    if ($Commit -cnotmatch '^[0-9a-f]{40}$') {
        throw 'CANDIDATE_CONSOLE_ROLLBACK_APPROVAL_COMMIT_INVALID'
    }
    & git -C $repositoryRoot cat-file -e "$Commit^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw 'CANDIDATE_CONSOLE_ROLLBACK_APPROVAL_COMMIT_MISSING'
    }
    & git -C $repositoryRoot merge-base --is-ancestor $Commit HEAD 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw 'CANDIDATE_CONSOLE_ROLLBACK_APPROVAL_COMMIT_NOT_IN_CURRENT_HISTORY'
    }
    $approvalDiff = @(
        & git -C $repositoryRoot show --format= --no-ext-diff $Commit -- docs/PRODUCT_DECISIONS.md 2>$null
    )
    if ($LASTEXITCODE -ne 0) {
        throw 'CANDIDATE_CONSOLE_ROLLBACK_APPROVAL_EVIDENCE_UNREADABLE'
    }
    $approvalText = [string]::Join("`n", @($approvalDiff | Where-Object {
        [string]$_ -match '^\+[^+]'
    }))
    if ($approvalText -notmatch
        '(?im)^\+\s*## Minute-precise Scheduling UI rollback \(OWNER AUTHORIZED, \d{4}-\d{2}-\d{2}\)') {
        throw 'CANDIDATE_CONSOLE_ROLLBACK_APPROVAL_SECTION_MISSING'
    }
    $requiredApprovalText = @(
        'OWNER AUTHORIZED',
        'VN LMV IT Production',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js',
        'restore'
    )
    if (@($requiredApprovalText | Where-Object {
        $approvalText -notmatch [regex]::Escape($_)
    }).Count -gt 0) {
        throw 'CANDIDATE_CONSOLE_ROLLBACK_APPROVAL_SCOPE_MISMATCH'
    }
    $Commit
}

function Assert-SiteMapNode {
    param([string]$Xml)
    $settings = [System.Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = [System.Xml.XmlReader]::Create([IO.StringReader]::new($Xml), $settings)
    $document = [System.Xml.XmlDocument]::new()
    $document.PreserveWhitespace = $true
    $document.XmlResolver = $null
    try { $document.Load($reader) }
    finally { $reader.Dispose() }
    $areas = @($document.DocumentElement.SelectNodes("./*[local-name()='Area']"))
    if ($areas.Count -ne 1 -or $areas[0].GetAttribute('Id') -cne 'area_918af8a3') {
        throw 'srapp sitemap Area differs from the confirmed one-Area baseline.'
    }
    $groups = @($areas[0].SelectNodes("./*[local-name()='Group']"))
    if ($groups.Count -ne 1 -or $groups[0].GetAttribute('Id') -cne 'group_8b0502d1') {
        throw 'srapp sitemap group differs from the confirmed Administration group.'
    }
    $group = $groups[0]
    $subareas = @($group.SelectNodes("./*[local-name()='SubArea']"))
    $ids = @($document.SelectNodes("//*[local-name()='SubArea']") | ForEach-Object {
        $_.GetAttribute('Id')
    })
    if ($ids -contains $target.NavigationId) {
        throw 'Candidate Management navigation ID already exists; no overwrite is permitted.'
    }
    if ($subareas.Count -ne 4) {
        throw 'srapp sitemap SubArea count differs from the four-page baseline.'
    }
    $titles = @($subareas | ForEach-Object {
        $title = $_.SelectSingleNode("./*[local-name()='Titles']/*[local-name()='Title'][@LCID='1033']")
        if ($title) { $title.GetAttribute('Title') } else { '' }
    })
    if ([string]::Join('|', $titles) -cne 'TA Directory|Positions|Candidate Sources|Locations') {
        throw 'Existing srapp navigation differs from the verified four-page baseline.'
    }
    $template = $subareas[0]
    $newNode = [System.Xml.XmlElement]$template.CloneNode($true)
    $newNode.SetAttribute('Id', $target.NavigationId)
    $newNode.RemoveAttribute('Entity')
    $newNode.RemoveAttribute('FormId')
    $newNode.RemoveAttribute('ViewId')
    $newNode.SetAttribute('Url', '$webresource:os_/bso/candidate-console.html')
    $newTitle = $newNode.SelectSingleNode("./*[local-name()='Titles']/*[local-name()='Title'][@LCID='1033']")
    if ($null -eq $newTitle) { throw 'Sitemap clone has no English navigation title.' }
    $newTitle.SetAttribute('Title', 'Candidate Management')
    $group.AppendChild($newNode) | Out-Null
    [pscustomobject]@{ Document = $document; Xml = $document.OuterXml; NewNode = $newNode }
}

function Assert-ExistingSiteMapNode {
    param([string]$Xml)
    $settings = [System.Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = [System.Xml.XmlReader]::Create([IO.StringReader]::new($Xml), $settings)
    $document = [System.Xml.XmlDocument]::new()
    $document.XmlResolver = $null
    try { $document.Load($reader) }
    finally { $reader.Dispose() }
    $areas = @($document.DocumentElement.SelectNodes("./*[local-name()='Area']"))
    if ($areas.Count -ne 1 -or $areas[0].GetAttribute('Id') -cne 'area_918af8a3') {
        throw 'srapp sitemap Area differs from the confirmed one-Area baseline.'
    }
    $groups = @($areas[0].SelectNodes("./*[local-name()='Group']"))
    if ($groups.Count -ne 1 -or $groups[0].GetAttribute('Id') -cne 'group_8b0502d1') {
        throw 'srapp sitemap group differs from the confirmed Administration group.'
    }
    $subareas = @($groups[0].SelectNodes("./*[local-name()='SubArea']"))
    $candidateNodes = @($document.SelectNodes("//*[local-name()='SubArea'][@Id='$($target.NavigationId)']"))
    $candidateTitle = if ($candidateNodes.Count -eq 1) {
        $candidateNodes[0].SelectSingleNode("./*[local-name()='Titles']/*[local-name()='Title'][@LCID='1033']")
    }
    if ($subareas.Count -ne 6 -or $candidateNodes.Count -ne 1 -or
        $candidateNodes[0].GetAttribute('Url') -cne '$webresource:os_/bso/candidate-console.html' -or
        $null -eq $candidateTitle -or $candidateTitle.GetAttribute('Title') -cne 'Candidate Management') {
        throw 'Existing Candidate Management sitemap navigation is missing or differs from the expected web resource.'
    }
    $existingTitles = @($subareas | Where-Object { $_.GetAttribute('Id') -cne $target.NavigationId } | ForEach-Object {
        $title = $_.SelectSingleNode("./*[local-name()='Titles']/*[local-name()='Title'][@LCID='1033']")
        if ($title) { $title.GetAttribute('Title') } else { '' }
    })
    if ([string]::Join('|', $existingTitles) -cne
        'TA Directory|Positions|Candidate Sources|Locations|Recruitment Dashboard') {
        throw 'Existing srapp navigation differs from the verified reference pages and dashboard.'
    }
    $document
}

function Get-SiteMapSemanticFingerprint {
    param([string]$Xml)
    $settings = [System.Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = [System.Xml.XmlReader]::Create([IO.StringReader]::new($Xml), $settings)
    $document = [System.Xml.XmlDocument]::new()
    $document.PreserveWhitespace = $false
    $document.XmlResolver = $null
    try { $document.Load($reader) }
    finally { $reader.Dispose() }
    function Get-NodeShape([System.Xml.XmlNode]$Node) {
        $attributes = [ordered]@{}
        foreach ($attribute in @($Node.Attributes | Sort-Object Name)) {
            $attributes[[string]$attribute.Name] = [string]$attribute.Value
        }
        $children = [System.Collections.Generic.List[object]]::new()
        foreach ($child in $Node.ChildNodes) {
            if ($child.NodeType -eq [System.Xml.XmlNodeType]::Element) {
                $children.Add((Get-NodeShape -Node $child))
            } elseif ($child.NodeType -in @([System.Xml.XmlNodeType]::Text, [System.Xml.XmlNodeType]::CDATA) -and
                -not [string]::IsNullOrWhiteSpace([string]$child.Value)) {
                $children.Add([string]$child.Value)
            }
        }
        [ordered]@{
            Name = [string]$Node.LocalName
            Namespace = [string]$Node.NamespaceURI
            Attributes = $attributes
            Children = @($children)
        }
    }
    $shape = Get-NodeShape -Node $document.DocumentElement
    $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $shape -Depth 50 -Compress))
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
}

function Assert-UnpublishedSiteMap {
    param([string]$ExpectedXml)
    $drafts = Get-DataverseJson -Path (
        "sitemaps/Microsoft.Dynamics.CRM.RetrieveUnpublishedMultiple()?" +
        "%24select=sitemapid,sitemapnameunique,componentstate,sitemapxml&" +
        "%24filter=sitemapid%20eq%20$($target.SiteMapId)"
    )
    $draftRows = @($drafts.value | Where-Object {
        [string]$_.sitemapid -ieq $target.SiteMapId -and
        [string]$_.sitemapnameunique -ceq $target.SiteMapUniqueName -and
        [int]$_.componentstate -eq 1
    })
    if ($draftRows.Count -ne 1 -or
        (Get-SiteMapSemanticFingerprint -Xml ([string]$draftRows[0].sitemapxml)) -cne
        (Get-SiteMapSemanticFingerprint -Xml $ExpectedXml)) {
        throw 'Unpublished srapp sitemap differs semantically from the exact scoped Candidate Management change.'
    }
}

function Write-DispatchState {
    param([string]$Name, [string]$State, [string]$HttpStatus)
    $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $Name)
    if ($entry.Count -ne 1) { throw 'Candidate Console dispatch journal entry is ambiguous.' }
    $entry[0].State = $State
    $entry[0].HttpStatus = $HttpStatus
    Save-Journal
}

try {
    if ($RestoreFromRecoveryBackup) {
        $RollbackApprovalCommit = Assert-RollbackApprovalCommit `
            -Commit $RollbackApprovalCommit
    }
    if ($Continue) {
        $script:Journal = Get-Content -LiteralPath $EvidencePath -Raw | ConvertFrom-Json
        $journalNames = @($script:Journal.Dispatches | ForEach-Object { [string]$_.Name })
        $expectedJournalNames = @($resources | ForEach-Object { [string]$_.Name }) + $finalDispatchName
        if ($script:Journal.Result -cne 'DISPATCHING' -or
            [string]$script:Journal.Environment -cne $target.EnvironmentName -or
            [string]$script:Journal.AppUniqueName -cne $target.AppUniqueName -or
            [string]$script:Journal.SolutionUniqueName -cne $target.SolutionUniqueName -or
            [string]::Join('|', $journalNames) -cne [string]::Join('|', $expectedJournalNames) -or
            $script:Journal.SiteMapPatch -notin @('NOT_DISPATCHED', 'RECONCILIATION_FAILED') -or
            $script:Journal.PublishXml -cne 'NOT_DISPATCHED') {
            throw 'Retained Candidate Console journal is not an exact resumable partial deployment.'
        }
    }
    $pac = Assert-PacTarget
    if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
        throw 'Existing Az.Accounts module is required; no login or module installation attempted.'
    }
    Import-Module Az.Accounts -ErrorAction Stop
    $context = Get-AzContext -ErrorAction Stop
    if ($null -eq $context -or $context.Account.Type -ne 'User' -or
        $context.Account.Id -ine [string]$pac.UserEmail) {
        throw 'Existing Az.Accounts identity does not match PAC; no login or context switch attempted.'
    }
    $tokenResult = Get-AzAccessToken -ResourceUrl $target.OrganizationUrl -AsSecureString -ErrorAction Stop
    if ($tokenResult.Token -isnot [Security.SecureString]) {
        throw 'Az.Accounts did not return a secure Dataverse token.'
    }
    $script:AccessToken = ConvertFrom-SecureString -SecureString $tokenResult.Token -AsPlainText
    $jwtParts = $script:AccessToken.Split('.')
    if ($jwtParts.Count -ne 3) { throw 'Dataverse credential was not a JWT.' }
    $jwtPayload = $jwtParts[1].Replace('-', '+').Replace('_', '/')
    switch ($jwtPayload.Length % 4) { 2 { $jwtPayload += '==' } 3 { $jwtPayload += '=' } }
    $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($jwtPayload)) | ConvertFrom-Json
    $audience = [Uri]([string]$claims.aud)
    if ($claims.tid -ine $context.Tenant.Id -or
        $audience.Authority -ine ([Uri]$target.OrganizationUrl).Authority -or
        'user_impersonation' -notin @(([string]$claims.scp) -split '\s+') -or
        [DateTimeOffset]::FromUnixTimeSeconds([long]$claims.exp) -le [DateTimeOffset]::UtcNow) {
        throw 'Dataverse credential audience, tenant, delegated scope, or expiry is invalid.'
    }
    $who = Get-DataverseJson -Path 'WhoAmI'
    if ([string]$who.UserId -ine [string]$pac.UserId -or
        [string]$who.OrganizationId -ine $target.OrganizationId) {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'Dataverse WhoAmI differs from PAC identity or expected organization.'
    }
    $minutePreciseCoreAssembly = $null
    $availabilityQueryAssembly = $null
    if ($isMinutePreciseRelease) {
        $requiredCoreAssemblyVersion = if ($isScheduling24Release) {
            if ($Scheduling24UiOnlyCompatibility) {
                [string]$phase22BUiRelease.uiOnlyCompatibility.coreAssemblyVersion
            } else {
                [string]$phase22BUiRelease.coreCompatibility.requiredVersion
            }
        } else {
            [string]$phase22BUiRelease.coreCompatibility.installedVersion
        }
        $coreAssemblies = Get-DataverseJson -Path (
            "pluginassemblies?%24select=pluginassemblyid,name,version,componentstate,_packageid_value&" +
            "%24filter=name eq 'os_sr_cact'"
        )
        $matchingCoreAssemblies = @($coreAssemblies.value | Where-Object {
            [string]$_.version -ceq $requiredCoreAssemblyVersion -and
            [int]$_.componentstate -eq 0 -and
            -not [string]::IsNullOrWhiteSpace(
                [string]$_.PSObject.Properties['_packageid_value'].Value
            )
        })
        if ($matchingCoreAssemblies.Count -ne 1) {
            throw 'CANDIDATE_CONSOLE_MINUTE_PRECISE_CORE_COMPATIBILITY_MISMATCH'
        }
        $minutePreciseCoreAssembly = [ordered]@{
            AssemblyName = [string]$matchingCoreAssemblies[0].name
            Version = [string]$matchingCoreAssemblies[0].version
            ComponentState = [int]$matchingCoreAssemblies[0].componentstate
            PackageId = [string]$matchingCoreAssemblies[0]._packageid_value
        }
    }
    if ($isScheduling24Release) {
        $requiredAvailabilityQueryAssemblyVersion = if ($Scheduling24UiOnlyCompatibility) {
            [string]$phase22BUiRelease.uiOnlyCompatibility.availabilityQueryAssemblyVersion
        } else {
            [string]$phase22BUiRelease.availabilityQuery.assemblyVersion
        }
        $availabilityAssemblies = Get-DataverseJson -Path (
            "pluginassemblies?%24select=pluginassemblyid,name,version,componentstate,_packageid_value&" +
            "%24filter=name eq 'os_sr_avqg'"
        )
        $matchingAvailabilityAssemblies = @($availabilityAssemblies.value | Where-Object {
            [string]$_.version -ceq $requiredAvailabilityQueryAssemblyVersion -and
            [int]$_.componentstate -eq 0 -and
            -not [string]::IsNullOrWhiteSpace(
                [string]$_.PSObject.Properties['_packageid_value'].Value
            )
        })
        if ($matchingAvailabilityAssemblies.Count -ne 1) {
            throw 'CANDIDATE_CONSOLE_SCHEDULING_2_4_AVAILABILITY_COMPATIBILITY_MISMATCH'
        }
        $availabilityQueryAssembly = [ordered]@{
            AssemblyName = [string]$matchingAvailabilityAssemblies[0].name
            Version = [string]$matchingAvailabilityAssemblies[0].version
            ComponentState = [int]$matchingAvailabilityAssemblies[0].componentstate
            PackageId = [string]$matchingAvailabilityAssemblies[0]._packageid_value
            CompatibilityProfile = if ($Scheduling24UiOnlyCompatibility) {
                'UI_ONLY_CORE_1.0.16'
            } else {
                'CORE_1.0.19_AVQ_1.0.4'
            }
        }
    }
    $solutionRows = Get-DataverseJson -Path "solutions?%24select=solutionid,uniquename,_publisherid_value&%24filter=uniquename eq '$($target.SolutionUniqueName)'"
    if (@($solutionRows.value).Count -ne 1) {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'Expected existing project Solution is absent or duplicated.'
    }
    $publisher = Get-DataverseJson -Path "publishers($($solutionRows.value[0]._publisherid_value))?%24select=publisherid,customizationprefix"
    if ($publisher.customizationprefix -cne 'os') {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'Existing project Solution Publisher prefix differs from os.'
    }
    $appRows = Get-DataverseJson -Path "appmodules?%24select=appmoduleid,uniquename,name,statecode,componentstate&%24filter=uniquename eq '$($target.AppUniqueName)'"
    if (@($appRows.value).Count -ne 1 -or
        [string]$appRows.value[0].appmoduleid -ine $target.AppId -or
        [string]$appRows.value[0].name -cne 'BSO-RS-Support' -or
        [int]$appRows.value[0].statecode -ne 0) {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'Existing srapp identity or active state differs from the approved app.'
    }
    $siteMap = Get-DataverseJson -Path "sitemaps($($target.SiteMapId))?%24select=sitemapid,sitemapnameunique,isappaware,componentstate,sitemapxml"
    if ([string]$siteMap.sitemapnameunique -cne $target.SiteMapUniqueName -or
        -not $siteMap.isappaware -or [int]$siteMap.componentstate -ne 0) {
        if ($PublishOnly) { throw 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED' }
        throw 'Existing srapp Site Map identity or published state is not exact.'
    }
    $siteMapResponse = Invoke-DataverseRequest -Method GET -Path "sitemaps($($target.SiteMapId))?%24select=sitemapid,sitemapnameunique,isappaware,componentstate,sitemapxml"
    $etag = [string]$siteMapResponse.Headers['ETag']
    if ([string]::IsNullOrWhiteSpace($etag)) { throw 'Fresh Site Map ETag is unavailable.' }
    $proposed = if ($RefreshExisting) {
        Assert-ExistingSiteMapNode -Xml ([string]$siteMap.sitemapxml)
    } elseif ($CreateNewResources) {
        [void](Assert-ExistingSiteMapNode -Xml ([string]$siteMap.sitemapxml))
        [pscustomobject]@{ Xml = [string]$siteMap.sitemapxml }
    } else {
        Assert-SiteMapNode -Xml ([string]$siteMap.sitemapxml)
    }

    $nameFilter = [string]::Join(' or ', @($resources | ForEach-Object {
        "name eq '$($_.Name)'"
    }))
    $existing = Get-DataverseJson -Path "$($target.WebResourceEntitySet)?%24select=webresourceid,name&%24filter=$([Uri]::EscapeDataString($nameFilter))"
    if ($InspectPhase22BIdentity) {
        $runtimeRows = Get-DataverseJson -Path (
            "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
            "%24filter=startswith(name,'$candidateConsolePrefix')"
        )
        $runtimeNames = @(
            $runtimeRows.value |
                Where-Object { [string]$_.name -like "$candidateConsolePrefix*" } |
                ForEach-Object { [string]$_.name } |
                Sort-Object -CaseSensitive
        )
        $availabilityResourceName = 'os_/bso/candidate-console-availability.js'
        $expectedNames = @(
            @($canonicalCandidateConsoleNames) + $availabilityResourceName |
                Sort-Object -CaseSensitive
        )
        $inspectionErrors = [System.Collections.Generic.List[string]]::new()
        $inspectionResources = [System.Collections.Generic.List[object]]::new()
        $currentUniqueIds = [System.Collections.Generic.HashSet[string]]::new(
            [StringComparer]::OrdinalIgnoreCase
        )
        if ([string]::Join('|', $runtimeNames) -cne [string]::Join('|', $expectedNames)) {
            $inspectionErrors.Add('CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT')
        }
        $availabilityRelease = Get-Content -LiteralPath (
            Join-Path $repositoryRoot 'docs\CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json'
        ) -Raw | ConvertFrom-Json
        $availabilityExpectedHash = [string]$availabilityRelease.readOnlyTargetReconciliation.
            liveConsole.resourceSha256.'candidate-console-availability.js'
        if ($availabilityExpectedHash -notmatch '^[0-9a-f]{64}$') {
            $inspectionErrors.Add('AUXILIARY_RESOURCE_BASELINE_PIN_INVALID')
        }
        $availabilityRow = @($runtimeRows.value | Where-Object name -CEQ $availabilityResourceName)
        $availabilityResource = $null
        if ($availabilityRow.Count -eq 1) {
            $availabilityResource = [pscustomobject]@{
                Name = $availabilityResourceName
                DisplayName = 'Candidate Management Availability Script'
                Type = 3
                Path = Join-Path $repositoryRoot `
                    'solutions\CandidateConsole\WebResources\os_\bso\candidate-console-availability.js'
            }
        } else {
            $inspectionErrors.Add('AUXILIARY_RESOURCE_IDENTITY_MISSING_OR_AMBIGUOUS')
        }
        $inspectionResourceSet = @($allResources)
        if ($null -ne $availabilityResource) {
            $inspectionResourceSet += $availabilityResource
        }
        foreach ($resource in $inspectionResourceSet) {
            $matches = @($runtimeRows.value | Where-Object name -CEQ $resource.Name)
            if ($matches.Count -ne 1) {
                $inspectionErrors.Add("RESOURCE_IDENTITY_MISSING_OR_AMBIGUOUS:$($resource.Name)")
                continue
            }
            $resourceId = [string]$matches[0].webresourceid
            try {
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId $resourceId `
                    -AllowDistinctDraftUniqueId:($resource.Name -in $resources.Name) `
                    -AllowPublishedUniqueIdChange:($resource.Name -in $resources.Name)
                $membership = Get-DataverseJson -Path (
                    "solutioncomponents?%24select=objectid,componenttype&" +
                    "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $resourceId"
                )
                $membershipCount = @($membership.value | Where-Object {
                    [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                    [string]$_.objectid -ieq $resourceId
                }).Count
                $isSelected = $resource.Name -in $resources.Name
                $isCanonicalConsoleResource = $resource.Name -in $canonicalCandidateConsoleNames
                $pin = if ($isSelected) {
                    @($phase22BUiRelease.resources | Where-Object name -CEQ $resource.Name)
                } else { @() }
                if ($isSelected -and $pin.Count -ne 1) {
                    $inspectionErrors.Add("RELEASE_PIN_MISSING_OR_AMBIGUOUS:$($resource.Name)")
                    continue
                }
                $expectedCurrentHash = if ($isSelected) {
                    [string]$pin[0].sha256
                } else {
                    if ($resource.Name -ceq $availabilityResourceName) {
                        $availabilityExpectedHash
                    } else {
                        [string]$acceptedPublicationHashes[$resource.Name]
                    }
                }
                $currentVersion = [long]0
                $publishedVersion = [long]0
                $versionsValid = [long]::TryParse(
                    [string]$state.CurrentVersionNumber,
                    [ref]$currentVersion
                ) -and [long]::TryParse(
                    [string]$state.PublishedVersionNumber,
                    [ref]$publishedVersion
                )
                $etagsValid = $state.CurrentETag -ceq ('W/"' + $state.CurrentVersionNumber + '"') -and
                    $state.PublishedETag -ceq ('W/"' + $state.PublishedVersionNumber + '"')
                $publishedLayerValid = $versionsValid -and $etagsValid -and
                    [int]$state.CurrentComponentState -eq 0 -and
                    [int]$state.PublishedComponentState -eq 0 -and
                    $currentVersion -eq $publishedVersion -and
                    [string]$state.CurrentWebResourceIdUnique -ceq
                        [string]$state.PublishedWebResourceIdUnique
                $draftLayerValid = $isSelected -and $versionsValid -and $etagsValid -and
                    [int]$state.CurrentComponentState -eq 1 -and
                    [int]$state.PublishedComponentState -eq 0 -and
                    $currentVersion -eq ($publishedVersion + 1) -and
                    [string]$state.CurrentWebResourceIdUnique -cne
                        [string]$state.PublishedWebResourceIdUnique
                $layerStateValid = $publishedLayerValid -or $draftLayerValid
                $expectedPublishedHash = if ($isSelected -and $publishedLayerValid) {
                    [string]$pin[0].sha256
                } elseif ($isSelected) {
                    [string]$pin[0].previousSha256
                } else {
                    if ($resource.Name -ceq $availabilityResourceName) {
                        $availabilityExpectedHash
                    } else {
                        [string]$acceptedPublicationHashes[$resource.Name]
                    }
                }
                $currentUniqueIsUnique = $currentUniqueIds.Add(
                    [string]$state.CurrentWebResourceIdUnique
                )
                $identityValid = [string]$state.WebResourceId -ieq $resourceId -and
                    [string]$state.Name -ceq $resource.Name -and
                    [string]$state.CurrentWebResourceIdUnique -match
                        '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -and
                    $currentUniqueIsUnique
                $hashesMatch = [string]$state.CurrentSha256 -ceq $expectedCurrentHash -and
                    [string]$state.PublishedSha256 -ceq $expectedPublishedHash -and
                    [string]$state.EffectiveSha256 -ceq $expectedPublishedHash
                if (-not $identityValid) {
                    $inspectionErrors.Add("CURRENT_IDENTITY_CONFLICT:$($resource.Name)")
                }
                if (($isSelected -or $isCanonicalConsoleResource) -and $membershipCount -ne 1) {
                    $inspectionErrors.Add("SOLUTION_MEMBERSHIP_MISMATCH:$($resource.Name)")
                }
                if (-not $hashesMatch) {
                    $inspectionErrors.Add("LAYER_HASH_MISMATCH:$($resource.Name)")
                }
                if (-not $layerStateValid) {
                    $inspectionErrors.Add("LAYER_STATE_MISMATCH:$($resource.Name)")
                }
                $inspectionResources.Add([ordered]@{
                    Name = $resource.Name
                    InApprovedThreeResourceReleaseScope = $isSelected
                    WebResourceId = $state.WebResourceId
                    CurrentWebResourceIdUnique = $state.CurrentWebResourceIdUnique
                    PublishedWebResourceIdUnique = $state.PublishedWebResourceIdUnique
                    DistinctDraftUniqueId = [string]$state.CurrentWebResourceIdUnique -ine
                        [string]$state.PublishedWebResourceIdUnique
                    StableNameAndIdVerified = $identityValid
                    SolutionComponentMembershipCount = $membershipCount
                    CurrentComponentState = $state.CurrentComponentState
                    PublishedComponentState = $state.PublishedComponentState
                    LayerState = if ($publishedLayerValid) { 'PUBLISHED' }
                        elseif ($draftLayerValid) { 'EXPECTED_DRAFT' }
                        else { 'INVALID' }
                    LayerStateVerified = $layerStateValid
                    CurrentVersionNumber = $state.CurrentVersionNumber
                    PublishedVersionNumber = $state.PublishedVersionNumber
                    CurrentModifiedOn = $state.CurrentModifiedOn
                    PublishedModifiedOn = $state.PublishedModifiedOn
                    CurrentETag = $state.CurrentETag
                    PublishedETag = $state.PublishedETag
                    ServedETag = $state.ServedETag
                    CurrentSha256 = $state.CurrentSha256
                    PublishedSha256 = $state.PublishedSha256
                    ServedSha256 = $state.EffectiveSha256
                    ExpectedCurrentSha256 = $expectedCurrentHash
                    ExpectedPublishedAndServedSha256 = $expectedPublishedHash
                    HashesVerified = $hashesMatch
                })
            } catch {
                $inspectionErrors.Add("RESOURCE_READ_FAILED:$($resource.Name):$($_.Exception.GetType().Name)")
            }
        }
        $selectedLayerStates = @(
            $inspectionResources |
                Where-Object InApprovedThreeResourceReleaseScope |
                ForEach-Object { [string]$_.LayerState } |
                Select-Object -Unique
        )
        if ($selectedLayerStates.Count -ne 1 -or
            @($inspectionResources | Where-Object InApprovedThreeResourceReleaseScope).Count -ne 3) {
            $inspectionErrors.Add('MIXED_RELEASE_LAYER_STATE')
        }
        $identityInspection = [ordered]@{
            Result = if ($inspectionErrors.Count -eq 0) {
                'CANDIDATE_CONSOLE_PHASE_2_2B_IDENTITY_INSPECTION_RECONCILED'
            } else {
                'CANDIDATE_CONSOLE_PHASE_2_2B_IDENTITY_INSPECTION_BLOCKED'
            }
            CapturedAtUtc = [DateTime]::UtcNow.ToString('o')
            Classification = if ($inspectionErrors.Count -eq 0 -and
                $selectedLayerStates[0] -ceq 'PUBLISHED') {
                'PHASE_2_2B_PUBLISHED_VERIFIED'
            } elseif ($inspectionErrors.Count -eq 0) {
                'EXPECTED_DRAFT_PUBLISHED_LAYER_ID_DISTINCTION'
            } else {
                'IDENTITY_INSPECTION_BLOCKED'
            }
            EnvironmentName = $target.EnvironmentName
            OrganizationUrl = $target.OrganizationUrl
            AppUniqueName = $target.AppUniqueName
            SolutionUniqueName = $target.SolutionUniqueName
            SolutionId = [string]$solutionRows.value[0].solutionid
            RuntimeResourceNames = $runtimeNames
            ExactRuntimeResourceInventory = [string]::Join('|', $runtimeNames) -ceq
                [string]::Join('|', $expectedNames)
            Resources = @($inspectionResources)
            Errors = @($inspectionErrors | Select-Object -Unique)
            RequestCounts = $script:Counts
            Writes = 0
        }
        if (-not (Test-Path -LiteralPath (Split-Path -Parent $EvidencePath) -PathType Container)) {
            throw 'Identity inspection evidence parent directory must already exist.'
        }
        [IO.File]::WriteAllText(
            $EvidencePath,
            (ConvertTo-Json -InputObject $identityInspection -Depth 10),
            [Text.UTF8Encoding]::new($false)
        )
        $identityInspection | ConvertTo-Json -Depth 10
        return
    }
    if ($DevelopmentSourceAhead) {
        foreach ($unchangedName in $developmentSourceAheadUnchangedNames) {
            $unchangedResource = @($allResources | Where-Object Name -CEQ $unchangedName)
            if ($unchangedResource.Count -ne 1 -or $unchangedName -in $resources.Name) {
                throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
            }
            $unchangedRows = Get-DataverseJson -Path (
                "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
                "%24filter=$([Uri]::EscapeDataString("name eq '$unchangedName'"))"
            )
            $unchangedMatches = @($unchangedRows.value | Where-Object name -CEQ $unchangedName)
            if ($unchangedMatches.Count -ne 1) {
                throw 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
            }
            $unchangedId = [string]$unchangedMatches[0].webresourceid
            $unchangedState = Get-ExactWebResourceState `
                -Resource $unchangedResource[0] -ResourceId $unchangedId
            $unchangedExpectedHash = if ($null -ne $phase22UiRelease) {
                [string]$expectedCandidateConsoleHashes[$unchangedName]
            } elseif ($unchangedName -ceq 'os_/bso/candidate-console-environment.js') {
                [string]$configurationHash
            } else {
                [Convert]::ToHexString(
                    [Security.Cryptography.SHA256]::HashData(
                        [IO.File]::ReadAllBytes($unchangedResource[0].Path)
                    )
                ).ToLowerInvariant()
            }
            $unchangedMembership = Get-DataverseJson -Path (
                "solutioncomponents?%24select=objectid,componenttype&" +
                "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $unchangedId"
            )
            $unchangedMembershipCount = @($unchangedMembership.value | Where-Object {
                [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                [string]$_.objectid -ieq $unchangedId
            }).Count
            $unchangedEquivalence = Test-WebResourceDefinitionEquivalence `
                -PublishedSha256 $unchangedState.PublishedSha256 `
                -CurrentSha256 $unchangedState.CurrentSha256 `
                -ExpectedSha256 $unchangedExpectedHash
            if (-not $unchangedEquivalence.IsReconciled -or
                ($null -ne $phase22UiRelease -and
                    $unchangedState.EffectiveSha256 -cne $unchangedExpectedHash) -or
                [int]$unchangedState.CurrentComponentState -ne 0 -or
                [int]$unchangedState.PublishedComponentState -ne 0 -or
                $unchangedMembershipCount -ne 1) {
                throw "CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED:${unchangedName}:CURRENT=$($unchangedState.CurrentSha256):PUBLISHED=$($unchangedState.PublishedSha256):SERVED=$($unchangedState.EffectiveSha256):EXPECTED=${unchangedExpectedHash}:CURRENT_VERSION=$($unchangedState.CurrentVersionNumber):PUBLISHED_VERSION=$($unchangedState.PublishedVersionNumber):CURRENT_STATE=$($unchangedState.CurrentComponentState):PUBLISHED_STATE=$($unchangedState.PublishedComponentState):MEMBERSHIP=$unchangedMembershipCount"
            }
            $script:RefreshContentChecks.Add([ordered]@{
                Name = $unchangedName
                SelectedForRefresh = $false
                ContentMatchesExpected = $true
                ExpectedSha256 = $unchangedExpectedHash
                CurrentSha256 = $unchangedState.CurrentSha256
                PublishedSha256 = $unchangedState.PublishedSha256
                ServedSha256 = $unchangedState.EffectiveSha256
                CurrentVersionNumber = $unchangedState.CurrentVersionNumber
                PublishedVersionNumber = $unchangedState.PublishedVersionNumber
                PublishedMatchesCurrent = $unchangedState.PublishedMatchesCurrent
                SolutionMembershipCount = $unchangedMembershipCount
            })
        }
    }
    if ($RefreshExisting) {
        if (@($existing.value).Count -ne $resources.Count -or
            @($existing.value | Where-Object { $_.name -notin @($resources | ForEach-Object Name) }).Count -ne 0) {
            throw 'Refresh requires exactly the selected existing Candidate Console web resources.'
        }
        foreach ($resource in $resources) {
            $matches = @($existing.value | Where-Object name -CEQ $resource.Name)
            if ($matches.Count -ne 1) { throw "Refresh resource identity is missing or ambiguous: $($resource.Name)" }
            $resourceId = [string]$matches[0].webresourceid
            $effective = Get-CurrentWebResource -ResourceId $resourceId
            $readback = $effective.Row
            if ($ReleaseNeutralProfile -and -not $PublishOnly -and -not $ReconcilePublishOnly -and
                [string]::IsNullOrWhiteSpace($BaselineSnapshotPath)) {
                $baselineState = Get-ExactWebResourceState -Resource $resource -ResourceId $resourceId
                $acceptedBaselineHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                $baselineEquivalence = Test-WebResourceDefinitionEquivalence `
                    -PublishedSha256 $baselineState.PublishedSha256 `
                    -CurrentSha256 $baselineState.CurrentSha256 `
                    -ExpectedSha256 $acceptedBaselineHash
                if (-not $baselineEquivalence.IsReconciled) {
                    throw 'Release-neutral source baseline published/current bytes do not match the accepted baseline.'
                }
            }
            $membership = Get-DataverseJson -Path "solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $resourceId"
            if ([string]$readback.name -cne $resource.Name -or
                [string]$readback.displayname -cne $resource.DisplayName -or
                [int]$readback.webresourcetype -ne $resource.Type -or
                @($membership.value | Where-Object {
                    [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                    [string]$_.objectid -ieq $resourceId
                }).Count -ne 1) {
                throw "Existing resource identity or Solution membership differs: $($resource.Name)"
            }
            try { $remoteBytes = [Convert]::FromBase64String([string]$readback.content) }
            catch { throw "Existing resource content is not valid base64: $($resource.Name)" }
            $localBytes = [IO.File]::ReadAllBytes($resource.Path)
            $remoteHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($remoteBytes)).ToLowerInvariant()
            $localHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($localBytes)).ToLowerInvariant()
            $state = $null
            if ($RestoreFromRecoveryBackup) {
                $pin = @($phase22BUiRelease.resources | Where-Object name -CEQ $resource.Name)
                if ($pin.Count -ne 1) {
                    throw 'CANDIDATE_CONSOLE_ROLLBACK_RELEASE_PIN_MISSING'
                }
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId $resourceId `
                    -AllowDistinctDraftUniqueId `
                    -AllowPublishedUniqueIdChange
                $restoreState = Test-CandidateConsoleRecoveryRestoreState `
                    -State $state `
                    -ExpectedWebResourceId ([string]$target.WebResourceIdentities[$resource.Name].WebResourceId) `
                    -ExpectedCandidateSha256 ([string]$pin[0].sha256)
                if (-not $restoreState.CanRestore) {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_LIVE_STATE_INVALID:$($resource.Name):$([string]::Join(',', $restoreState.Failures))"
                }
            } elseif ($null -ne $sourceAheadRelease) {
                $pin = @($sourceAheadRelease.resources | Where-Object name -CEQ $resource.Name)
                if ($pin.Count -ne 1) {
                    throw 'CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED'
                }
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId $resourceId `
                    -AllowDistinctDraftUniqueId:($candidateConsoleReleaseVersion -eq '2.2B' -or $ResumePhase22BPublishOnly -or ($isPolishRelease -and $Apply)) `
                    -AllowPublishedUniqueIdChange:($null -ne $phase22BUiRelease)
                $phase22BDraftCheck = $null
                if ($null -ne $phase22BUiRelease -and
                    $candidateConsoleReleaseVersion -notin @('2.2C', '2.3', '2.4')) {
                    $phase22BDraftCheck = Test-Phase22BPublishableDraft `
                        -State $state `
                        -ExpectedCurrentSha256 ([string]$pin[0].sha256) `
                        -ExpectedPublishedSha256 ([string]$pin[0].previousSha256)
                }
                if (($candidateConsoleReleaseVersion -in @('2.2C', '2.3', '2.4') -and
                        -not (Test-Phase22CReconciliationState -State $state `
                            -SourceSha256 ([string]$pin[0].sha256) `
                            -BaselineSha256 ([string]$pin[0].previousSha256) `
                            -BaselineVersion ([string]$phase22BBaselineMap[$resource.Name].publishedVersion) `
                            -PublishOnly:$ResumePhase22BPublishOnly `
                            -AllowMatchingDrafts:($isPolishRelease -and $Apply -and -not $ResumePhase22BPublishOnly))) -or
                    ($null -ne $phase22BUiRelease -and
                        $candidateConsoleReleaseVersion -notin @('2.2C', '2.3', '2.4') -and
                        -not $phase22BDraftCheck.IsPublishable) -or
                    ($null -eq $phase22BUiRelease -and
                        (-not $state.PublishedMatchesCurrent -or
                         $state.CurrentSha256 -cne $pin[0].previousSha256 -or
                         $state.PublishedSha256 -cne $pin[0].previousSha256 -or
                         [int]$state.CurrentComponentState -ne 0 -or
                         [int]$state.PublishedComponentState -ne 0)) -or
                    ($null -ne $phase22UiRelease -and
                        $state.EffectiveSha256 -cne $pin[0].previousSha256)) {
                    throw "CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED:$($resource.Name):CURRENT=$($state.CurrentSha256):PUBLISHED_MATCHES_CURRENT=$($state.PublishedMatchesCurrent):EXPECTED_PREVIOUS=$($pin[0].previousSha256)"
                }
                $script:RefreshBaselineResources.Add($state)
            }
            $publishedHash = $null
            $publishedMatchesCurrent = $null
            if ($null -ne $state) {
                $publishedHash = $state.PublishedSha256
                $publishedMatchesCurrent = $state.PublishedMatchesCurrent
            }
            if (-not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath) -and
                $null -eq $phase22UiRelease) {
                $published = Get-DataverseJson -Path (
                    "$($target.WebResourceEntitySet)($resourceId)?" +
                    "%24select=webresourceid,name,displayname,webresourcetype,content,componentstate,modifiedon"
                )
                if ([string]$published.webresourceid -ine $resourceId -or
                    [string]$published.name -cne $resource.Name -or
                    [string]$published.displayname -cne $resource.DisplayName -or
                    [int]$published.webresourcetype -ne $resource.Type) {
                    throw "Published resource identity differs from the effective source resource: $($resource.Name)"
                }
                try { $publishedBytes = [Convert]::FromBase64String([string]$published.content) }
                catch { throw "Published resource content is not valid base64: $($resource.Name)" }
                $publishedHash = [Convert]::ToHexString(
                    [Security.Cryptography.SHA256]::HashData($publishedBytes)
                ).ToLowerInvariant()
                $publishedMatchesCurrent = $publishedHash -ceq $remoteHash
                $script:RefreshBaselineResources.Add([ordered]@{
                    Name = $resource.Name
                    WebResourceId = $resourceId
                    DisplayName = $resource.DisplayName
                    Type = $resource.Type
                    CurrentReadPath = $effective.ReadPath
                    CurrentContentBase64 = [Convert]::ToBase64String($remoteBytes)
                    CurrentSha256 = $remoteHash
                    PublishedContentBase64 = [Convert]::ToBase64String($publishedBytes)
                    PublishedSha256 = $publishedHash
                    ServedSha256 = $state.EffectiveSha256
                    ServedEvidence = $state.EffectiveEvidence
                    CurrentVersionNumber = $state.CurrentVersionNumber
                    PublishedVersionNumber = $state.PublishedVersionNumber
                    PublishedMatchesCurrent = $publishedMatchesCurrent
                    CurrentComponentState = $effective.Row.componentstate
                    PublishedComponentState = $published.componentstate
                    CurrentModifiedOn = $effective.Row.modifiedon
                    PublishedModifiedOn = $published.modifiedon
                })
            }
            $script:RefreshContentChecks.Add([ordered]@{
                Name = $resource.Name
                CurrentReadPath = $effective.ReadPath
                ContentMatchesLocal = $remoteHash -ceq $localHash
                LocalSha256 = $localHash
                CurrentSha256 = $remoteHash
                PublishedSha256 = $publishedHash
                ServedSha256 = if ($null -ne $state) { $state.EffectiveSha256 } else { $null }
                CurrentVersionNumber = if ($null -ne $state) { $state.CurrentVersionNumber } else { $null }
                PublishedVersionNumber = if ($null -ne $state) { $state.PublishedVersionNumber } else { $null }
                PublishedMatchesCurrent = $publishedMatchesCurrent
            })
        }
    } else {
        if ((-not $Continue -and @($existing.value).Count -ne 0) -or
            ($Continue -and @($existing.value | Where-Object { $_.name -notin @($resources | ForEach-Object Name) }).Count -ne 0)) {
            throw 'One or more exact Candidate Console web resource names already exist; no overwrite permitted.'
        }
        if ($Continue -and @($existing.value).Count -ne $resources.Count) {
            throw 'Continuation requires all three already-created web resources; no missing resource is recreated.'
        }
    }
    $memberships = Get-DataverseJson -Path "solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid)"
    $navMember = @($memberships.value | Where-Object {
        [int]$_.componenttype -eq 62 -and [string]$_.objectid -ieq $target.SiteMapId
    })
    if ($navMember.Count -ne 1) {
        throw 'Existing srapp Site Map is not an exact member of the project Solution.'
    }

    if ($ReconcilePublishOnly) {
        $script:Journal = Get-Content -LiteralPath $EvidencePath -Raw | ConvertFrom-Json
        $journalResourceNames = @(
            $script:Journal.Dispatches |
                Where-Object { $_.Name -in $canonicalCandidateConsoleNames } |
                ForEach-Object { [string]$_.Name } |
                Sort-Object
        )
        $failures = [System.Collections.Generic.List[string]]::new()
        if ($script:Journal.Result -cne 'CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS' -or
            [string]$script:Journal.Environment -cne $target.EnvironmentName -or
            [string]$script:Journal.AppUniqueName -cne $target.AppUniqueName -or
            [string]$script:Journal.SolutionUniqueName -cne $target.SolutionUniqueName -or
            [string]::Join('|', $journalResourceNames) -cne
                [string]::Join('|', $canonicalCandidateConsoleNames) -or
            [int]$script:Journal.RequestCounts.POST -ne 1 -or
            [int]$script:Journal.RequestCounts.PATCH -ne 0 -or
            [int]$script:Journal.AutomaticRetries -ne 0) {
            $failures.Add('JOURNAL_SCOPE_OR_COUNT_MISMATCH')
        }

        $postPublishState = [ordered]@{}
        foreach ($resource in $resources) {
            $journalEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)
            $remoteEntry = @($existing.value | Where-Object name -CEQ $resource.Name)
            if ($journalEntry.Count -ne 1 -or $remoteEntry.Count -ne 1 -or
                [string]$journalEntry[0].WebResourceId -ine [string]$remoteEntry[0].webresourceid) {
                $failures.Add("RESOURCE_IDENTITY:$($resource.Name)")
                continue
            }
            try {
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId ([string]$journalEntry[0].WebResourceId)
                $expectedHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                $prePublishHash = [string]$script:Journal.PrePublishHashes.PSObject.Properties[
                    $resource.Name
                ].Value
                $layerEquivalence = Test-WebResourceLayerEquivalence `
                    -PublishedSha256 $state.PublishedSha256 `
                    -CurrentSha256 $state.CurrentSha256 `
                    -EffectiveSha256 $state.EffectiveSha256 `
                    -ExpectedSha256 $expectedHash
                $postPublishState[$resource.Name] = [ordered]@{
                    CurrentReadPath = $state.CurrentReadPath
                    CurrentSha256 = $state.CurrentSha256
                    PublishedSha256 = $state.PublishedSha256
                    EffectiveSha256 = $state.EffectiveSha256
                    EffectiveEvidence = $state.EffectiveEvidence
                    CurrentComponentState = $state.CurrentComponentState
                    PublishedComponentState = $state.PublishedComponentState
                    PublishedMatchesCurrent = $layerEquivalence.PublishedMatchesCurrent
                    ExpectedSha256 = $expectedHash
                    PrePublishSha256 = $prePublishHash
                }
                if (-not $layerEquivalence.IsReconciled -or
                    $prePublishHash -cne $state.CurrentSha256) {
                    if (-not $layerEquivalence.EffectiveEvidencePresent) {
                        $failures.Add("EFFECTIVE_EVIDENCE_MISSING:$($resource.Name)")
                    }
                    $failures.Add("HASH_MISMATCH:$($resource.Name)")
                }
            } catch {
                $postPublishState[$resource.Name] = [ordered]@{
                    Reconciliation = 'GET_FAILED'
                    ErrorType = $_.Exception.GetType().Name
                }
                $failures.Add("GET_FAILED:$($resource.Name)")
            }
        }

        $runtimeResources = Get-DataverseJson -Path (
            "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
            "%24filter=startswith(name,'$candidateConsolePrefix')"
        )
        $runtimeCandidateConsoleNames = @(
            $runtimeResources.value |
                Where-Object { [string]$_.name -like "$candidateConsolePrefix*" } |
                ForEach-Object { [string]$_.name } |
                Sort-Object
        )
        if ([string]::Join('|', $runtimeCandidateConsoleNames) -cne
            [string]::Join('|', $canonicalCandidateConsoleNames)) {
            $failures.Add('RUNTIME_RESOURCE_INVENTORY_DRIFT')
        }

        $membershipHash = Get-SolutionMembershipFingerprint -Components $memberships.value
        if ($membershipHash -cne [string]$script:Journal.SolutionMembershipFingerprintBefore) {
            $failures.Add('SOLUTION_MEMBERSHIP_CHANGED')
        }
        $siteMapHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData(
                [Text.UTF8Encoding]::new($false).GetBytes([string]$siteMap.sitemapxml)
            )
        ).ToLowerInvariant()
        if ($siteMapHash -cne [string]$script:Journal.SiteMapSha256Before) {
            $failures.Add('SITEMAP_CHANGED')
        }
        if ($script:Counts.POST -ne 0 -or $script:Counts.PATCH -ne 0) {
            $failures.Add('READ_ONLY_OPERATION_COUNT_MISMATCH')
        }

        $readOnlyReconciliation = [ordered]@{
            Mode = 'GET_ONLY'
            ResourceState = $postPublishState
            RuntimeResourceCount = $runtimeCandidateConsoleNames.Count
            RuntimeResourceNames = $runtimeCandidateConsoleNames
            SolutionMembershipFingerprint = $membershipHash
            SiteMapSha256 = $siteMapHash
            RequestCounts = $script:Counts
            Failures = @($failures | Select-Object -Unique)
        }
        $script:Journal | Add-Member -NotePropertyName ReadOnlyReconciliation `
            -NotePropertyValue $readOnlyReconciliation -Force
        $script:Journal.RequestCounts.GET = [int]$script:Journal.RequestCounts.GET + $script:Counts.GET
        $script:Journal.RequestCounts.POST = [int]$script:Journal.RequestCounts.POST + $script:Counts.POST
        $script:Journal.RequestCounts.PATCH = [int]$script:Journal.RequestCounts.PATCH + $script:Counts.PATCH
        if ($failures.Count -eq 0) {
            $script:Journal.Result = 'CANDIDATE_CONSOLE_FULL_PUBLICATION_SET_RECONCILED'
            $script:Journal.PublishXml = 'GET_RECONCILED_AFTER_AMBIGUOUS_RESPONSE'
        } else {
            $script:Journal.Result = 'CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS'
            $script:Journal.PublishXml = 'RECONCILIATION_FAILED'
        }
        Save-Journal
        [ordered]@{
            Result = [string]$script:Journal.Result
            Environment = $target.EnvironmentName
            SolutionUniqueName = $target.SolutionUniqueName
            AppUniqueName = $target.AppUniqueName
            ResourceCount = $canonicalCandidateConsoleNames.Count
            OriginalPublishXmlCount = [int]$script:Journal.RequestCounts.POST
            ReconciliationGetCount = $script:Counts.GET
            ReconciliationPatchCount = $script:Counts.PATCH
            ReconciliationPostCount = $script:Counts.POST
            Failures = @($failures | Select-Object -Unique)
            ResourceState = $postPublishState
            AutomaticRetries = 0
            EvidencePath = $EvidencePath
        } | ConvertTo-Json -Depth 10
        return
    }

    if (-not $Apply -and -not $Continue) {
        if ($CreateNewResources) {
            [ordered]@{
                Result = 'CANDIDATE_CONSOLE_CONFIG_RESOURCES_PREFLIGHT_READY'
                Environment = $target.EnvironmentName
                AppUniqueName = $target.AppUniqueName
                SolutionUniqueName = $target.SolutionUniqueName
                ResourceNames = @($resources | ForEach-Object Name)
                ExistingNavigation = 'Candidate Management navigation is verified and will not be changed'
                ResourceCountExisting = @($existing.value).Count
                Writes = 0
                AutomaticRetries = 0
            } | ConvertTo-Json -Depth 8
            return
        }
        if ($RefreshExisting) {
            $baselineVersionsMatch = $true
            if (-not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath)) {
                $snapshotResourceCount = if ($null -ne $phase22UiRelease) { 3 } else { 2 }
                $snapshot = [ordered]@{
                    SchemaVersion = 1
                    CapturePurpose = if ($null -ne $phase22BUiRelease) {
                        if ($isScheduling24Release) {
                            'Read-only final Scheduling 2.4 rollback capture to Scheduling UI 2.3 published baseline'
                        } elseif ($isMinutePreciseRelease) {
                            'Read-only minute-precise Scheduling UI rollback capture to Phase 2.2C polish published baseline'
                        } elseif ($isPolishRelease) {
                            'Read-only Phase 2.2C polish LIVE rollback capture to Phase 2.2C published baseline'
                        } elseif ($candidateConsoleReleaseVersion -eq '2.2C') {
                            'Read-only Phase 2.2C LIVE rollback capture to Phase 2.2B published baseline'
                        } else {
                            'Read-only LIVE Phase 2.2B Candidate Console WebResource rollback capture'
                        }
                    } elseif ($null -ne $phase22AUiRelease) {
                        'Read-only LIVE Phase 2.2A Candidate Console WebResource rollback capture'
                    } else {
                        'VN LMV IT release-neutral Candidate Console source baseline'
                    }
                    Environment = $target.EnvironmentName
                    SolutionUniqueName = $target.SolutionUniqueName
                    AppUniqueName = $target.AppUniqueName
                    CapturedOnUtc = [DateTime]::UtcNow.ToString('o')
                    AutomaticRetries = 0
                    NoProductionWrites = $true
                    Resources = @($script:RefreshBaselineResources)
                    RestoreProcedure = @(
                        'After separate owner approval only, re-read each resource by original WebResourceId and obtain a fresh individual-row ETag.',
                        'Conditionally PATCH only the approved WebResourceIds with the captured original content; stop on any ETag or hash mismatch.',
                        'Publish once with a WebResource-only PublishXml containing only the captured resource IDs; never use Publish All.',
                        'Read back current, published, and served bytes and verify each against the captured SHA-256 values.'
                    )
                }
                if (@($snapshot.Resources).Count -ne $snapshotResourceCount) {
                    throw 'Baseline snapshot did not capture the exact selected resource count.'
                }
                $baselineVersionsMatch = @(
                    $snapshot.Resources | Where-Object {
                        -not $_.PublishedMatchesCurrent
                    }
                ).Count -eq 0
                [IO.File]::WriteAllText(
                    $baselineFullPath,
                    (ConvertTo-Json -InputObject $snapshot -Depth 10),
                    [Text.UTF8Encoding]::new($false)
                )
                if (-not [string]::IsNullOrWhiteSpace($RecoveryBackupOutputDirectoryPath)) {
                    $capturedRecoveryBackup = New-CandidateConsoleRecoveryBackupPackage `
                        -Snapshot ([pscustomobject]$snapshot) `
                        -OutputDirectoryPath $RecoveryBackupOutputDirectoryPath `
                        -ExpectedCapturePurpose $snapshot.CapturePurpose `
                        -ExpectedEnvironment $target.EnvironmentName `
                        -ExpectedApp $target.AppUniqueName `
                        -ExpectedSolution $target.SolutionUniqueName `
                        -ResourceIdentities $target.WebResourceIdentities `
                        -ReleaseResources $phase22BResourceMap `
                        -ResourceNames @($phase22BUiRelease.resources | ForEach-Object name) `
                        -RepositoryRoot $repositoryRoot
                }
            }
            [ordered]@{
                Result = if ($DevelopmentSourceAhead) {
                        if ($null -ne $phase22BUiRelease) {
                        if ($isScheduling24Release) {
                            'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PREFLIGHT_READY'
                        } elseif ($isMinutePreciseRelease) {
                            'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PREFLIGHT_READY'
                        } elseif ($candidateConsoleReleaseVersion -eq '2.2C') {
                            'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_PREFLIGHT_READY'
                        } else {
                            'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PREFLIGHT_READY'
                        }
                        } elseif ($null -ne $phase22AUiRelease) {
                            'CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_PREFLIGHT_READY'
                        } elseif ($normalOnlyRelease) {
                        'CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_PREFLIGHT_READY'
                    } elseif ($normalModeRelease) {
                        'CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_PREFLIGHT_READY'
                    } elseif ($candidatePaginationRelease) {
                        'CANDIDATE_CONSOLE_PAGINATION_RELEASE_PREFLIGHT_READY'
                    } else {
                        'CANDIDATE_CONSOLE_DEV_SOURCE_AHEAD_PREFLIGHT_READY'
                    }
                } elseif (-not $baselineVersionsMatch) {
                    'CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED'
                } else {
                    'CANDIDATE_CONSOLE_REFRESH_PREFLIGHT_READY'
                }
                Environment = $target.EnvironmentName
                AppUniqueName = $target.AppUniqueName
                SolutionUniqueName = $target.SolutionUniqueName
                ExistingNavigation = 'Candidate Management -> $webresource:os_/bso/candidate-console.html'
                ResourceNames = @($resources | ForEach-Object Name)
                ResourceCountExisting = @($existing.value).Count
                ContentChecks = @($script:RefreshContentChecks)
                BaselineSnapshotCaptured = -not [string]::IsNullOrWhiteSpace($BaselineSnapshotPath)
                BaselineVersionsMatch = $baselineVersionsMatch
                DevelopmentSourceAhead = [bool]$DevelopmentSourceAhead
                SourceAheadReleaseScope = [string]$sourceAheadRelease.scope
                NormalOnlyRelease = [bool]$normalOnlyRelease
                NormalModeRelease = [bool]$normalModeRelease
                Phase22AUiRelease = $null -ne $phase22AUiRelease
                Phase22BUiRelease = $null -ne $phase22BUiRelease
                MinutePreciseUiRelease = $isMinutePreciseRelease
                Scheduling24UiRelease = $isScheduling24Release
                VersionedUiRelease = if ($null -ne $phase22BUiRelease) {
                    $candidateConsoleReleaseVersion
                } else { $null }
                CoreCompatibilityVerified = $null -ne $minutePreciseCoreAssembly
                CoreAssembly = $minutePreciseCoreAssembly
                AvailabilityQueryCompatibilityVerified = $null -ne $availabilityQueryAssembly
                AvailabilityQueryAssembly = $availabilityQueryAssembly
                RecoveryBackup = $capturedRecoveryBackup
                ExclusivePublishingWindowConfirmed = [bool]$ExclusivePublishingWindowConfirmed
                ExclusiveWindowCheck = $phase22BWindowCheck
                Writes = 0
                AutomaticRetries = 0
            } | ConvertTo-Json -Depth 8
            return
        }
        [ordered]@{
            Result = 'CANDIDATE_CONSOLE_DEPLOYMENT_PREFLIGHT_READY'
            Environment = $target.EnvironmentName
            AppUniqueName = $target.AppUniqueName
            SolutionUniqueName = $target.SolutionUniqueName
            ExistingNavigationCount = 4
            ProposedNavigationTitle = 'Candidate Management'
            ResourceNames = @($resources | ForEach-Object Name)
            ResourceCountExisting = @($existing.value).Count
            Writes = 0
            AutomaticRetries = 0
        } | ConvertTo-Json -Depth 8
        return
    }

    if ($RefreshExisting) {
        $parent = Split-Path -Parent $EvidencePath
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            throw 'Candidate Console evidence parent directory must already exist.'
        }
        $journalStream = [IO.File]::Open($EvidencePath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $journalStream.Dispose()
        $script:Journal = [ordered]@{
            Result = 'DISPATCHING'
            Environment = $target.EnvironmentName
            AppUniqueName = $target.AppUniqueName
            SolutionUniqueName = $target.SolutionUniqueName
            DevelopmentSourceAhead = [bool]$DevelopmentSourceAhead
            SourceAheadReleaseScope = [string]$sourceAheadRelease.scope
            MinutePreciseUiRelease = $isMinutePreciseRelease
            Scheduling24UiRelease = $isScheduling24Release
            CoreAssembly = $minutePreciseCoreAssembly
            AvailabilityQueryAssembly = $availabilityQueryAssembly
            Phase22AUiRelease = $null -ne $phase22AUiRelease
            Phase22BUiRelease = $null -ne $phase22BUiRelease
            ExclusivePublishingWindowConfirmed = [bool]$ExclusivePublishingWindowConfirmed
            ExclusiveWindowCheck = $phase22BWindowCheck
            ExclusiveWindowChecks = [System.Collections.Generic.List[object]]::new()
            NormalModeRelease = [bool]$normalModeRelease
            Dispatches = [System.Collections.Generic.List[object]]::new()
            ResourceIds = @()
            SiteMapPatch = 'NOT_DISPATCHED'
            PublishXml = 'NOT_DISPATCHED'
            PrePublishHashes = [ordered]@{}
            PostPublishState = [ordered]@{}
            RequestCounts = $script:Counts
            AutomaticRetries = 0
        }
        if ($null -ne $sourceAheadRelease) {
            $script:Journal.SourceAheadReleaseScope = $sourceAheadRelease.scope
            $script:Journal.RollbackSnapshot = @($script:RefreshBaselineResources)
        }
        foreach ($resource in $resources) {
            $script:Journal.Dispatches.Add([ordered]@{
                Name = $resource.Name
                State = 'PLANNED'
                HttpStatus = $null
                WebResourceId = $null
            })
        }
        $script:Journal.Dispatches.Add([ordered]@{
            Name = $publishLabel
            State = 'PLANNED'
            HttpStatus = $null
            WebResourceId = $null
        })
        Save-Journal

        if ($ResumePhase22BPublishOnly) {
            if ($script:Counts.PATCH -ne 0 -or $script:Counts.POST -ne 0 -or
                $phase22BUiRelease.status -cne 'READY_FOR_DEPLOYMENT' -or
                -not $ExclusivePublishingWindowConfirmed) {
                Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_GATE_FAILED'
            }
            $recoveryBackup = Test-Phase22BRecoveryBackup `
                -ManifestPath $RecoveryBackupManifestPath `
                -ExpectedEnvironment $target.EnvironmentName `
                -ExpectedApp $target.AppUniqueName `
                -ExpectedSolution $target.SolutionUniqueName `
                -ExpectedManifestSha256 ([string]$phase22BUiRelease.rollback.backupManifestSha256) `
                -ExpectedCapturePurpose $(if ($isPolishRelease) {
                    'Read-only Phase 2.2C polish LIVE rollback capture to Phase 2.2C published baseline'
                } elseif ($candidateConsoleReleaseVersion -eq '2.2C') {
                    'Read-only Phase 2.2C LIVE rollback capture to Phase 2.2B published baseline'
                } else {
                    'Read-only Phase 2.2B LIVE pre-release rollback capture'
                }) `
                -ResourceIdentities $target.WebResourceIdentities `
                -ReleaseResources $phase22BResourceMap `
                -ResourceNames @($phase22BUiRelease.resources | ForEach-Object name) `
                -RepositoryRoot $repositoryRoot `
                -AllowPublishedLayerUniqueIdDifference:($candidateConsoleReleaseVersion -eq '2.2C')
            $script:Journal.RecoveryBackup = $recoveryBackup
            $publishResourceIds = [System.Collections.Generic.List[string]]::new()
            $prePublishStates = [ordered]@{}
            foreach ($resource in $resources) {
                $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)
                $matches = @($existing.value | Where-Object name -CEQ $resource.Name)
                $identity = $target.WebResourceIdentities[$resource.Name]
                if ($entry.Count -ne 1 -or $matches.Count -ne 1 -or
                    $null -eq $identity -or
                    [string]$matches[0].webresourceid -ine [string]$identity.WebResourceId) {
                    Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_RESOURCE_IDENTITY_MISMATCH'
                }
                $resourceId = [string]$matches[0].webresourceid
                $membership = Get-DataverseJson -Path (
                    "solutioncomponents?%24select=objectid,componenttype&" +
                    "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $resourceId"
                )
                if (@($membership.value | Where-Object {
                    [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                    [string]$_.objectid -ieq $resourceId
                }).Count -ne 1) {
                    Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_SOLUTION_MEMBERSHIP_MISMATCH'
                }
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId $resourceId -AllowDistinctDraftUniqueId `
                    -AllowPublishedUniqueIdChange
                $expectedCurrentHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                $expectedPublishedHash = [string]$phase22BResourceMap[$resource.Name].previousSha256
                $draftCheck = Test-Phase22BPublishableDraft -State $state `
                    -ExpectedCurrentSha256 $expectedCurrentHash `
                    -ExpectedPublishedSha256 $expectedPublishedHash
                if (-not $draftCheck.IsPublishable) {
                    Stop-PublishOnlyPreflight (
                        'PHASE_2_2B_PUBLISH_ONLY_DRAFT_GATE_FAILED:' + $resource.Name + ':' +
                        [string]::Join(',', $draftCheck.Failures)
                    )
                }
                $entry[0].State = 'PREPUBLISH_DRAFT_GET_RECONCILED'
                $entry[0].WebResourceId = $resourceId
                $publishResourceIds.Add($resourceId)
                $prePublishStates[$resource.Name] = [ordered]@{
                    WebResourceId = $state.WebResourceId
                    CurrentWebResourceIdUnique = $state.CurrentWebResourceIdUnique
                    PublishedWebResourceIdUnique = $state.PublishedWebResourceIdUnique
                    CurrentComponentState = [int]$state.CurrentComponentState
                    PublishedComponentState = [int]$state.PublishedComponentState
                    CurrentVersionNumber = $state.CurrentVersionNumber
                    PublishedVersionNumber = $state.PublishedVersionNumber
                    CurrentETag = $state.CurrentETag
                    PublishedETag = $state.PublishedETag
                    CurrentSha256 = $state.CurrentSha256
                    PublishedSha256 = $state.PublishedSha256
                    ServedSha256 = $state.EffectiveSha256
                }
            }
            if ($resources.Count -ne 3 -or
                @($publishResourceIds | Select-Object -Unique).Count -ne 3 -or
                [string]::Join('|', @($publishResourceIds)) -cne
                    [string]::Join('|', @(
                        $resources |
                            ForEach-Object {
                                [string]$target.WebResourceIdentities[$_.Name].WebResourceId
                            }
                    ))) {
                Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_SCOPE_MISMATCH'
            }

            $availabilityName = 'os_/bso/candidate-console-availability.js'
            $runtimeRows = Get-DataverseJson -Path (
                "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
                "%24filter=startswith(name,'$candidateConsolePrefix')"
            )
            $runtimeNames = @(
                $runtimeRows.value |
                    Where-Object { [string]$_.name -like "$candidateConsolePrefix*" } |
                    ForEach-Object { [string]$_.name } |
                    Sort-Object -CaseSensitive
            )
            $expectedRuntimeNames = @(
                @($canonicalCandidateConsoleNames) + $availabilityName |
                    Sort-Object -CaseSensitive
            )
            if ([string]::Join('|', $runtimeNames) -cne
                [string]::Join('|', $expectedRuntimeNames)) {
                Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_RESOURCE_INVENTORY_DRIFT'
            }
            $availabilityManifest = Get-Content -LiteralPath (
                Join-Path $repositoryRoot 'docs\CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json'
            ) -Raw | ConvertFrom-Json
            $availabilityExpectedHash = [string]$availabilityManifest.
                readOnlyTargetReconciliation.liveConsole.resourceSha256.PSObject.
                Properties[$availabilityName.Split('/')[-1]].Value
            if ($availabilityExpectedHash -notmatch '^[0-9a-f]{64}$') {
                Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_AUXILIARY_PIN_INVALID'
            }
            $unchangedResources = @(
                $allResources | Where-Object { $_.Name -notin $resources.Name }
            )
            $availabilityRow = @($runtimeRows.value | Where-Object name -CEQ $availabilityName)
            if ($availabilityRow.Count -ne 1) {
                Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_AUXILIARY_RESOURCE_MISSING'
            }
            $unchangedResources += [pscustomobject]@{
                Name = $availabilityName
                DisplayName = 'Candidate Management Availability Script'
                Type = 3
                Path = Join-Path $repositoryRoot `
                    'solutions\CandidateConsole\WebResources\os_\bso\candidate-console-availability.js'
            }
            foreach ($unchangedResource in $unchangedResources) {
                $runtimeMatch = @($runtimeRows.value | Where-Object name -CEQ $unchangedResource.Name)
                if ($runtimeMatch.Count -ne 1) {
                    Stop-PublishOnlyPreflight (
                        'PHASE_2_2B_PUBLISH_ONLY_UNCHANGED_RESOURCE_IDENTITY_MISMATCH:' +
                        $unchangedResource.Name
                    )
                }
                $unchangedId = [string]$runtimeMatch[0].webresourceid
                $unchangedState = Get-ExactWebResourceState -Resource $unchangedResource `
                    -ResourceId $unchangedId
                $expectedUnchangedHash = if ($unchangedResource.Name -ceq $availabilityName) {
                    $availabilityExpectedHash
                } else {
                    [string]$acceptedPublicationHashes[$unchangedResource.Name]
                }
                if ($unchangedState.CurrentSha256 -cne $expectedUnchangedHash -or
                    $unchangedState.PublishedSha256 -cne $expectedUnchangedHash -or
                    $unchangedState.EffectiveSha256 -cne $expectedUnchangedHash -or
                    [string]$unchangedState.CurrentWebResourceIdUnique -cne
                        [string]$unchangedState.PublishedWebResourceIdUnique -or
                    [int]$unchangedState.CurrentComponentState -ne 0 -or
                    [int]$unchangedState.PublishedComponentState -ne 0 -or
                    $unchangedState.CurrentVersionNumber -cne $unchangedState.PublishedVersionNumber) {
                    Stop-PublishOnlyPreflight (
                        'PHASE_2_2B_PUBLISH_ONLY_UNCHANGED_RESOURCE_DRIFT:' +
                        $unchangedResource.Name
                    )
                }
                $unchangedMembership = Get-DataverseJson -Path (
                    "solutioncomponents?%24select=objectid,componenttype&" +
                    "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $unchangedId"
                )
                if (@($unchangedMembership.value | Where-Object {
                    [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                    [string]$_.objectid -ieq $unchangedId
                }).Count -ne 1) {
                    Stop-PublishOnlyPreflight (
                        'PHASE_2_2B_PUBLISH_ONLY_UNCHANGED_RESOURCE_MEMBERSHIP_MISMATCH:' +
                        $unchangedResource.Name
                    )
                }
            }

            $membershipHashBefore = Get-SolutionMembershipFingerprint -Components $memberships.value
            $siteMapHashBefore = [Convert]::ToHexString(
                [Security.Cryptography.SHA256]::HashData(
                    [Text.UTF8Encoding]::new($false).GetBytes([string]$siteMap.sitemapxml)
                )
            ).ToLowerInvariant()
            $script:Journal.PrePublishHashes = [ordered]@{}
            foreach ($resource in $resources) {
                $expectedHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                $script:Journal.PrePublishHashes[$resource.Name] = $expectedHash
            }
            $script:Journal.ResourceIds = @($publishResourceIds)
            $script:Journal.ResourcesRequiringPublication = @($resources | ForEach-Object Name)
            $script:Journal.CurrentStateBeforePublish = $prePublishStates
            $script:Journal.SolutionMembershipFingerprintBefore = $membershipHashBefore
            $script:Journal.SiteMapSha256Before = $siteMapHashBefore
            $script:Journal.PublishXmlScope =
                "Exactly the three approved Phase $candidateConsoleReleaseVersion Candidate Console WebResources"
            $script:Journal.PatchCountBeforePublish = $script:Counts.PATCH
            Save-Journal

            foreach ($resource in $resources) {
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId ([string]$prePublishStates[$resource.Name].WebResourceId) `
                    -AllowDistinctDraftUniqueId -AllowPublishedUniqueIdChange
                $previous = $prePublishStates[$resource.Name]
                if ($state.CurrentSha256 -cne [string]$previous.CurrentSha256 -or
                    $state.PublishedSha256 -cne [string]$previous.PublishedSha256 -or
                    $state.EffectiveSha256 -cne [string]$previous.ServedSha256 -or
                    $state.CurrentETag -cne [string]$previous.CurrentETag -or
                    $state.PublishedETag -cne [string]$previous.PublishedETag -or
                    $state.CurrentWebResourceIdUnique -cne
                        [string]$previous.CurrentWebResourceIdUnique -or
                    $state.PublishedWebResourceIdUnique -cne
                        [string]$previous.PublishedWebResourceIdUnique) {
                    Stop-PublishOnlyPreflight (
                        'PHASE_2_2B_PUBLISH_ONLY_CONCURRENT_CHANGE:' + $resource.Name
                    )
                }
            }
            $finalWindowCheck = Get-Phase22BWindowCheck `
                -Window $phase22BWindowEvidence `
                -PublishingWindow ([string]$phase22BUiRelease.exclusivePublishingWindow)
            foreach ($resource in $resources) {
                $stateBeforePublish = $prePublishStates[$resource.Name]
                $releasePin = $phase22BResourceMap[$resource.Name]
                $releaseStateGate = Test-CandidateConsoleReleaseState `
                    -ExpectedCurrentSha256 ([string]$releasePin.sha256) `
                    -ExpectedPublishedSha256 ([string]$releasePin.previousSha256) `
                    -ExpectedServedSha256 ([string]$releasePin.previousSha256) `
                    -CurrentSha256 ([string]$stateBeforePublish.CurrentSha256) `
                    -PublishedSha256 ([string]$stateBeforePublish.PublishedSha256) `
                    -ServedSha256 ([string]$stateBeforePublish.ServedSha256) `
                    -CurrentComponentState ([int]$stateBeforePublish.CurrentComponentState) `
                    -PublishedComponentState ([int]$stateBeforePublish.PublishedComponentState) `
                    -CurrentVersion ([string]$stateBeforePublish.CurrentVersionNumber) `
                    -PublishedVersion ([string]$stateBeforePublish.PublishedVersionNumber) `
                    -CurrentETag ([string]$stateBeforePublish.CurrentETag) `
                    -PublishedETag ([string]$stateBeforePublish.PublishedETag) `
                    -ExclusiveWindowConfirmed $true `
                    -BackupVerified ([bool]$recoveryBackup.BackupBytesVerified)
                if (-not $releaseStateGate.CanContinue) {
                    Stop-PublishOnlyPreflight (
                        'CANDIDATE_CONSOLE_VERSIONED_RELEASE_STATE_GATE_FAILED:' +
                        $resource.Name + ':' +
                        [string]::Join(',', $releaseStateGate.Failures)
                    )
                }
            }
            $script:Journal.ExclusiveWindowChecks = @(
                [ordered]@{
                    Stage = 'IMMEDIATE_PRE_PUBLISH'
                    CheckedAtUtc = $finalWindowCheck.CheckedAtUtc
                    CoordinationObservedAtUtc = $finalWindowCheck.CoordinationObservedAtUtc
                }
            )
            $parameterXml = New-CandidateConsoleReleasePublishXml `
                -WebResourceIds @($publishResourceIds)
            $expectedParameterXml = "<importexportxml><webresources>$(
                ($publishResourceIds | ForEach-Object { "<webresource>$_</webresource>" }) -join ''
            )</webresources></importexportxml>"
            if ($parameterXml -cne $expectedParameterXml -or
                $script:Counts.PATCH -ne 0 -or $script:Counts.POST -ne 0) {
                Stop-PublishOnlyPreflight 'PHASE_2_2B_PUBLISH_ONLY_PAYLOAD_OR_WRITE_COUNT_MISMATCH'
            }
            $publishEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $publishLabel)[0]
            $publishEntry.State = 'DISPATCH_RESERVED'
            $script:Journal.ParameterXml = $parameterXml
            $script:Journal.PublishXml = 'DISPATCH_RESERVED'
            Save-Journal

            $publishStatus = $null
            try {
                $publish = Invoke-DataverseRequest -Method POST -Path 'PublishXml' `
                    -Body ([ordered]@{ ParameterXml = $parameterXml })
                $publishStatus = [int]$publish.StatusCode
                $publishEntry.HttpStatus = $publishStatus
                $script:Journal.PublishXml = "RESPONSE_RECEIVED:$publishStatus"
                Save-Journal
            } catch {
                $publishEntry.State = 'OUTCOME_AMBIGUOUS'
                $script:Journal.PublishXml = 'OUTCOME_AMBIGUOUS'
                Save-Journal
            }

            $postPublishState = [ordered]@{}
            $reconciled = $true
            foreach ($resource in $resources) {
                try {
                    $state = Get-ExactWebResourceState -Resource $resource `
                        -ResourceId ([string]$prePublishStates[$resource.Name].WebResourceId) `
                        -AllowDistinctDraftUniqueId -AllowPublishedUniqueIdChange
                    $expectedHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                    $publishedStateIsValid = $state.CurrentSha256 -ceq $expectedHash -and
                        $state.PublishedSha256 -ceq $expectedHash -and
                        $state.EffectiveSha256 -ceq $expectedHash -and
                        [int]$state.CurrentComponentState -eq 0 -and
                        [int]$state.PublishedComponentState -eq 0 -and
                        $state.CurrentVersionNumber -ceq $state.PublishedVersionNumber
                    if (-not $publishedStateIsValid) { $reconciled = $false }
                    $postPublishState[$resource.Name] = [ordered]@{
                        WebResourceId = $state.WebResourceId
                        CurrentWebResourceIdUnique = $state.CurrentWebResourceIdUnique
                        PublishedWebResourceIdUnique = $state.PublishedWebResourceIdUnique
                        CurrentVersionNumber = $state.CurrentVersionNumber
                        PublishedVersionNumber = $state.PublishedVersionNumber
                        CurrentETag = $state.CurrentETag
                        PublishedETag = $state.PublishedETag
                        CurrentSha256 = $state.CurrentSha256
                        PublishedSha256 = $state.PublishedSha256
                        ServedSha256 = $state.EffectiveSha256
                        PublishedStateVerified = $publishedStateIsValid
                    }
                } catch {
                    $reconciled = $false
                    $postPublishState[$resource.Name] = [ordered]@{
                        Readback = 'GET_FAILED'
                        ErrorType = $_.Exception.GetType().Name
                    }
                }
            }
            $runtimeAfter = Get-DataverseJson -Path (
                "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
                "%24filter=startswith(name,'$candidateConsolePrefix')"
            )
            $runtimeAfterNames = @(
                $runtimeAfter.value |
                    Where-Object { [string]$_.name -like "$candidateConsolePrefix*" } |
                    ForEach-Object { [string]$_.name } |
                    Sort-Object -CaseSensitive
            )
            foreach ($unchangedResource in $unchangedResources) {
                try {
                    $runtimeMatch = @(
                        $runtimeAfter.value |
                            Where-Object name -CEQ $unchangedResource.Name
                    )
                    if ($runtimeMatch.Count -ne 1) {
                        $reconciled = $false
                        continue
                    }
                    $unchangedState = Get-ExactWebResourceState -Resource $unchangedResource `
                        -ResourceId ([string]$runtimeMatch[0].webresourceid)
                    $expectedUnchangedHash = if ($unchangedResource.Name -ceq $availabilityName) {
                        $availabilityExpectedHash
                    } else {
                        [string]$acceptedPublicationHashes[$unchangedResource.Name]
                    }
                    if ($unchangedState.CurrentSha256 -cne $expectedUnchangedHash -or
                        $unchangedState.PublishedSha256 -cne $expectedUnchangedHash -or
                        $unchangedState.EffectiveSha256 -cne $expectedUnchangedHash -or
                        [string]$unchangedState.CurrentWebResourceIdUnique -cne
                            [string]$unchangedState.PublishedWebResourceIdUnique -or
                        [int]$unchangedState.CurrentComponentState -ne 0 -or
                        [int]$unchangedState.PublishedComponentState -ne 0 -or
                        $unchangedState.CurrentVersionNumber -cne
                            $unchangedState.PublishedVersionNumber) {
                        $reconciled = $false
                    }
                } catch {
                    $reconciled = $false
                }
            }
            $membershipAfter = Get-DataverseJson -Path (
                "solutioncomponents?%24select=objectid,componenttype&" +
                "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid)"
            )
            $membershipHashAfter = Get-SolutionMembershipFingerprint -Components $membershipAfter.value
            $siteMapAfter = Get-DataverseJson -Path (
                "sitemaps($($target.SiteMapId))?%24select=sitemapid,sitemapnameunique,isappaware,componentstate,sitemapxml"
            )
            $siteMapHashAfter = [Convert]::ToHexString(
                [Security.Cryptography.SHA256]::HashData(
                    [Text.UTF8Encoding]::new($false).GetBytes([string]$siteMapAfter.sitemapxml)
                )
            ).ToLowerInvariant()
            if ([string]::Join('|', $runtimeAfterNames) -cne
                    [string]::Join('|', $expectedRuntimeNames) -or
                $membershipHashAfter -cne $membershipHashBefore -or
                $siteMapHashAfter -cne $siteMapHashBefore -or
                $script:Counts.PATCH -ne 0 -or $script:Counts.POST -ne 1) {
                $reconciled = $false
            }
            if (-not $reconciled) {
                $script:Journal.Result = if ($candidateConsoleReleaseVersion -eq '2.2C') {
                    'PHASE_2_2C_PUBLISH_ONLY_OUTCOME_UNRECONCILED'
                } else {
                    'PHASE_2_2B_PUBLISH_ONLY_OUTCOME_UNRECONCILED'
                }
                $script:Journal.PublishXml = 'RECONCILIATION_FAILED'
                $script:Journal.PostPublishState = $postPublishState
                $script:Journal.RequestCounts = $script:Counts
                Save-Journal
                if ($candidateConsoleReleaseVersion -eq '2.2C') {
                    throw 'PHASE_2_2C_PUBLISH_ONLY_OUTCOME_UNRECONCILED'
                }
                throw 'PHASE_2_2B_PUBLISH_ONLY_OUTCOME_UNRECONCILED'
            }
            $script:Journal.Result = if ($candidateConsoleReleaseVersion -eq '2.2C') {
                'PHASE_2_2C_PUBLISH_ONLY_RECONCILED'
            } else {
                'PHASE_2_2B_PUBLISH_ONLY_RECONCILED'
            }
            $script:Journal.PostPublishState = $postPublishState
            $script:Journal.SolutionMembershipFingerprintAfter = $membershipHashAfter
            $script:Journal.PublishXml = if ($null -eq $publishStatus) {
                'AMBIGUOUS_RESPONSE_GET_RECONCILED'
            } else {
                "GET_RECONCILED:$publishStatus"
            }
            $publishEntry.State = 'GET_RECONCILED'
            $script:Journal.RequestCounts = $script:Counts
            Save-Journal
            [ordered]@{
                Result = [string]$script:Journal.Result
                Environment = $target.EnvironmentName
                AppUniqueName = $target.AppUniqueName
                SolutionUniqueName = $target.SolutionUniqueName
                ResourceIds = @($publishResourceIds)
                ResourcePatchCount = $script:Counts.PATCH
                PublishXmlCount = $script:Counts.POST
                PublishXmlResponse = $publishStatus
                PublishXmlScope = $script:Journal.PublishXmlScope
                PostPublishState = $postPublishState
                AutomaticRetries = 0
                EvidencePath = $EvidencePath
            } | ConvertTo-Json -Depth 10
            return
        }

        if ($PublishOnly) {
            if ($script:Counts.PATCH -ne 0 -or $script:Counts.POST -ne 0) {
                Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:WRITE_COUNT'
            }
            $publishResourceIds = [System.Collections.Generic.List[string]]::new()
            $currentStateBeforePublish = [ordered]@{}
            foreach ($resource in $resources) {
                $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)[0]
                $matches = @($existing.value | Where-Object name -CEQ $resource.Name)
                if ($matches.Count -ne 1) {
                    Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:RESOURCE_IDENTITY'
                }
                $resourceId = [string]$matches[0].webresourceid
                $membership = Get-DataverseJson -Path (
                    "solutioncomponents?%24select=objectid,componenttype&" +
                    "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $resourceId"
                )
                if (@($membership.value | Where-Object {
                    [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                    [string]$_.objectid -ieq $resourceId
                }).Count -ne 1) {
                    Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:SOLUTION_MEMBERSHIP'
                }
                $state = Get-ExactWebResourceState -Resource $resource -ResourceId $resourceId
                $expectedHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                if ($state.CurrentSha256 -cne $expectedHash) {
                    Stop-PublishOnlyPreflight "CANDIDATE_CONSOLE_SOURCE_CONTENT_DRIFT:$($resource.Name)"
                }
                if ([string]$state.PublishedSha256 -notmatch '^[0-9a-f]{64}$') {
                    Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:PUBLISHED_EVIDENCE_MISSING'
                }
                $definitionEquivalence = Test-WebResourceDefinitionEquivalence `
                    -PublishedSha256 $state.PublishedSha256 `
                    -CurrentSha256 $state.CurrentSha256 `
                    -ExpectedSha256 $expectedHash
                if (-not ([string]$state.EffectiveSha256 -match '^[0-9a-f]{64}$')) {
                    Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:EFFECTIVE_CONTENT_UNVERIFIED'
                }
                if (-not $definitionEquivalence.IsReconciled) {
                    $publishResourceIds.Add($resourceId)
                }
                $entry.State = if ($definitionEquivalence.IsReconciled) {
                    'PREPUBLISH_DEFINITIONS_RECONCILED'
                } else {
                    'PREPUBLISH_PUBLISHED_LAYER_REQUIRES_RECONCILIATION'
                }
                $entry.WebResourceId = $resourceId
                $script:Journal.PrePublishHashes[$resource.Name] = $expectedHash
                $currentStateBeforePublish[$resource.Name] = [ordered]@{
                    CurrentSha256 = $state.CurrentSha256
                    PublishedSha256 = $state.PublishedSha256
                    EffectiveSha256 = $state.EffectiveSha256
                    EffectiveEvidence = $state.EffectiveEvidence
                    PublishedMatchesCurrent = $state.PublishedMatchesCurrent
                    ExpectedSha256 = $expectedHash
                    RequiresPublication = -not $definitionEquivalence.IsReconciled
                }
                Save-Journal
            }
            if ($resources.Count -ne 5 -or
                @($script:Journal.Dispatches | Where-Object {
                    $_.Name -in $canonicalCandidateConsoleNames -and
                    [string]::IsNullOrWhiteSpace([string]$_.WebResourceId)
                }).Count -ne 0 -or
                @($script:Journal.Dispatches |
                    Where-Object Name -in $canonicalCandidateConsoleNames |
                    ForEach-Object WebResourceId | Select-Object -Unique).Count -ne 5) {
                Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:RESOURCE_SCOPE'
            }

            $runtimeResources = Get-DataverseJson -Path (
                "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
                "%24filter=startswith(name,'$candidateConsolePrefix')"
            )
            $runtimeCandidateConsoleNames = @(
                $runtimeResources.value |
                    Where-Object { [string]$_.name -like "$candidateConsolePrefix*" } |
                    ForEach-Object { [string]$_.name } |
                    Sort-Object
            )
            if ([string]::Join('|', $runtimeCandidateConsoleNames) -cne
                [string]::Join('|', $canonicalCandidateConsoleNames)) {
                Stop-PublishOnlyPreflight 'CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT'
            }

            $sitemapHashBefore = [Convert]::ToHexString(
                [Security.Cryptography.SHA256]::HashData(
                    [Text.UTF8Encoding]::new($false).GetBytes([string]$siteMap.sitemapxml)
                )
            ).ToLowerInvariant()
            $script:Journal.CurrentStateBeforePublish = $currentStateBeforePublish
            $script:Journal.ResourcesRequiringPublication = @(
                $resources |
                    Where-Object { $currentStateBeforePublish[$_.Name].RequiresPublication } |
                    ForEach-Object Name
            )
            $script:Journal.ResourceIds = @(
                $publishResourceIds | Select-Object -Unique
            )
            $script:Journal.SiteMapSha256Before = $sitemapHashBefore
            $solutionMembershipHashBefore = Get-SolutionMembershipFingerprint -Components $memberships.value
            $script:Journal.SolutionMembershipFingerprintBefore = $solutionMembershipHashBefore
            $script:Journal.PublishXmlScope = "$($script:Journal.ResourceIds.Count) exact canonical Candidate Console web resources"
            $script:Journal.PatchCountBeforePublish = $script:Counts.PATCH
            Save-Journal

            $publishStatus = $null
            $publishAttempted = $false
            if ($script:Journal.ResourceIds.Count -gt 0) {
                foreach ($resourceId in $script:Journal.ResourceIds) {
                    if ($resourceId -notin @(
                        $script:Journal.Dispatches |
                            Where-Object Name -in $canonicalCandidateConsoleNames |
                            ForEach-Object WebResourceId
                    )) {
                        Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:PUBLISH_SCOPE'
                    }
                }
                $parameterXml = if ($null -ne $phase22BUiRelease) {
                    New-CandidateConsoleReleasePublishXml -WebResourceIds $script:Journal.ResourceIds
                } else {
                    New-CandidateConsolePublishParameterXml -WebResourceIds $script:Journal.ResourceIds
                }
                $expectedParameterXml = "<importexportxml><webresources>$(
                    ($script:Journal.ResourceIds | ForEach-Object { "<webresource>$_</webresource>" }) -join ''
                )</webresources></importexportxml>"
                if ($parameterXml -cne $expectedParameterXml -or
                    $script:Counts.PATCH -ne 0 -or $script:Counts.POST -ne 0) {
                    Stop-PublishOnlyPreflight 'MANAGED_ARTIFACT_SOURCE_QUALIFICATION_FAILED:PUBLISH_SCOPE'
                }
                $publishEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $publishLabel)[0]
                $publishEntry.State = 'DISPATCH_RESERVED'
                $script:Journal.PublishXml = 'DISPATCH_RESERVED'
                $script:Journal.ParameterXml = $parameterXml
                Save-Journal
                $publishAttempted = $true
                try {
                    $publish = Invoke-DataverseRequest -Method POST -Path 'PublishXml' `
                        -Body ([ordered]@{ ParameterXml = $parameterXml })
                    $publishStatus = [int]$publish.StatusCode
                } catch {
                    $script:Journal.PublishXml = 'OUTCOME_AMBIGUOUS'
                    $publishEntry.State = 'OUTCOME_AMBIGUOUS'
                    Save-Journal
                }
                if ($null -ne $publishStatus) {
                    $publishEntry.HttpStatus = $publishStatus
                    $script:Journal.PublishXml = "RESPONSE_RECEIVED:$publishStatus"
                    Save-Journal
                }
            }

            $reconciled = $true
            $postPublishState = [ordered]@{}
            try {
                foreach ($resource in $resources) {
                    $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)[0]
                    $state = Get-ExactWebResourceState -Resource $resource -ResourceId ([string]$entry.WebResourceId)
                    $expectedHash = [string]$expectedCandidateConsoleHashes[$resource.Name]
                    $layerEquivalence = Test-WebResourceLayerEquivalence `
                        -PublishedSha256 $state.PublishedSha256 `
                        -CurrentSha256 $state.CurrentSha256 `
                        -EffectiveSha256 $state.EffectiveSha256 `
                        -ExpectedSha256 $expectedHash
                    if (-not $layerEquivalence.IsReconciled -or
                        [string]$script:Journal.PrePublishHashes[$resource.Name] -cne $state.CurrentSha256) {
                        $reconciled = $false
                    }
                    $membership = Get-DataverseJson -Path (
                        "solutioncomponents?%24select=objectid,componenttype&" +
                        "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $($entry.WebResourceId)"
                    )
                    if (@($membership.value | Where-Object {
                        [int]$_.componenttype -eq $target.WebResourceObjectTypeCode -and
                        [string]$_.objectid -ieq [string]$entry.WebResourceId
                    }).Count -ne 1) {
                        $reconciled = $false
                    }
                    $postPublishState[$resource.Name] = [ordered]@{
                        CurrentReadPath = $state.CurrentReadPath
                        CurrentSha256 = $state.CurrentSha256
                        PublishedSha256 = $state.PublishedSha256
                        EffectiveSha256 = $state.EffectiveSha256
                        EffectiveEvidence = $state.EffectiveEvidence
                        CurrentComponentState = $state.CurrentComponentState
                        PublishedComponentState = $state.PublishedComponentState
                        PublishedMatchesCurrent = $layerEquivalence.PublishedMatchesCurrent
                        ExpectedSha256 = $expectedHash
                    }
                }
                $siteMapAfter = Get-DataverseJson -Path (
                    "sitemaps($($target.SiteMapId))?%24select=sitemapid,sitemapnameunique,isappaware,componentstate,sitemapxml"
                )
                $siteMapHashAfter = [Convert]::ToHexString(
                    [Security.Cryptography.SHA256]::HashData(
                        [Text.UTF8Encoding]::new($false).GetBytes([string]$siteMapAfter.sitemapxml)
                    )
                ).ToLowerInvariant()
                $appAfter = Get-DataverseJson -Path (
                    "appmodules?%24select=appmoduleid,uniquename,name,statecode,componentstate&" +
                    "%24filter=uniquename eq '$($target.AppUniqueName)'"
                )
                $membershipsAfter = Get-DataverseJson -Path (
                    "solutioncomponents?%24select=objectid,componenttype&" +
                    "%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid)"
                )
                $solutionMembershipHashAfter = Get-SolutionMembershipFingerprint -Components $membershipsAfter.value
                $runtimeResourcesAfter = Get-DataverseJson -Path (
                    "$($target.WebResourceEntitySet)?%24select=webresourceid,name&" +
                    "%24filter=startswith(name,'$candidateConsolePrefix')"
                )
                $runtimeCandidateConsoleNamesAfter = @(
                    $runtimeResourcesAfter.value |
                        Where-Object { [string]$_.name -like "$candidateConsolePrefix*" } |
                        ForEach-Object { [string]$_.name } |
                        Sort-Object
                )
                if ($siteMapHashAfter -cne $sitemapHashBefore -or
                    [string]$siteMapAfter.sitemapid -ine $target.SiteMapId -or
                    [string]$siteMapAfter.sitemapnameunique -cne $target.SiteMapUniqueName -or
                    @($appAfter.value).Count -ne 1 -or
                    [string]$appAfter.value[0].appmoduleid -ine $target.AppId -or
                    [string]$appAfter.value[0].uniquename -cne $target.AppUniqueName -or
                    [string]$appAfter.value[0].name -cne 'BSO-RS-Support' -or
                    [int]$appAfter.value[0].statecode -ne 0 -or
                    $solutionMembershipHashAfter -cne $solutionMembershipHashBefore -or
                    [string]::Join('|', $runtimeCandidateConsoleNamesAfter) -cne
                        [string]::Join('|', $canonicalCandidateConsoleNames) -or
                    $script:Counts.PATCH -ne 0 -or
                    $script:Counts.POST -ne [int]$publishAttempted) {
                    $reconciled = $false
                }
            } catch {
                $reconciled = $false
                $script:Journal.Reconciliation = 'GET_FAILED'
            }
            if (-not $reconciled) {
                $script:Journal.Result = 'CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS'
                $script:Journal.PublishXml = 'RECONCILIATION_FAILED'
                Save-Journal
                throw 'CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS'
            }

            $script:Journal.Result = 'CANDIDATE_CONSOLE_FULL_PUBLICATION_SET_RECONCILED'
            $script:Journal.PostPublishState = $postPublishState
            $script:Journal.SolutionMembershipFingerprintAfter = $solutionMembershipHashAfter
            $script:Journal.PublishXml = if (-not $publishAttempted) {
                'NOT_REQUIRED_ALREADY_PUBLISHED'
            } elseif ($null -eq $publishStatus) {
                'AMBIGUOUS_RESPONSE_GET_RECONCILED'
            } else {
                "GET_RECONCILED:$publishStatus"
            }
            if ($publishAttempted) { $publishEntry.State = 'GET_RECONCILED' }
            $script:Journal.RequestCounts = $script:Counts
            Save-Journal
            [ordered]@{
                Result = [string]$script:Journal.Result
                Environment = $target.EnvironmentName
                SolutionUniqueName = $target.SolutionUniqueName
                AppUniqueName = $target.AppUniqueName
                ResourceNames = $canonicalCandidateConsoleNames
                TargetedResourceCount = $resources.Count
                ResourcesRequiringPublication = $script:Journal.ResourcesRequiringPublication
                ResourcesPublished = $script:Journal.ResourcesRequiringPublication
                ResourcePatchCount = $script:Counts.PATCH
                ResourcePostCount = 0
                SiteMapPatchCount = 0
                PublishXmlCount = [int]$publishAttempted
                PublishXmlScope = $script:Journal.PublishXmlScope
                PublishAllXml = 0
                AutomaticRetries = 0
                PublishedState = 'GET_RECONCILED'
                AcceptedHashesUnchanged = $true
                SiteMapUnchanged = $true
                SolutionMembershipUnchanged = $true
                ResourceHashReadback = $postPublishState
                EvidencePath = $EvidencePath
            } | ConvertTo-Json -Depth 8
            return
        }

        if ($RestoreFromRecoveryBackup) {
            $recoveryBackup = Test-Phase22BRecoveryBackup `
                -ManifestPath $RecoveryBackupManifestPath `
                -ExpectedEnvironment $target.EnvironmentName `
                -ExpectedApp $target.AppUniqueName `
                -ExpectedSolution $target.SolutionUniqueName `
                -ExpectedManifestSha256 ([string]$phase22BUiRelease.rollback.backupManifestSha256) `
                -ExpectedCapturePurpose 'Read-only minute-precise Scheduling UI rollback capture to Phase 2.2C polish published baseline' `
                -ResourceIdentities $target.WebResourceIdentities `
                -ReleaseResources $phase22BResourceMap `
                -ResourceNames @($phase22BUiRelease.resources | ForEach-Object name) `
                -RepositoryRoot $repositoryRoot `
                -AllowPublishedLayerUniqueIdDifference
            $backupManifest = Get-Content -LiteralPath $recoveryBackup.ManifestPath -Raw |
                ConvertFrom-Json
            $backupDirectory = Split-Path -Parent $recoveryBackup.ManifestPath
            $restoreFiles = @{}
            $restoreHashes = @{}
            $restoreIds = @()
            foreach ($resource in $resources) {
                $pin = $phase22BResourceMap[$resource.Name]
                $backupRow = @($backupManifest.Resources | Where-Object Name -CEQ $resource.Name)
                $identity = $target.WebResourceIdentities[$resource.Name]
                if ($backupRow.Count -ne 1 -or $null -eq $identity -or
                    [string]$backupRow[0].WebResourceId -ine [string]$identity.WebResourceId) {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_BACKUP_RESOURCE_MISMATCH:$($resource.Name)"
                }
                $backupPath = Join-Path $backupDirectory ([string]$backupRow[0].File)
                $backupBytes = [IO.File]::ReadAllBytes($backupPath)
                $backupHash = [Convert]::ToHexString(
                    [Security.Cryptography.SHA256]::HashData($backupBytes)
                ).ToLowerInvariant()
                if ($backupHash -cne [string]$pin.previousSha256) {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_BACKUP_HASH_MISMATCH:$($resource.Name)"
                }
                $restoreFiles[$resource.Name] = $backupPath
                $restoreHashes[$resource.Name] = $backupHash
                $restoreIds += [string]$identity.WebResourceId
            }
            $parameterXml = New-CandidateConsoleReleasePublishXml -WebResourceIds $restoreIds
            if ($restoreIds.Count -ne 3 -or
                @($restoreIds | Select-Object -Unique).Count -ne 3) {
                throw 'CANDIDATE_CONSOLE_ROLLBACK_PUBLISH_SCOPE_INVALID'
            }

            $script:Journal.Result = 'CANDIDATE_CONSOLE_ROLLBACK_DISPATCHING'
            $script:Journal.RollbackApprovalCommit = $RollbackApprovalCommit
            $script:Journal.RecoveryBackup = $recoveryBackup
            $script:Journal.RollbackScope = @($resources | ForEach-Object Name)
            $script:Journal.RollbackPublishXml = $parameterXml
            $script:Journal.RollbackResourceHashes = [ordered]@{}
            foreach ($resource in $resources) {
                $script:Journal.RollbackResourceHashes[$resource.Name] = [ordered]@{
                    InstalledSha256 = [string]$phase22BResourceMap[$resource.Name].sha256
                    RestoreSha256 = [string]$restoreHashes[$resource.Name]
                    WebResourceId = [string]$target.WebResourceIdentities[$resource.Name].WebResourceId
                }
            }
            Save-Journal

            foreach ($resource in $resources) {
                $resourceId = [string]$target.WebResourceIdentities[$resource.Name].WebResourceId
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId $resourceId -AllowDistinctDraftUniqueId -AllowPublishedUniqueIdChange
                $stateGate = Test-CandidateConsoleRecoveryRestoreState `
                    -State $state `
                    -ExpectedWebResourceId $resourceId `
                    -ExpectedCandidateSha256 ([string]$phase22BResourceMap[$resource.Name].sha256)
                if (-not $stateGate.CanRestore) {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_LIVE_STATE_CHANGED:$($resource.Name):$([string]::Join(',', $stateGate.Failures))"
                }
                $read = Invoke-DataverseRequest -Method GET `
                    -Path "$($target.WebResourceEntitySet)($resourceId)?%24select=webresourceid,name,displayname,webresourcetype,content"
                $etag = [string]$read.Headers['ETag']
                if ([int]$read.StatusCode -lt 200 -or [int]$read.StatusCode -ge 300 -or
                    $etag -cne [string]$state.PublishedETag) {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_ETAG_OR_READBACK_INVALID:$($resource.Name)"
                }
                $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)
                if ($entry.Count -ne 1 -or $entry[0].State -cne 'PLANNED') {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_JOURNAL_INVALID:$($resource.Name)"
                }
                $entry[0].WebResourceId = $resourceId
                $entry[0].ETag = $etag
                $entry[0].State = 'DISPATCH_RESERVED'
                Save-Journal
                $content = [Convert]::ToBase64String([IO.File]::ReadAllBytes($restoreFiles[$resource.Name]))
                try {
                    $patch = Invoke-DataverseRequest -Method PATCH `
                        -Path "$($target.WebResourceEntitySet)($resourceId)" `
                        -Body ([ordered]@{ content = $content }) `
                        -ETag $etag -WithSolutionHeader
                } catch {
                    $entry[0].State = 'OUTCOME_AMBIGUOUS'
                    $script:Journal.Result = 'CANDIDATE_CONSOLE_ROLLBACK_OUTCOME_AMBIGUOUS'
                    Save-Journal
                    throw 'Candidate Console rollback PATCH outcome is uncertain; stop without retry.'
                }
                $entry[0].HttpStatus = [int]$patch.StatusCode
                if ([int]$patch.StatusCode -lt 200 -or [int]$patch.StatusCode -ge 300) {
                    $entry[0].State = "REJECTED_OR_UNCERTAIN:$($patch.StatusCode)"
                    $script:Journal.Result = 'CANDIDATE_CONSOLE_ROLLBACK_OUTCOME_AMBIGUOUS'
                    Save-Journal
                    throw "Candidate Console rollback PATCH failed or is uncertain: $($resource.Name); no retry."
                }
                $entry[0].State = 'PATCH_ACKNOWLEDGED'
                Save-Journal
                $draft = Get-CurrentWebResource -ResourceId $resourceId
                if ([string]$draft.Row.name -cne $resource.Name -or
                    [string]$draft.Row.content -cne $content) {
                    $entry[0].State = 'RESTORE_DRAFT_READBACK_MISMATCH'
                    $script:Journal.Result = 'CANDIDATE_CONSOLE_ROLLBACK_OUTCOME_AMBIGUOUS'
                    Save-Journal
                    throw "Candidate Console rollback draft readback differs: $($resource.Name); stop without retry."
                }
                $entry[0].State = 'RESTORE_DRAFT_RECONCILED'
                Save-Journal
            }

            foreach ($resource in $resources) {
                $resourceId = [string]$target.WebResourceIdentities[$resource.Name].WebResourceId
                $state = Get-ExactWebResourceState -Resource $resource `
                    -ResourceId $resourceId -AllowDistinctDraftUniqueId -AllowPublishedUniqueIdChange
                $draftGate = Test-Phase22BPublishableDraft `
                    -State $state `
                    -ExpectedCurrentSha256 ([string]$restoreHashes[$resource.Name]) `
                    -ExpectedPublishedSha256 ([string]$phase22BResourceMap[$resource.Name].sha256)
                if (-not $draftGate.IsPublishable) {
                    throw "CANDIDATE_CONSOLE_ROLLBACK_DRAFT_SET_INVALID:$($resource.Name):$([string]::Join(',', $draftGate.Failures))"
                }
            }
            $publishEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $publishLabel)
            if ($publishEntry.Count -ne 1 -or $script:Counts.POST -ne 0) {
                throw 'CANDIDATE_CONSOLE_ROLLBACK_PUBLISH_JOURNAL_INVALID'
            }
            $publishEntry[0].State = 'DISPATCH_RESERVED'
            $script:Journal.PublishXml = 'DISPATCH_RESERVED'
            $script:Journal.ParameterXml = $parameterXml
            Save-Journal
            try {
                $publish = Invoke-DataverseRequest -Method POST -Path 'PublishXml' `
                    -Body ([ordered]@{ ParameterXml = $parameterXml })
            } catch {
                $publishEntry[0].State = 'OUTCOME_AMBIGUOUS'
                $script:Journal.PublishXml = 'OUTCOME_AMBIGUOUS'
                $script:Journal.Result = 'CANDIDATE_CONSOLE_ROLLBACK_OUTCOME_AMBIGUOUS'
                Save-Journal
                throw 'Scoped rollback PublishXml outcome is uncertain; stop without retry.'
            }
            $publishEntry[0].HttpStatus = [int]$publish.StatusCode
            if ([int]$publish.StatusCode -lt 200 -or [int]$publish.StatusCode -ge 300) {
                $publishEntry[0].State = "REJECTED_OR_UNCERTAIN:$($publish.StatusCode)"
                $script:Journal.PublishXml = "REJECTED_OR_UNCERTAIN:$($publish.StatusCode)"
                $script:Journal.Result = 'CANDIDATE_CONSOLE_ROLLBACK_OUTCOME_AMBIGUOUS'
                Save-Journal
                throw 'Scoped rollback PublishXml failed or is uncertain; stop without retry.'
            }
            $publishEntry[0].State = "ACCEPTED:$($publish.StatusCode)"
            $script:Journal.PublishXml = "ACCEPTED:$($publish.StatusCode)"
            foreach ($resource in $resources) {
                $resource.Path = [string]$restoreFiles[$resource.Name]
                $expectedCandidateConsoleHashes[$resource.Name] = [string]$restoreHashes[$resource.Name]
            }
            Assert-PublishedWebResourceReadback
            $script:Journal.Result = if ($isScheduling24Release) {
                'CANDIDATE_CONSOLE_SCHEDULING_2_4_ROLLBACK_RECONCILED'
            } else {
                'CANDIDATE_CONSOLE_MINUTE_PRECISE_ROLLBACK_RECONCILED'
            }
            $script:Journal.RollbackState = 'RESTORED_AND_READBACK_VERIFIED'
            $script:Journal.RequestCounts = $script:Counts
            Save-Journal
            [ordered]@{
                Result = [string]$script:Journal.Result
                Environment = $target.EnvironmentName
                AppUniqueName = $target.AppUniqueName
                ResourceNames = @($resources | ForEach-Object Name)
                ResourceCount = $resources.Count
                RestoredSha256 = $restoreHashes
                PatchCount = $script:Counts.PATCH
                PublishXmlCount = $script:Counts.POST
                PublishXmlScope = 'Exact three approved WebResources'
                PublishAllXml = 0
                AutomaticRetries = 0
                Readback = 'CURRENT_PUBLISHED_SERVED_GET_RECONCILED'
                RollbackApprovalCommit = $RollbackApprovalCommit
                EvidencePath = $EvidencePath
            } | ConvertTo-Json -Depth 10
            return
        }

        if ($Apply -and $candidateConsoleReleaseVersion -in @('2.2C', '2.3', '2.4') -and
            -not $ResumePhase22BPublishOnly) {
            $recoveryBackup = Test-Phase22BRecoveryBackup `
                -ManifestPath $RecoveryBackupManifestPath `
                -ExpectedEnvironment $target.EnvironmentName `
                -ExpectedApp $target.AppUniqueName `
                -ExpectedSolution $target.SolutionUniqueName `
                -ExpectedManifestSha256 ([string]$phase22BUiRelease.rollback.backupManifestSha256) `
                -ExpectedCapturePurpose $(if ($isScheduling24Release) {
                    'Read-only final Scheduling 2.4 rollback capture to Scheduling UI 2.3 published baseline'
                } elseif ($isMinutePreciseRelease) {
                    'Read-only minute-precise Scheduling UI rollback capture to Phase 2.2C polish published baseline'
                } elseif ($isPolishRelease) {
                    'Read-only Phase 2.2C polish LIVE rollback capture to Phase 2.2C published baseline'
                } else {
                    'Read-only Phase 2.2C LIVE rollback capture to Phase 2.2B published baseline'
                }) `
                -ResourceIdentities $target.WebResourceIdentities `
                -ReleaseResources $phase22BResourceMap `
                -ResourceNames @($phase22BUiRelease.resources | ForEach-Object name) `
                -RepositoryRoot $repositoryRoot `
                -AllowPublishedLayerUniqueIdDifference
            $script:Journal.RecoveryBackup = $recoveryBackup
            Save-Journal
        }

        foreach ($resource in $resources) {
            $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)[0]
            $matches = @($existing.value | Where-Object name -CEQ $resource.Name)
            if ($matches.Count -ne 1) { throw "Refresh resource identity changed after preflight: $($resource.Name)" }
            $resourceId = [string]$matches[0].webresourceid
            $expectedContent = [Convert]::ToBase64String([IO.File]::ReadAllBytes($resource.Path))
            $readResponse = Invoke-DataverseRequest -Method GET `
                -Path "$($target.WebResourceEntitySet)($resourceId)?%24select=webresourceid,name,displayname,webresourcetype,content"
            if ([int]$readResponse.StatusCode -lt 200 -or [int]$readResponse.StatusCode -ge 300) {
                throw "Refresh resource GET failed: $($resource.Name)"
            }
            $etag = [string]$readResponse.Headers['ETag']
            if ([string]::IsNullOrWhiteSpace($etag)) {
                throw "Refresh resource ETag is unavailable: $($resource.Name)"
            }
            $readback = (Get-CurrentWebResource -ResourceId $resourceId).Row
            if ([string]$readback.name -cne $resource.Name -or
                [string]$readback.displayname -cne $resource.DisplayName -or
                [int]$readback.webresourcetype -ne $resource.Type) {
                throw "Refresh resource identity changed after preflight: $($resource.Name)"
            }
            if ($null -ne $phase22BUiRelease) {
                $identity = $target.WebResourceIdentities[$resource.Name]
                $baselinePin = $phase22BBaselineMap[$resource.Name]
                $preWriteState = Get-ExactWebResourceState `
                    -Resource $resource -ResourceId $resourceId `
                    -AllowDistinctDraftUniqueId:($candidateConsoleReleaseVersion -eq '2.2B' -or $isPolishRelease) `
                    -AllowPublishedUniqueIdChange:($candidateConsoleReleaseVersion -in @('2.2C', '2.3', '2.4'))
                $polishStateValid = $false
                if ($isPolishRelease) {
                    $polishPin = @($phase22BUiRelease.resources | Where-Object name -CEQ $resource.Name)[0]
                    $polishStateValid = (Test-Phase22CReconciliationState -State $preWriteState `
                        -SourceSha256 ([string]$polishPin.sha256) `
                        -BaselineSha256 ([string]$polishPin.previousSha256) `
                        -BaselineVersion ([string]$baselinePin.publishedVersion) -AllowMatchingDrafts) -and
                        $etag -ceq [string]$preWriteState.PublishedETag
                }
                if ($resourceId -ine [string]$identity.WebResourceId -or
                    [string]$readback.webresourceid -ine $resourceId -or
                    ($candidateConsoleReleaseVersion -eq '2.2B' -and
                        [string]$readback.webresourceidunique -ine
                            [string]$identity.WebResourceIdUnique) -or
                    ($isPolishRelease -and -not $polishStateValid) -or
                    (-not $isPolishRelease -and (
                    $preWriteState.CurrentSha256 -cne [string]$baselinePin.currentSha256 -or
                    $preWriteState.PublishedSha256 -cne [string]$baselinePin.publishedSha256 -or
                    $preWriteState.EffectiveSha256 -cne [string]$baselinePin.servedSha256 -or
                    -not $preWriteState.PublishedMatchesCurrent -or
                    [int]$preWriteState.CurrentComponentState -ne 0 -or
                    [int]$preWriteState.PublishedComponentState -ne 0 -or
                    $preWriteState.CurrentVersionNumber -cne [string]$baselinePin.publishedVersion -or
                    $preWriteState.PublishedVersionNumber -cne [string]$baselinePin.publishedVersion))) {
                    throw 'CANDIDATE_CONSOLE_PHASE_2_2B_PREWRITE_BASELINE_DRIFT'
                }
            }
            if ($null -ne $sourceAheadRelease) {
                $pin = @($sourceAheadRelease.resources | Where-Object name -CEQ $resource.Name)
                if ($pin.Count -ne 1) {
                    throw 'CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED'
                }
                $currentHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
                    [Convert]::FromBase64String([string]$readback.content))).ToLowerInvariant()
                $sourceHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
                    [Convert]::FromBase64String($expectedContent))).ToLowerInvariant()
                if (($isPolishRelease -and $currentHash -cne $preWriteState.CurrentSha256) -or
                    (-not $isPolishRelease -and $currentHash -cne $pin[0].previousSha256) -or
                    $sourceHash -cne $pin[0].sha256) {
                    throw 'CANDIDATE_CONSOLE_SOURCE_BASELINE_CONCURRENT_CHANGE'
                }
            }
            if ($null -ne $phase22BUiRelease) {
                $patchWindowCheck = Get-Phase22BWindowCheck `
                    -Window $phase22BWindowEvidence `
                    -PublishingWindow ([string]$phase22BUiRelease.exclusivePublishingWindow)
                $script:Journal.ExclusiveWindowChecks.Add([ordered]@{
                    Stage = 'IMMEDIATE_PRE_PATCH'
                    ResourceName = $resource.Name
                    CheckedAtUtc = $patchWindowCheck.CheckedAtUtc
                    StartUtc = $patchWindowCheck.StartUtc
                    EndUtc = $patchWindowCheck.EndUtc
                    CoordinationObservedAtUtc = $patchWindowCheck.CoordinationObservedAtUtc
                })
                Save-Journal
            }
            $entry.WebResourceId = $resourceId
            if ([string]$readback.content -ceq $expectedContent) {
                $entry.State = 'GET_RECONCILED_UNCHANGED'
            } else {
                $entry.State = 'DISPATCH_RESERVED'
                Save-Journal
                $patch = Invoke-DataverseRequest -Method PATCH `
                    -Path "$($target.WebResourceEntitySet)($resourceId)" `
                    -Body ([ordered]@{ content = $expectedContent }) -ETag $etag -WithSolutionHeader
                $entry.HttpStatus = [int]$patch.StatusCode
                if ([int]$patch.StatusCode -lt 200 -or [int]$patch.StatusCode -ge 300) {
                    $entry.State = "REJECTED_OR_UNCERTAIN:$($patch.StatusCode)"
                    Save-Journal
                    throw "Refresh resource PATCH failed or is uncertain: $($resource.Name); no retry."
                }
                $entry.State = 'PATCH_ACKNOWLEDGED'
                Save-Journal
                $readback = (Get-CurrentWebResource -ResourceId $resourceId).Row
                if ([string]$readback.name -cne $resource.Name -or
                    [string]$readback.displayname -cne $resource.DisplayName -or
                    [int]$readback.webresourcetype -ne $resource.Type -or
                    [string]$readback.content -cne $expectedContent) {
                    throw "Refresh resource PATCH readback mismatch: $($resource.Name); stop without retry."
                }
                $entry.State = 'GET_RECONCILED'
            }
            $script:Journal.ResourceIds = @($script:Journal.ResourceIds) + $resourceId
            Save-Journal
        }

        if ($null -ne $sourceAheadRelease) {
            foreach ($resource in $resources) {
                $resourceId = [string]@($existing.value | Where-Object name -CEQ $resource.Name)[0].webresourceid
                $current = (Get-CurrentWebResource -ResourceId $resourceId).Row
                $pin = @($sourceAheadRelease.resources | Where-Object name -CEQ $resource.Name)
                if ($pin.Count -ne 1) {
                    throw 'CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED'
                }
                $currentHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
                    [Convert]::FromBase64String([string]$current.content))).ToLowerInvariant()
                if ([string]$current.webresourceid -ine $resourceId -or
                    [string]$current.name -cne $resource.Name -or
                    [string]$current.displayname -cne $resource.DisplayName -or
                    [int]$current.webresourcetype -ne $resource.Type -or
                    $currentHash -cne $pin[0].sha256) {
                    throw 'CANDIDATE_CONSOLE_SOURCE_BASELINE_PREPUBLICATION_DRIFT'
                }
                if ($null -ne $phase22BUiRelease) {
                    $identity = $target.WebResourceIdentities[$resource.Name]
                    $baselinePin = $phase22BBaselineMap[$resource.Name]
                    $prePublishState = Get-ExactWebResourceState `
                        -Resource $resource -ResourceId $resourceId `
                        -AllowDistinctDraftUniqueId `
                        -AllowPublishedUniqueIdChange:($candidateConsoleReleaseVersion -in @('2.2C', '2.3', '2.4'))
                    if ($resourceId -ine [string]$identity.WebResourceId -or
                        ($candidateConsoleReleaseVersion -eq '2.2B' -and
                            [string]$current.webresourceidunique -ine
                                [string]$identity.WebResourceIdUnique) -or
                        $prePublishState.CurrentSha256 -cne [string]$pin[0].sha256 -or
                        $prePublishState.PublishedSha256 -cne
                            [string]$baselinePin.publishedSha256 -or
                        $prePublishState.EffectiveSha256 -cne
                            [string]$baselinePin.servedSha256 -or
                        [int]$prePublishState.PublishedComponentState -ne 0) {
                        throw 'CANDIDATE_CONSOLE_PHASE_2_2B_PREPUBLISH_DRIFT'
                    }
                }
            }
        }
        if ($null -ne $phase22BUiRelease) {
            $publishWindowCheck = Get-Phase22BWindowCheck `
                -Window $phase22BWindowEvidence `
                -PublishingWindow ([string]$phase22BUiRelease.exclusivePublishingWindow)
            $script:Journal.ExclusiveWindowChecks.Add([ordered]@{
                Stage = 'IMMEDIATE_PRE_PUBLISHXML'
                CheckedAtUtc = $publishWindowCheck.CheckedAtUtc
                StartUtc = $publishWindowCheck.StartUtc
                EndUtc = $publishWindowCheck.EndUtc
                CoordinationObservedAtUtc = $publishWindowCheck.CoordinationObservedAtUtc
            })
            Save-Journal
        }
        $parameterXml = New-CandidateConsolePublishParameterXml `
            -WebResourceIds $script:Journal.ResourceIds
        $publishEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $publishLabel)[0]
        $publishEntry.State = 'DISPATCH_RESERVED'
        $script:Journal.PublishXml = 'DISPATCH_RESERVED'
        $script:Journal.ParameterXml = $parameterXml
        Save-Journal
        $publish = Invoke-DataverseRequest -Method POST -Path 'PublishXml' `
            -Body ([ordered]@{ ParameterXml = $parameterXml })
        $publishEntry.HttpStatus = [int]$publish.StatusCode
        if ([int]$publish.StatusCode -lt 200 -or [int]$publish.StatusCode -ge 300) {
            $publishEntry.State = "REJECTED_OR_UNCERTAIN:$($publish.StatusCode)"
            $script:Journal.PublishXml = "REJECTED_OR_UNCERTAIN:$($publish.StatusCode)"
            Save-Journal
            throw 'Scoped srapp/webresource PublishXml failed or is uncertain; stop without retry.'
        }
        $publishEntry.State = "ACCEPTED:$($publish.StatusCode)"
        $script:Journal.PublishXml = "ACCEPTED:$($publish.StatusCode)"
        Assert-PublishedWebResourceReadback
        $script:Journal.Result = if ($null -ne $phase22BUiRelease) {
            if ($isScheduling24Release) {
                'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PUBLISHED'
            } elseif ($isMinutePreciseRelease) {
                'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PUBLISHED'
            } elseif ($candidateConsoleReleaseVersion -eq '2.2C') {
                'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_PUBLISHED'
            } else {
                'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PUBLISHED'
            }
        } elseif ($null -ne $phase22AUiRelease) {
            'CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_PUBLISHED'
        } else {
            'CANDIDATE_CONSOLE_REFRESHED'
        }
        Save-Journal
        [ordered]@{
            Result = if ($DevelopmentSourceAhead) {
                if ($null -ne $phase22BUiRelease) {
                    if ($isScheduling24Release) {
                        'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PUBLISHED'
                    } elseif ($isMinutePreciseRelease) {
                        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PUBLISHED'
                    } elseif ($candidateConsoleReleaseVersion -eq '2.2C') {
                        'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_PUBLISHED'
                    } else {
                        'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PUBLISHED'
                    }
                } elseif ($null -ne $phase22AUiRelease) {
                    'CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_PUBLISHED'
                } elseif ($normalOnlyRelease) {
                    'CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_PUBLISHED'
                } elseif ($normalModeRelease) {
                    'CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_PUBLISHED'
                } elseif ($candidatePaginationRelease) {
                    'CANDIDATE_CONSOLE_PAGINATION_RELEASE_PUBLISHED'
                } else {
                    'CANDIDATE_CONSOLE_DEV_SOURCE_AHEAD_REFRESHED'
                }
            } else {
                'CANDIDATE_CONSOLE_REFRESHED'
            }
            Environment = $target.EnvironmentName
            AppUniqueName = $target.AppUniqueName
            SolutionUniqueName = $target.SolutionUniqueName
            DevelopmentSourceAhead = [bool]$DevelopmentSourceAhead
            SourceAheadReleaseScope = [string]$sourceAheadRelease.scope
            NormalOnlyRelease = [bool]$normalOnlyRelease
            NormalModeRelease = [bool]$normalModeRelease
            Phase22AUiRelease = $null -ne $phase22AUiRelease
            Phase22BUiRelease = $null -ne $phase22BUiRelease
            VersionedUiRelease = if ($null -ne $phase22BUiRelease) {
                $candidateConsoleReleaseVersion
            } else { $null }
            ExclusivePublishingWindowConfirmed = [bool]$ExclusivePublishingWindowConfirmed
            Resources = @($resources | ForEach-Object Name)
            WebResourcePatchCount = $script:Counts.PATCH
            SitemapPatchCount = 0
            PublishXmlCount = 1
            PublishXmlScope = "$($resources.Count) exact web resources"
            PublishAllXml = 0
            PublishedWebResourceReadback = if ($null -ne $phase22UiRelease) {
                'CURRENT_PUBLISHED_SERVED_GET_RECONCILED'
            } else {
                'GET_RECONCILED'
            }
            ServedGetCount = $script:Counts.SERVED_GET
            ResourceHashReadback = $script:Journal.PostPublishState
            AutomaticRetries = 0
            EvidencePath = $EvidencePath
        } | ConvertTo-Json -Depth 8
        return
    }

    if ($Continue) {
        foreach ($resource in $resources) {
            $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)
            $matches = @($existing.value | Where-Object name -CEQ $resource.Name)
            if ($entry.Count -ne 1 -or $entry[0].State -notin @('GET_RECONCILED', 'UNCERTAIN_OR_REJECTED') -or
                $matches.Count -ne 1) {
                throw "Continuation resource inventory is not exact: $($resource.Name)"
            }
            $resourceId = [string]$matches[0].webresourceid
            $readback = Get-DataverseJson -Path "$($target.WebResourceEntitySet)($resourceId)?%24select=webresourceid,name,displayname,webresourcetype,content"
            $membership = Get-DataverseJson -Path "solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $resourceId"
            if ([string]$readback.name -cne $resource.Name -or
                [string]$readback.displayname -cne $resource.DisplayName -or
                [int]$readback.webresourcetype -ne $resource.Type -or
                [string]$readback.content -cne [Convert]::ToBase64String([IO.File]::ReadAllBytes($resource.Path)) -or
                @($membership.value | Where-Object { [int]$_.componenttype -eq $target.WebResourceObjectTypeCode }).Count -ne 1) {
                throw "Continuation resource content or Solution membership differs: $($resource.Name)"
            }
            $entry[0].State = 'GET_RECONCILED'
            $entry[0].WebResourceId = $resourceId
            $createdIdsForJournal = @($script:Journal.ResourceIds)
            if ($resourceId -notin $createdIdsForJournal) {
                $script:Journal.ResourceIds = @($createdIdsForJournal) + $resourceId
            }
        }
        Save-Journal
        Assert-UnpublishedSiteMap -ExpectedXml $proposed.Xml
        $script:Journal.SiteMapPatch = 'GET_RECONCILED_DRAFT'
        Save-Journal
    }

    if (-not $Continue) {
      $parent = Split-Path -Parent $EvidencePath
      if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
          throw 'Candidate Console evidence parent directory must already exist.'
      }
      $journalStream = [IO.File]::Open($EvidencePath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
      $journalStream.Dispose()
      $script:Journal = [ordered]@{
        Result = 'DISPATCHING'
        Environment = $target.EnvironmentName
        AppUniqueName = $target.AppUniqueName
        SolutionUniqueName = $target.SolutionUniqueName
        Dispatches = [System.Collections.Generic.List[object]]::new()
        ResourceIds = @()
        SiteMapPatch = 'NOT_DISPATCHED'
        PublishXml = 'NOT_DISPATCHED'
        RequestCounts = $script:Counts
        AutomaticRetries = 0
      }
      foreach ($resource in $resources) {
        $script:Journal.Dispatches.Add([ordered]@{
            Name = $resource.Name
            State = 'PLANNED'
            HttpStatus = $null
            WebResourceId = $null
        })
      }
      $script:Journal.Dispatches.Add([ordered]@{
        Name = $finalDispatchName
        State = 'PLANNED'
        HttpStatus = $null
        WebResourceId = $null
      })
      Save-Journal
    }

    $createdIds = [System.Collections.Generic.List[string]]::new()
    if ($Continue) {
        foreach ($id in @($script:Journal.ResourceIds)) {
            if ([string]$id -notmatch '^[0-9a-fA-F-]{36}$') { throw 'Journal contains an invalid existing web resource ID.' }
            $createdIds.Add([string]$id)
        }
    }
    foreach ($resource in $resources) {
        $entry = @($script:Journal.Dispatches | Where-Object Name -CEQ $resource.Name)[0]
        if ($entry.State -eq 'GET_RECONCILED') { continue }
        if ($Continue -and $resource.Name -ceq 'os_/bso/candidate-console.html') {
            $matches = @($existing.value | Where-Object name -CEQ $resource.Name)
            if ($matches.Count -ne 1 -or $entry.State -cne 'UNCERTAIN_OR_REJECTED') {
                throw 'Only the exact previously accepted HTML resource may be reconciled in continuation.'
            }
            $existingId = [string]$matches[0].webresourceid
            $bytes = [IO.File]::ReadAllBytes($resource.Path)
            $readback = Get-DataverseJson -Path "$($target.WebResourceEntitySet)($existingId)?%24select=webresourceid,name,displayname,webresourcetype,content"
            $membership = Get-DataverseJson -Path "solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $existingId"
            if ([string]$readback.name -cne $resource.Name -or
                [string]$readback.displayname -cne $resource.DisplayName -or
                [int]$readback.webresourcetype -ne $resource.Type -or
                [string]$readback.content -cne [Convert]::ToBase64String($bytes) -or
                @($membership.value | Where-Object { [int]$_.componenttype -eq $target.WebResourceObjectTypeCode }).Count -ne 1) {
                throw 'Previously accepted HTML web resource does not reconcile exactly.'
            }
            $entry.State = 'GET_RECONCILED'
            $entry.HttpStatus = 204
            $entry.WebResourceId = $existingId
            $createdIds.Add($existingId)
            $script:Journal.ResourceIds = @($createdIds)
            Save-Journal
            continue
        }
        if ($entry.State -cne 'PLANNED') { throw 'Candidate Console web resource dispatch is not fresh.' }
        $entry.State = 'DISPATCH_RESERVED'
        Save-Journal
        $bytes = [IO.File]::ReadAllBytes($resource.Path)
        $payload = [ordered]@{
            name = $resource.Name
            displayname = $resource.DisplayName
            description = 'VN LMV IT DEV Candidate Management console. Business writes use os_sr_cact.'
            webresourcetype = $resource.Type
            content = [Convert]::ToBase64String($bytes)
        }
        $response = Invoke-DataverseRequest -Method POST -Path $target.WebResourceEntitySet `
            -Body $payload -WithSolutionHeader
        if ([int]$response.StatusCode -notin @(201, 204)) {
            $entry.State = 'UNCERTAIN_OR_REJECTED'
            $entry.HttpStatus = [int]$response.StatusCode
            Save-Journal
            throw "Candidate Console resource create failed or is uncertain: $($resource.Name)"
        }
        $created = if ([string]::IsNullOrWhiteSpace([string]$response.Content)) { $null } else {
            $response.Content | ConvertFrom-Json
        }
        $resourceId = if ($created -and $created.webresourceid) { [string]$created.webresourceid } else { $null }
        if (-not $resourceId) {
            $createdRows = Get-DataverseJson -Path "$($target.WebResourceEntitySet)?%24select=webresourceid,name&%24filter=name eq '$($resource.Name)'"
            if (@($createdRows.value).Count -eq 1) {
                $resourceId = [string]$createdRows.value[0].webresourceid
            }
        }
        if ($resourceId -notmatch '^[0-9a-fA-F-]{36}$') {
            $entry.State = 'UNCERTAIN_OR_REJECTED'
            $entry.HttpStatus = [int]$response.StatusCode
            Save-Journal
            throw "Candidate Console create returned no valid resource identity: $($resource.Name)"
        }
        $entry.State = 'CREATE_ACCEPTED'
        $entry.HttpStatus = [int]$response.StatusCode
        $entry.WebResourceId = $resourceId
        $createdIds.Add($resourceId)
        $script:Journal.ResourceIds = @($createdIds)
        Save-Journal
        $readback = Get-DataverseJson -Path "$($target.WebResourceEntitySet)($resourceId)?%24select=webresourceid,name,displayname,webresourcetype,content"
        $membership = Get-DataverseJson -Path "solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value eq $($solutionRows.value[0].solutionid) and objectid eq $resourceId"
        $expectedContent = [Convert]::ToBase64String($bytes)
        if ([string]$readback.name -cne $resource.Name -or
            [string]$readback.displayname -cne $resource.DisplayName -or
            [int]$readback.webresourcetype -ne $resource.Type -or
            [string]$readback.content -cne $expectedContent -or
            @($membership.value | Where-Object { [int]$_.componenttype -eq $target.WebResourceObjectTypeCode }).Count -ne 1) {
            $entry.State = 'RECONCILIATION_FAILED'
            Save-Journal
            throw "Candidate Console web resource or Solution membership did not reconcile: $($resource.Name)"
        }
        $entry.State = 'GET_RECONCILED'
        Save-Journal
    }

    $lastEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $finalDispatchName)[0]
    if (-not $Continue -and -not $CreateNewResources -and -not $RefreshExisting) {
      $lastEntry.State = 'DISPATCH_RESERVED'
      $script:Journal.SiteMapPatch = 'DISPATCH_RESERVED'
      Save-Journal
      $patch = Invoke-DataverseRequest -Method PATCH -Path "sitemaps($($target.SiteMapId))" `
          -Body ([ordered]@{ sitemapxml = $proposed.Xml }) -ETag $etag
      if ([int]$patch.StatusCode -lt 200 -or [int]$patch.StatusCode -ge 300) {
        $script:Journal.SiteMapPatch = "REJECTED_OR_UNCERTAIN:$($patch.StatusCode)"
        Save-Journal
        throw 'Candidate Management sitemap update failed or is uncertain; stop without retry.'
      }
      $script:Journal.SiteMapPatch = "ACCEPTED:$($patch.StatusCode)"
      Save-Journal
      Assert-UnpublishedSiteMap -ExpectedXml $proposed.Xml
      $script:Journal.SiteMapPatch = 'GET_RECONCILED_DRAFT'
      Save-Journal
    } elseif ($CreateNewResources -or $RefreshExisting) {
      $script:Journal.SiteMapPatch = 'NOT_REQUIRED_EXISTING_NAVIGATION_RECONCILED'
      Save-Journal
    }

    $webresourceXml = [System.Text.StringBuilder]::new()
    [void]$webresourceXml.Append('<webresources>')
    foreach ($resourceId in $createdIds) {
        [void]$webresourceXml.Append("<webresource>$resourceId</webresource>")
    }
    [void]$webresourceXml.Append('</webresources>')
    $parameterXml = "<importexportxml>$($webresourceXml.ToString())<appmodules><appmodule>$($target.AppId)</appmodule></appmodules></importexportxml>"
    $script:Journal.PublishXml = 'DISPATCH_RESERVED'
    Save-Journal
    $publish = Invoke-DataverseRequest -Method POST -Path 'PublishXml' `
        -Body ([ordered]@{ ParameterXml = $parameterXml })
    if ([int]$publish.StatusCode -lt 200 -or [int]$publish.StatusCode -ge 300) {
        $script:Journal.PublishXml = "REJECTED_OR_UNCERTAIN:$($publish.StatusCode)"
        Save-Journal
        throw 'Scoped srapp/webresource PublishXml failed or is uncertain; stop without retry.'
    }
    $script:Journal.PublishXml = "ACCEPTED:$($publish.StatusCode)"
    Save-Journal
    $publishedSiteMap = Get-DataverseJson -Path "sitemaps($($target.SiteMapId))?%24select=sitemapnameunique,sitemapxml,componentstate"
    if ([string]$publishedSiteMap.sitemapxml -cne $proposed.Xml -or
        [string]$publishedSiteMap.sitemapnameunique -cne $target.SiteMapUniqueName) {
        $script:Journal.Result = 'PUBLISH_ACCEPTED_RECONCILIATION_FAILED'
        Save-Journal
        throw 'Scoped publication returned success but the srapp sitemap readback differs.'
    }
    Assert-PublishedWebResourceReadback
    $lastEntry.State = 'GET_RECONCILED'
    $lastEntry.HttpStatus = [int]$publish.StatusCode
    $script:Journal.Result = 'CANDIDATE_CONSOLE_SCOPED_PUBLISH_RECONCILED'
    $script:Journal.RequestCounts = $script:Counts
    Save-Journal
    [ordered]@{
        Result = [string]$script:Journal.Result
        Environment = $target.EnvironmentName
        AppUniqueName = $target.AppUniqueName
        NavigationTitle = 'Candidate Management'
        WebResourceNames = @($resources | ForEach-Object Name)
        WebResourceCount = $createdIds.Count
        SiteMapPatchCount = $script:Counts.PATCH
        PublishXmlCount = 1
        PublishXmlIncludesOnlyTargetAppAndSelectedWebResources = $true
        PublishedWebResourceReadback = 'GET_RECONCILED'
        PublishAllXml = 0
        AutomaticRetries = 0
        RequestCounts = $script:Counts
        EvidencePath = $EvidencePath
    } | ConvertTo-Json -Depth 8
}
finally {
    $script:AccessToken = $null
}
