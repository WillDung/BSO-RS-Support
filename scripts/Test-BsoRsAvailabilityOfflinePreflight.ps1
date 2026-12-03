#requires -Version 7.4
[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = [IO.Path]::GetFullPath($RepositoryRoot)
if (-not (Test-Path -LiteralPath (Join-Path $root 'AGENTS.md') -PathType Leaf)) {
    throw 'RepositoryRoot must point to the BSO-RS-Support repository.'
}

function Get-RelativePath([string]$Path) {
    [IO.Path]::GetRelativePath($root, $Path).Replace('\', '/')
}

function Get-SourceHash([string]$RelativePath) {
    $path = Join-Path $root $RelativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        return $null
    }
    (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Add-FlowActions([System.Collections.IDictionary]$Actions, [System.Collections.IDictionary]$Index) {
    foreach ($name in $Actions.Keys) {
        $action = $Actions[$name]
        if ($Index.ContainsKey($name)) {
            throw "Duplicate Flow action name: $name"
        }
        $Index[$name] = $action
        foreach ($childName in @('actions', 'else', 'default')) {
            if (-not $action.ContainsKey($childName)) { continue }
            $container = $action[$childName]
            $children = if ($childName -eq 'actions') { $container } else { $container.actions }
            if ($children -is [System.Collections.IDictionary]) {
                Add-FlowActions $children $Index
            }
        }
        if ($action.ContainsKey('cases')) {
            foreach ($branch in $action.cases.Values) {
                if ($branch.actions -is [System.Collections.IDictionary]) {
                    Add-FlowActions $branch.actions $Index
                }
            }
        }
    }
}

function Test-LocalGitCommit([string]$Revision) {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return $false }
    $null = & git -C $root cat-file -e "$Revision^{commit}" 2>$null
    return $LASTEXITCODE -eq 0
}

$manifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
$resourceInventory = foreach ($resource in $manifest.resources) {
    $relativeResourcePath = 'solutions/CandidateConsole/WebResources/' + $resource.name
    $sourceHash = Get-SourceHash $relativeResourcePath
    [ordered]@{
        name = $resource.name
        path = $relativeResourcePath
        declaredSha256 = $resource.sha256
        sourceSha256 = $sourceHash
        matchesDeclaredHash = $sourceHash -ceq $resource.sha256
        status = if ($sourceHash -ceq $resource.sha256) { 'MATCH' } else { 'SOURCE_DRIFT' }
    }
}

$htmlPath = Join-Path $root 'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.html'
$cssPath = Join-Path $root 'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.css'
$consoleScriptPath = Join-Path $root 'solutions\CandidateConsole\WebResources\os_\bso\candidate-console.js'
$html = Get-Content -LiteralPath $htmlPath -Raw
$cssHash = (Get-FileHash -LiteralPath $cssPath -Algorithm SHA256).Hash.ToLowerInvariant()
$consoleScriptHash = (Get-FileHash -LiteralPath $consoleScriptPath -Algorithm SHA256).Hash.ToLowerInvariant()
$cssToken = [regex]::Match($html, 'candidate-console\.css\?v=([a-fA-F0-9]+)')
$scriptToken = [regex]::Match($html, 'candidate-console\.js\?v=([a-fA-F0-9]+)')
$cacheReferencesMatch = $cssToken.Success -and $scriptToken.Success -and
    $cssHash.StartsWith($cssToken.Groups[1].Value.ToLowerInvariant(), [StringComparison]::Ordinal) -and
    $consoleScriptHash.StartsWith($scriptToken.Groups[1].Value.ToLowerInvariant(), [StringComparison]::Ordinal)

$flowPath = 'solutions/AvailabilityQuery/os_sr_avchk.clientdata.json'
$flowDefinition = Get-Content -LiteralPath (Join-Path $root $flowPath) -Raw | ConvertFrom-Json -AsHashtable
$flowActions = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
Add-FlowActions $flowDefinition.properties.definition.actions $flowActions
$graphAction = $flowActions['Find_meeting_times']
$graphBody = [string]$graphAction.inputs.parameters['request/body']
$intervalMatch = [regex]::Match($graphBody, 'availabilityViewInterval["'']?\s*:\s*(\d+)')
$graphInterval = if ($intervalMatch.Success) { [int]$intervalMatch.Groups[1].Value } else { $null }
$terminalAction = $flowActions['Write_terminal_result']

$apiContractPath = 'solutions/AvailabilityQuery/availability-result-api.contract.json'
$apiContract = Get-Content -LiteralPath (Join-Path $root $apiContractPath) -Raw | ConvertFrom-Json
$providerInput = @($apiContract.inputs | Where-Object name -CEQ 'ProviderResponse')
$providerMetadataPath = Join-Path $root 'solutions\customapis\os_sr_avq_complete\customapirequestparameters\ProviderResponse\customapirequestparameter.xml'
[xml]$providerMetadata = Get-Content -LiteralPath $providerMetadataPath -Raw
$providerMetadataOptional = $providerMetadata.DocumentElement.isoptional -ceq '1'
$providerMetadataString = $providerMetadata.DocumentElement.type -ceq '10'
$completeSource = Get-Content -LiteralPath (Join-Path $root 'solutions\AvailabilityQuery\CompleteAvailabilityQuery.cs') -Raw
$providerResponseNotPersisted = $completeSource -match 'ProviderResponse' -and
    $apiContract.errors -match 'never persisted'
$providerContractMatches = $providerInput.Count -eq 1 -and
    $providerInput[0].type -ceq 'String' -and -not $providerInput[0].required -and
    $providerMetadataOptional -and $providerMetadataString -and
    $providerResponseNotPersisted -and
    @($terminalAction.inputs.parameters.Keys | Where-Object { $_ -ceq 'item/ProviderResponse' }).Count -eq 1

$availabilityProvider = Get-Content -LiteralPath (Join-Path $root 'solutions\CandidateCore\AsyncRound1AvailabilityProvider.cs') -Raw
$operationalIsFalse = $availabilityProvider -match 'public bool IsOperational\s*=>\s*false\s*;'
$currentStatePath = Join-Path $root 'docs\CURRENT_STATE.md'
$currentState = Get-Content -LiteralPath $currentStatePath -Raw
$knownOfflineBlockersPresent = $currentState -match 'SYNTHETIC_CALLER_PRIVILEGES_REJECTED' -and
    $currentState -match 'state and status `Draft`' -and
    $currentState -match 'authorized BSO synthetic Candidate remains absent' -and
    $currentState -match 'No official-BSO-scoped synthetic root Candidate is available'

$pinnedDependencies = @(
    [ordered]@{ pullRequest = 16; revision = 'd27f1297f3607382605bf113bbd9cc3cfaa6882c'; expectedGraphIntervalMinutes = 15 }
    [ordered]@{ pullRequest = 26; revision = 'ce517fefe85da4210ae2323031477c5045635615'; expectedScenarios = 11 }
    [ordered]@{ pullRequest = 28; revision = '7fe8c352eda15cfe8b076bc2647bd83533988806'; expectedIntegratedScenarios = 8 }
    [ordered]@{ pullRequest = 30; revision = 'daa6917da582a9cca6c7ddf32de459574f079eb7'; expectedDomTests = 1 }
)
foreach ($dependency in $pinnedDependencies) {
    $dependency['availableInLocalGit'] = Test-LocalGitCommit $dependency.revision
}
$integrationTestPath = Join-Path $root 'tests\OfflineBookingIntegration\CandidateConsoleOffline.test.cjs'
$domIntegrationPresent = Test-Path -LiteralPath $integrationTestPath -PathType Leaf

$inventoryPaths = @(
    'solutions/AvailabilityQuery/os_sr_avchk.clientdata.json',
    'solutions/AvailabilityQuery/GraphScheduleAdapter.cs',
    'solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs',
    'solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs',
    'solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs',
    'solutions/customapis/os_sr_avq_complete/customapi.xml',
    'solutions/customapis/os_sr_avq_complete/customapirequestparameters/ProviderResponse/customapirequestparameter.xml'
) + @($resourceInventory.path)
$sourceInventory = foreach ($relativePath in $inventoryPaths) {
    [ordered]@{
        path = $relativePath
        sha256 = Get-SourceHash $relativePath
        deploymentDisposition = if ($relativePath.StartsWith('solutions/', [StringComparison]::Ordinal)) {
            'PRODUCTION_SOURCE_CANDIDATE_REQUIRES_RELEASE_REVIEW'
        } else {
            'WEB_RESOURCE_SOURCE_CANDIDATE_REQUIRES_RELEASE_REVIEW'
        }
    }
}

$checks = @(
    [ordered]@{
        name = 'Phase 2.2D Console source matches its local manifest'
        status = if (@($resourceInventory | Where-Object { -not $_.matchesDeclaredHash }).Count -eq 0) { 'PASS' } else { 'BLOCKED' }
        details = 'Historical/local manifest is unchanged; source mismatches are reported, not overwritten.'
    }
    [ordered]@{
        name = 'Console CSS and JavaScript cache references match current bytes'
        status = if ($cacheReferencesMatch) { 'PASS' } else { 'BLOCKED' }
        details = "CSS token=$($cssToken.Groups[1].Value); JavaScript token=$($scriptToken.Groups[1].Value)."
    }
    [ordered]@{
        name = 'Graph source requests the approved 15-minute grid'
        status = if ($graphInterval -eq 15) { 'PASS' } else { 'BLOCKED' }
        observedIntervalMinutes = $graphInterval
        requiredIntervalMinutes = 15
        details = 'The checked-in base source is distinct from the pinned PR #16 overlay.'
    }
    [ordered]@{
        name = 'ProviderResponse is optional String input and not persisted'
        status = if ($providerContractMatches) { 'PASS' } else { 'BLOCKED' }
        details = 'Flow/API source contract compatibility only; no live handoff is established.'
    }
    [ordered]@{
        name = 'Schedule-write provider remains fail-closed'
        status = if ($operationalIsFalse) { 'PASS' } else { 'BLOCKED' }
        details = 'Read-only result evidence does not authorize schedule mutations.'
    }
    [ordered]@{
        name = 'Pinned source commits and PR #30 DOM test are locally available'
        status = if (@($pinnedDependencies | Where-Object { -not $_.availableInLocalGit }).Count -eq 0 -and $domIntegrationPresent) { 'PASS' } else { 'BLOCKED' }
        details = 'This script checks local Git objects/files only; it never fetches or downloads dependencies.'
    }
    [ordered]@{
        name = 'Fresh authorized BSO synthetic DEV acceptance prerequisites'
        status = 'BLOCKED'
        details = 'Latest recorded state: verifier rejects the BSO caller, the authorized synthetic Candidate is absent, and Flow is Draft/OFF.'
        lastRecordedStateMatchesCurrentState = $knownOfflineBlockersPresent
    }
)

$result = [ordered]@{
    result = 'OFFLINE_PREFLIGHT_COMPLETED_RELEASE_BLOCKED'
    generatedAtUtc = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    repositoryRoot = $root
    deploymentEligible = $false
    currentGraphIntervalMinutes = $graphInterval
    pinnedDependencies = $pinnedDependencies
    localDomIntegrationPresent = $domIntegrationPresent
    consoleResources = @($resourceInventory)
    consoleCacheReferences = [ordered]@{
        stylesheet = [ordered]@{
            path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.css'
            token = if ($cssToken.Success) { $cssToken.Groups[1].Value.ToLowerInvariant() } else { $null }
            sourceSha256 = $cssHash
            matches = $cssToken.Success -and $cssHash.StartsWith(
                $cssToken.Groups[1].Value.ToLowerInvariant(), [StringComparison]::Ordinal)
        }
        javascript = [ordered]@{
            path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js'
            token = if ($scriptToken.Success) { $scriptToken.Groups[1].Value.ToLowerInvariant() } else { $null }
            sourceSha256 = $consoleScriptHash
            matches = $scriptToken.Success -and $consoleScriptHash.StartsWith(
                $scriptToken.Groups[1].Value.ToLowerInvariant(), [StringComparison]::Ordinal)
        }
    }
    sourceInventory = @($sourceInventory)
    checks = $checks
    externalGates = @(
        'Exact owner-confirmed DEV target and fresh operator identity agreement'
        'Effective official-BSO privileges including team-derived access'
        'Authorized official-BSO synthetic Candidate scope; never substitute SingleUserDev'
        'Read-only Flow Draft/OFF and effective Dataverse/Graph connection identity readback'
        'Separately approved, synthetic weekday Graph Free/Busy run and sanitized evidence'
        'B1/B2 and Graph provenance before trusted app handoff'
        'Separate approval for booking, organizer, invitation, or Teams behavior'
    )
    safety = [ordered]@{
        liveOperationPerformed = $false
        tenantOrGraphConnectionAttempted = $false
        sourceFilesWritten = $false
        packageCreated = $false
        activationOrBusinessWritePerformed = $false
    }
}
$result | ConvertTo-Json -Depth 12
