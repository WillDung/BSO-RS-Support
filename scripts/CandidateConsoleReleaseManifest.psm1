Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'BsoRsPathValidation.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleEnvironmentConfiguration.psm1') -Force

$script:CandidateConsoleReleaseNames = @(
    'os_/bso/candidate-console.css',
    'os_/bso/candidate-console.html',
    'os_/bso/candidate-console.js'
)

function Get-CandidateConsoleJsonProperty {
    param(
        [Parameter(Mandatory)][System.Text.Json.JsonElement]$Object,
        [Parameter(Mandatory)][string]$Name
    )

    if ($Object.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID'
    }
    $matches = @($Object.EnumerateObject() | Where-Object { $_.Name -ieq $Name })
    if ($matches.Count -ne 1 -or $matches[0].Name -cne $Name) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID'
    }
    return $matches[0].Value
}

function Get-CandidateConsoleJsonString {
    param(
        [Parameter(Mandatory)][System.Text.Json.JsonElement]$Object,
        [Parameter(Mandatory)][string]$Name
    )

    $value = Get-CandidateConsoleJsonProperty -Object $Object -Name $Name
    if ($value.ValueKind -ne [System.Text.Json.JsonValueKind]::String) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID'
    }
    return $value.GetString()
}

function Get-CandidateConsolePhase22CReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][hashtable]$ResourceIdentities,
        [Parameter(Mandatory)][hashtable]$SourcePaths,
        [Parameter(Mandatory)][string]$Phase22BManifestPath
    )

    $expectedPath = Join-Path $RepositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
    if (-not (Test-BsoRsCanonicalPathEqual -FirstPath $ManifestPath -SecondPath $expectedPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED'
    }

    $manifestText = Get-Content -LiteralPath $ManifestPath -Raw
    $document = [System.Text.Json.JsonDocument]::Parse($manifestText)
    try {
        $calendarElement = Get-CandidateConsoleJsonProperty -Object $document.RootElement `
            -Name 'calendarAuthorizationWindow'
        $calendar = [pscustomobject]@{
            start = Get-CandidateConsoleJsonString -Object $calendarElement -Name 'start'
            end = Get-CandidateConsoleJsonString -Object $calendarElement -Name 'end'
            timeZone = Get-CandidateConsoleJsonString -Object $calendarElement -Name 'timeZone'
        }
        $attestationElement = Get-CandidateConsoleJsonProperty -Object $document.RootElement `
            -Name 'publisherCoordinationAttestation'
        $attestation = if ($attestationElement.ValueKind -eq [System.Text.Json.JsonValueKind]::Null) {
            $null
        } else {
            [pscustomobject]@{
                status = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'status'
                source = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'source'
                receivedAtLocal = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'receivedAtLocal'
                receivedAtUtc = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'receivedAtUtc'
            }
        }
    } finally {
        $document.Dispose()
    }
    $manifest = $manifestText | ConvertFrom-Json
    if ($manifest.sourceManifest -cne 'CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json' -or
        $manifest.ancestor.manifest -cne 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json') {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST_INVALID'
    }
    $sourceManifestPath = Join-Path $RepositoryRoot (
        'docs\' + [string]$manifest.sourceManifest
    )
    $sourceManifest = Get-Content -LiteralPath $sourceManifestPath -Raw | ConvertFrom-Json
    $ancestorPath = Join-Path $RepositoryRoot (
        'docs\' + [string]$manifest.ancestor.manifest
    )
    if (-not (Test-BsoRsCanonicalPathEqual -FirstPath $ancestorPath -SecondPath $Phase22BManifestPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_ANCESTOR_MISMATCH'
    }
    $ancestor = Get-Content -LiteralPath $Phase22BManifestPath -Raw | ConvertFrom-Json

    $resources = @($manifest.resources)
    $sourceResources = @($sourceManifest.resources)
    $ancestorResources = @($manifest.ancestor.resources)
    $actualNames = @($resources | ForEach-Object { [string]$_.name } | Sort-Object -CaseSensitive)
    if ($manifest.manifestVersion -ne 1 -or
        $manifest.scope -cne 'PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UI_ONLY' -or
        $manifest.environmentName -cne 'VN LMV IT' -or
        $manifest.appUniqueName -cne 'srapp' -or
        $manifest.solutionUniqueName -cne 'os_sr_bso_rs_support' -or
        $manifest.ownerDeploymentApproval -cne 'APPROVED_IN_DEPLOYMENT_REQUEST' -or
        $manifest.deploymentHelperCompatibility -cne 'SUPPORTED_PHASE_2_2C_MANIFEST' -or
        $manifest.status -cnotin @(
            'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED',
            'READY_FOR_DEPLOYMENT',
            'PUBLISHED'
        ) -or
        [string]::Join('|', $actualNames) -cne [string]::Join('|', $script:CandidateConsoleReleaseNames) -or
        $manifest.ancestor.release -cne 'PHASE_2_2B_PUBLISHED' -or
        $manifest.ancestor.manifest -cne 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json' -or
        $ancestor.scope -cne 'PHASE_2_2B_INTERVIEW_TYPE_SEGMENTED_UI' -or
        $ancestor.status -cne 'PUBLISHED' -or
        $ancestor.latestPublishOnlyDeployment.result -cne 'PHASE_2_2B_PUBLISH_ONLY_RECONCILED' -or
        $ancestor.latestPublishOnlyDeployment.allThreePublishedAndServedHashesMatchSource -ne $true -or
        $ancestor.latestPublishOnlyDeployment.noUnexpectedDrafts -ne $true -or
        $ancestor.latestPublishOnlyDeployment.resourcePatchCount -ne 0 -or
        @($sourceResources).Count -ne 3 -or
        @($ancestorResources).Count -ne 3) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST_INVALID'
    }

    $sourceMap = @{}
    foreach ($resource in $sourceResources) {
        $sourceMap[[string]$resource.name] = $resource
    }
    $ancestorMap = @{}
    foreach ($resource in $ancestorResources) {
        $ancestorMap[[string]$resource.name] = $resource
    }
    $publishedVersions = @{}
    $latestReadbackMap = @{}
    foreach ($resource in @($ancestor.latestPublishOnlyDeployment.resources)) {
        $publishedVersions[[string]$resource.name] = [string]$resource.version
        $latestReadbackMap[[string]$resource.name] = $resource
    }
    $ancestorReleaseResources = @{}
    foreach ($resource in @($ancestor.resources)) {
        $ancestorReleaseResources[[string]$resource.name] = $resource
    }

    $normalizedResources = [System.Collections.Generic.List[object]]::new()
    $normalizedBaseline = [System.Collections.Generic.List[object]]::new()
    foreach ($resourceName in $script:CandidateConsoleReleaseNames) {
        $pin = @($resources | Where-Object name -CEQ $resourceName)
        $sourcePin = $sourceMap[$resourceName]
        $ancestorPin = $ancestorMap[$resourceName]
        $ancestorReleasePin = $ancestorReleaseResources[$resourceName]
        $latestReadback = $latestReadbackMap[$resourceName]
        $identity = $ResourceIdentities[$resourceName]
        $version = $publishedVersions[$resourceName]
        if ($pin.Count -ne 1 -or $null -eq $sourcePin -or $null -eq $ancestorPin -or
            $null -eq $ancestorReleasePin -or $null -eq $latestReadback -or
            $null -eq $identity -or
            [string]$pin[0].webResourceId -ine [string]$identity.WebResourceId -or
            [string]$ancestorPin.webResourceId -ine [string]$identity.WebResourceId -or
            [string]$sourcePin.sha256 -cne [string]$pin[0].sha256 -or
            [string]$ancestorPin.sha256 -cne [string]$pin[0].previousSha256 -or
            [string]$ancestorReleasePin.sha256 -cne [string]$pin[0].previousSha256 -or
            [string]$latestReadback.webResourceId -ine [string]$identity.WebResourceId -or
            [string]$latestReadback.currentSha256 -cne [string]$pin[0].previousSha256 -or
            [string]$latestReadback.publishedSha256 -cne [string]$pin[0].previousSha256 -or
            [string]$latestReadback.servedSha256 -cne [string]$pin[0].previousSha256 -or
            [string]$pin[0].sha256 -notmatch '^[0-9a-f]{64}$' -or
            [string]$pin[0].previousSha256 -notmatch '^[0-9a-f]{64}$' -or
            $version -notmatch '^[0-9]+$' -or
            [string]$ancestorPin.publishedVersion -cne $version -or
            [string]$ancestorPin.currentSha256 -cne [string]$pin[0].previousSha256 -or
            [string]$ancestorPin.publishedSha256 -cne [string]$pin[0].previousSha256 -or
            [string]$ancestorPin.servedSha256 -cne [string]$pin[0].previousSha256 -or
            [int]$ancestorPin.draftCount -ne 0) {
            throw "CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_PIN_INVALID:$resourceName"
        }

        $sourcePath = $SourcePaths[$resourceName]
        if ([string]::IsNullOrWhiteSpace([string]$sourcePath) -or
            -not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
            throw "CANDIDATE_CONSOLE_PHASE_2_2C_SOURCE_MISSING:$resourceName"
        }
        $sourceHash = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($sourceHash -cne [string]$pin[0].sha256) {
            throw "CANDIDATE_CONSOLE_PHASE_2_2C_SOURCE_HASH_MISMATCH:$resourceName"
        }

        $normalizedResource = [pscustomobject]@{
            name = [string]$pin[0].name
            sha256 = [string]$pin[0].sha256
            previousSha256 = [string]$pin[0].previousSha256
            cacheToken = if ($null -ne $pin[0].PSObject.Properties['cacheToken']) {
                [string]$pin[0].cacheToken
            } else { '' }
            cacheReferences = if ($null -ne $pin[0].PSObject.Properties['cacheReferences']) {
                $pin[0].cacheReferences
            } else { $null }
        }
        $normalizedResources.Add($normalizedResource)
        $normalizedBaseline.Add([pscustomobject]@{
            name = $resourceName
            sha256 = [string]$pin[0].previousSha256
            currentSha256 = [string]$ancestorPin.currentSha256
            publishedSha256 = [string]$ancestorPin.publishedSha256
            servedSha256 = [string]$ancestorPin.servedSha256
            draftCount = [int]$ancestorPin.draftCount
            webResourceId = [string]$identity.WebResourceId
            publishedVersion = $version
        })
    }

    $html = @($normalizedResources | Where-Object name -CEQ 'os_/bso/candidate-console.html')[0]
    $css = @($normalizedResources | Where-Object name -CEQ 'os_/bso/candidate-console.css')[0]
    $js = @($normalizedResources | Where-Object name -CEQ 'os_/bso/candidate-console.js')[0]
    if ($css.cacheToken -cne $css.sha256.Substring(0, 12) -or
        $js.cacheToken -cne $js.sha256.Substring(0, 12) -or
        $html.cacheReferences.javascript -cne "candidate-console.js?v=$($js.sha256.Substring(0, 12))" -or
        $html.cacheReferences.stylesheet -cne "candidate-console.css?v=$($css.sha256.Substring(0, 12))") {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_CACHE_PIN_INVALID'
    }

    $contract = $manifest.uiContract
    if ($contract.schedulingMethodAppearsFirst -ne $true -or
        $contract.candidateContextReadOnly -ne $true -or
        $contract.onlineOfflineSegmentedControl -ne $true -or
        $contract.singleInterviewDateControl -ne $true -or
        $contract.offlineMeetingRoomRequired -ne $true -or
        $contract.onlineMeetingRoomHiddenAndCleared -ne $true -or
        $contract.assignedTaRequired -ne $true -or
        $contract.availabilityAutomaticallyDebounced -ne $true -or
        [string]::Join('|', @($contract.availabilityStates)) -cne
            'Idle|WaitingForInputs|Pending|Available|Busy|Unknown|Failed|ProviderUnavailable' -or
        $contract.inputChangesClearSlotsAndInvalidateEvidence -ne $true -or
        $contract.staleResponsesIgnored -ne $true -or
        $contract.unknownSlotsDisabled -ne $true -or
        $contract.confirmBookingEnabled -ne $false -or
        $contract.onlineScheduleWritesEnabled -ne $false -or
        $contract.manualSchedulingPreserved -ne $true -or
        $contract.candidateDashboardListDetailsAndHistoryPreserved -ne $true -or
        $manifest.availability.providerOperationalInVerifiedBaseline -ne $false -or
        $manifest.availability.automaticRequestsRequireOperationalBackend -ne $true -or
        $manifest.availability.trustedResultHandoffChanged -ne $false -or
        $manifest.availability.legacyBridgeFallback -ne $false -or
        $manifest.availability.productionMockData -ne $false) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_UI_CONTRACT_INVALID'
    }
    if ($manifest.deployment.eligible -ne $false -or
        $manifest.deployment.writesPerformed -ne ($manifest.status -ceq 'PUBLISHED') -or
        $manifest.deployment.resourceCount -ne 3 -or
        [string]::Join('|', @($manifest.deployment.allowedResources | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $script:CandidateConsoleReleaseNames) -or
        $manifest.deployment.publishAllXml -ne 0 -or
        $manifest.deployment.siteMapChanges -ne 0 -or
        $manifest.deployment.automaticRetries -ne 0 -or
        $manifest.deployment.candidateOrScheduleWrites -ne 0 -or
        $manifest.deployment.providerCalls -ne 0 -or
        $manifest.deployment.invitations -ne 0 -or
        $manifest.restrictions.customPageChanges -ne 0 -or
        $manifest.restrictions.flowChanges -ne 0 -or
        $manifest.restrictions.schemaChanges -ne 0 -or
        $manifest.restrictions.candidateCoreChanges -ne 0 -or
        $manifest.restrictions.providerCalls -ne 0 -or
        $manifest.restrictions.candidateOrScheduleWrites -ne 0 -or
        $manifest.restrictions.invitations -ne 0 -or
        $manifest.restrictions.securityRoleChanges -ne 0 -or
        $manifest.restrictions.commitOrPush -ne $false) {
        throw 'CANDIDATE_CONSOLE_PHASE_2_2C_SCOPE_INVALID'
    }

    $coordinationConfirmed = $null -ne $attestation -and
        $attestation.status -ceq 'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'
    $normalizedContract = [pscustomobject]@{
        control = 'Required native radio group inside fieldset/legend, styled as a segmented control'
        options = @('Online', 'Offline')
        keyboardOperable = [bool]$contract.onlineOfflineSegmentedControl
        selectedAndFocusVisibleStyles = [bool]$contract.onlineOfflineSegmentedControl
        onlineHidesAndClearsRoom = [bool]$contract.onlineMeetingRoomHiddenAndCleared
        offlineShowsAndRequiresRoom = [bool]$contract.offlineMeetingRoomRequired
        candidateDateAndTaContextPreserved = [bool]$contract.assignedTaRequired
        modeChangeInvalidatesAvailabilityEvidenceAndSelectedSlots =
            [bool]$contract.inputChangesClearSlotsAndInvalidateEvidence
        confirmBookingEnabled = [bool]$contract.confirmBookingEnabled
        onlineScheduleWritesEnabled = [bool]$contract.onlineScheduleWritesEnabled
        availabilityProviderCallsEnabled = $false
        manualSchedulingPreserved = [bool]$contract.manualSchedulingPreserved
        candidateDashboardListDetailsAndHistoryPreserved =
            [bool]$contract.candidateDashboardListDetailsAndHistoryPreserved
    }
    $normalizedDeployment = [pscustomobject]@{
        resourceCount = 3
        allowedResources = @($script:CandidateConsoleReleaseNames)
        publishAllXml = 0
        siteMapChanges = 0
        automaticRetries = 0
        candidateOrScheduleWrites = 0
        providerCalls = 0
        invitations = 0
    }
    $normalizedRollback = [pscustomobject]@{
        backupCapturedReadOnly = $manifest.rollback.backupCapturedReadOnly
        liveRollbackTested = $false
        requiresSeparateApprovalAndFreshEtags = $true
        backupManifestSha256 = [string]$manifest.rollback.backupManifestSha256
    }
    $normalizedManifest = [pscustomobject]@{
        manifestVersion = 1
        releaseVersion = '2.2C'
        scope = [string]$manifest.scope
        status = if ($manifest.status -ceq 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED') {
            'PREPARED_BLOCKED'
        } else {
            [string]$manifest.status
        }
        environmentName = [string]$manifest.environmentName
        appUniqueName = [string]$manifest.appUniqueName
        solutionUniqueName = [string]$manifest.solutionUniqueName
        ownerDeploymentApproval = [string]$manifest.ownerDeploymentApproval
        deploymentHelperCompatibility = [string]$manifest.deploymentHelperCompatibility
        exclusivePublishingWindow = if ($coordinationConfirmed) {
            'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
        } else {
            'NOT_CONFIRMED_FOR_THIS_RELEASE'
        }
        exclusivePublishingWindowDetails = [pscustomobject]@{
            start = [string]$calendar.start
            end = [string]$calendar.end
            timeZone = [string]$calendar.timeZone
            exclusivePublisherCoordination = if ($coordinationConfirmed) {
                'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'
            } else { '' }
            coordinationEvidence = if ($coordinationConfirmed) {
                [string]$attestation.source
            } else { '' }
            coordinationReceiptTimestampLocal = if ($coordinationConfirmed) {
                [string]$attestation.receivedAtLocal
            } else { '' }
            coordinationObservedAtUtc = if ($coordinationConfirmed) {
                [string]$attestation.receivedAtUtc
            } else { '' }
        }
        resources = @($normalizedResources)
        baseline = [pscustomobject]@{
            release = 'PHASE_2_2B'
            manifest = [string]$manifest.ancestor.manifest
            resources = @($normalizedBaseline)
            allCurrentPublishedServedMatch = $true
            allDraftCountsZero = $true
        }
        uiContract = $normalizedContract
        deployment = $normalizedDeployment
        rollback = $normalizedRollback
    }

    [pscustomobject]@{
        ReleaseVersion = '2.2C'
        Manifest = $normalizedManifest
        SourceManifest = $sourceManifest
        AncestorManifest = $ancestor
        FreshAttestationPresent = [bool]$coordinationConfirmed
    }
}

function Get-CandidateConsolePolishReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][hashtable]$ResourceIdentities,
        [Parameter(Mandatory)][hashtable]$SourcePaths
    )
    $expectedPath = Join-Path $RepositoryRoot 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'
    if (-not (Test-BsoRsCanonicalPathEqual -FirstPath $ManifestPath -SecondPath $expectedPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED'
    }
    $text = Get-Content -LiteralPath $ManifestPath -Raw
    $document = [System.Text.Json.JsonDocument]::Parse($text)
    try {
        $calendarElement = Get-CandidateConsoleJsonProperty -Object $document.RootElement -Name 'calendarAuthorizationWindow'
        $calendar = [pscustomobject]@{
            start = Get-CandidateConsoleJsonString -Object $calendarElement -Name 'start'
            end = Get-CandidateConsoleJsonString -Object $calendarElement -Name 'end'
            timeZone = Get-CandidateConsoleJsonString -Object $calendarElement -Name 'timeZone'
        }
        $attestationElement = Get-CandidateConsoleJsonProperty -Object $document.RootElement -Name 'publisherCoordinationAttestation'
        $attestation = if ($attestationElement.ValueKind -eq [System.Text.Json.JsonValueKind]::Null) {
            $null
        } else {
            [pscustomobject]@{
                status = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'status'
                source = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'source'
                receivedAtLocal = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'receivedAtLocal'
                receivedAtUtc = Get-CandidateConsoleJsonString -Object $attestationElement -Name 'receivedAtUtc'
            }
        }
    } finally { $document.Dispose() }
    $manifest = $text | ConvertFrom-Json
    if ($calendar.start -cne '2026-11-30T13:00:00+07:00' -or
        $calendar.end -cne '2026-12-31T23:59:59+07:00' -or
        $calendar.timeZone -cne 'Asia/Ho_Chi_Minh' -or
        $manifest.manifestVersion -ne 1 -or $manifest.scope -cne 'PHASE_2_2C_UI_POLISH_ONLY' -or
        $manifest.status -cnotin @('BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED', 'READY_FOR_DEPLOYMENT', 'PUBLISHED') -or
        $manifest.environmentName -cne 'VN LMV IT' -or $manifest.appUniqueName -cne 'srapp' -or
        $manifest.solutionUniqueName -cne 'os_sr_bso_rs_support' -or
        $manifest.ownerDeploymentApproval -cne 'APPROVED_IN_DEPLOYMENT_REQUEST' -or
        $manifest.sourceManifest -cne 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json' -or
        $manifest.ancestorManifest -cne 'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json' -or
        $manifest.deployment.eligible -ne $false -or
        $manifest.deployment.writesPerformed -ne ($manifest.status -ceq 'PUBLISHED') -or
        $manifest.deployment.resourceCount -ne 3 -or
        [string]::Join('|', @($manifest.deployment.allowedResources | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $script:CandidateConsoleReleaseNames) -or
        $manifest.deployment.publishAllXml -ne 0 -or $manifest.deployment.siteMapChanges -ne 0 -or
        $manifest.deployment.automaticRetries -ne 0 -or $manifest.deployment.candidateOrScheduleWrites -ne 0 -or
        $manifest.deployment.providerCalls -ne 0 -or $manifest.deployment.invitations -ne 0 -or
        $manifest.rollback.liveRollbackTested -ne $false -or
        $manifest.rollback.requiresSeparateApprovalAndFreshEtags -ne $true -or
        (($manifest.status -in @('READY_FOR_DEPLOYMENT', 'PUBLISHED')) -and
            ($manifest.rollback.backupCapturedReadOnly -ne $true -or
             $manifest.rollback.backupManifestSha256 -cnotmatch '^[0-9a-f]{64}$'))) {
        throw 'CANDIDATE_CONSOLE_POLISH_RELEASE_MANIFEST_INVALID'
    }
    $source = Get-Content -LiteralPath (Join-Path $RepositoryRoot "docs\$($manifest.sourceManifest)") -Raw | ConvertFrom-Json
    $ancestor = Get-Content -LiteralPath (Join-Path $RepositoryRoot "docs\$($manifest.ancestorManifest)") -Raw | ConvertFrom-Json
    if ($source.scope -cne 'PHASE_2_2C_UI_POLISH_LOCAL_ONLY' -or
        $source.status -cne 'LOCAL_ONLY_NOT_DEPLOYED' -or $source.deployment.eligible -ne $false -or
        $source.deployment.helperCompatibility -cne 'SUPPORTED_PHASE_2_2C_POLISH_MANIFEST' -or
        $source.ancestorManifest -cne $manifest.ancestorManifest -or
        $ancestor.scope -cne 'PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UI_ONLY' -or
        $ancestor.status -cne 'PUBLISHED' -or
        $ancestor.publication.result -cne 'PUBLISHED_AND_INDEPENDENTLY_VERIFIED' -or
        $ancestor.publication.exactThreeResourceScope -ne $true -or
        $ancestor.publication.cacheReferencesVerified -ne $true -or
        @($source.resources).Count -ne 3 -or @($ancestor.resources).Count -ne 3 -or
        @($ancestor.publication.resources).Count -ne 3) {
        throw 'CANDIDATE_CONSOLE_POLISH_ANCESTOR_INVALID'
    }
    $versions = @{
        'os_/bso/candidate-console.html' = '15896489'
        'os_/bso/candidate-console.css' = '15896479'
        'os_/bso/candidate-console.js' = '15896484'
    }
    $ancestorHashes = @{
        'os_/bso/candidate-console.html' = '22085837a06e14b0c57d9d79b28d95c6da4cd737c9977b48d81e326c3463f1fa'
        'os_/bso/candidate-console.css' = '856c19cbaa7b4e841e37190843249f827bab30c27d37f6f7302a76c2e8581b54'
        'os_/bso/candidate-console.js' = 'efc9af3ae083924fc5289b0ada02e8133e5d23f0fbe662123932c4b68c5e2f0d'
    }
    $resources = [System.Collections.Generic.List[object]]::new()
    $baseline = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $script:CandidateConsoleReleaseNames) {
        $pin = @($source.resources | Where-Object name -CEQ $name)
        $prior = @($ancestor.resources | Where-Object name -CEQ $name)
        $published = @($ancestor.publication.resources | Where-Object name -CEQ $name)
        $identity = $ResourceIdentities[$name]
        if ($pin.Count -ne 1 -or $prior.Count -ne 1 -or $published.Count -ne 1 -or $null -eq $identity -or
            [string]$pin[0].webResourceId -ine [string]$identity.WebResourceId -or
            [string]$prior[0].webResourceId -ine [string]$identity.WebResourceId -or
            $pin[0].previousSha256 -cne $prior[0].sha256 -or $prior[0].sha256 -cne $ancestorHashes[$name] -or
            $published[0].sha256 -cne $prior[0].sha256 -or
            [string]$published[0].version -cne $versions[$name] -or
            $pin[0].sha256 -cnotmatch '^[0-9a-f]{64}$' -or $pin[0].previousSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            -not (Test-Path -LiteralPath $SourcePaths[$name] -PathType Leaf) -or
            (Get-FileHash -LiteralPath $SourcePaths[$name] -Algorithm SHA256).Hash.ToLowerInvariant() -cne $pin[0].sha256) {
            throw "CANDIDATE_CONSOLE_POLISH_RELEASE_PIN_INVALID:$name"
        }
        $resources.Add([pscustomobject]@{
            name = $name; sha256 = [string]$pin[0].sha256; previousSha256 = [string]$pin[0].previousSha256
            cacheToken = if ($name -ne 'os_/bso/candidate-console.html') { $pin[0].sha256.Substring(0, 12) } else { '' }
            cacheReferences = if ($name -eq 'os_/bso/candidate-console.html') { $pin[0].cacheReferences } else { $null }
        })
        $baseline.Add([pscustomobject]@{
            name = $name; sha256 = [string]$prior[0].sha256; currentSha256 = [string]$prior[0].sha256
            publishedSha256 = [string]$prior[0].sha256; servedSha256 = [string]$prior[0].sha256
            draftCount = 0; webResourceId = [string]$identity.WebResourceId; publishedVersion = $versions[$name]
        })
    }
    $html = @($resources | Where-Object name -CEQ 'os_/bso/candidate-console.html')[0]
    $css = @($resources | Where-Object name -CEQ 'os_/bso/candidate-console.css')[0]
    $js = @($resources | Where-Object name -CEQ 'os_/bso/candidate-console.js')[0]
    $htmlText = Get-Content -LiteralPath $SourcePaths['os_/bso/candidate-console.html'] -Raw
    if ($html.cacheReferences.stylesheet -cne "candidate-console.css?v=$($css.cacheToken)" -or
        $html.cacheReferences.javascript -cne "candidate-console.js?v=$($js.cacheToken)" -or
        -not $htmlText.Contains($html.cacheReferences.stylesheet) -or
        -not $htmlText.Contains($html.cacheReferences.javascript)) {
        throw 'CANDIDATE_CONSOLE_POLISH_CACHE_PIN_INVALID'
    }
    $contract = $ancestor.uiContract
    if ($contract.onlineOfflineSegmentedControl -ne $true -or $contract.offlineMeetingRoomRequired -ne $true -or
        $contract.onlineMeetingRoomHiddenAndCleared -ne $true -or $contract.assignedTaRequired -ne $true -or
        $contract.inputChangesClearSlotsAndInvalidateEvidence -ne $true -or $contract.staleResponsesIgnored -ne $true -or
        $contract.unknownSlotsDisabled -ne $true -or $contract.confirmBookingEnabled -ne $false -or
        $contract.onlineScheduleWritesEnabled -ne $false -or $contract.manualSchedulingPreserved -ne $true -or
        $contract.candidateDashboardListDetailsAndHistoryPreserved -ne $true -or
        $ancestor.availability.providerOperationalInVerifiedBaseline -ne $false -or
        $ancestor.availability.automaticRequestsRequireOperationalBackend -ne $true -or
        $ancestor.availability.trustedResultHandoffChanged -ne $false -or
        $ancestor.availability.legacyBridgeFallback -ne $false -or $ancestor.availability.productionMockData -ne $false) {
        throw 'CANDIDATE_CONSOLE_POLISH_CONTRACT_INVALID'
    }
    $confirmed = $null -ne $attestation -and $attestation.status -ceq 'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'
    $normalized = [pscustomobject]@{
        manifestVersion = 1; releaseVersion = '2.2C'; scope = $manifest.scope
        status = if ($manifest.status -ceq 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED') { 'PREPARED_BLOCKED' } else { $manifest.status }
        environmentName = $manifest.environmentName; appUniqueName = $manifest.appUniqueName
        solutionUniqueName = $manifest.solutionUniqueName; ownerDeploymentApproval = $manifest.ownerDeploymentApproval
        deploymentHelperCompatibility = 'SUPPORTED_PHASE_2_2C_POLISH_MANIFEST'
        exclusivePublishingWindow = if ($confirmed) { 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE' } else { 'NOT_CONFIRMED_FOR_THIS_RELEASE' }
        exclusivePublishingWindowDetails = [pscustomobject]@{
            start = $calendar.start; end = $calendar.end; timeZone = $calendar.timeZone
            exclusivePublisherCoordination = if ($confirmed) { $attestation.status } else { '' }
            coordinationEvidence = if ($confirmed) { $attestation.source } else { '' }
            coordinationReceiptTimestampLocal = if ($confirmed) { $attestation.receivedAtLocal } else { '' }
            coordinationObservedAtUtc = if ($confirmed) { $attestation.receivedAtUtc } else { '' }
        }
        resources = @($resources)
        baseline = [pscustomobject]@{
            release = 'PHASE_2_2C'; manifest = $manifest.ancestorManifest; resources = @($baseline)
            allCurrentPublishedServedMatch = $true; allDraftCountsZero = $true
        }
        uiContract = [pscustomobject]@{
            control = 'Required native radio group inside fieldset/legend, styled as a segmented control'
            options = @('Online', 'Offline'); keyboardOperable = $true; selectedAndFocusVisibleStyles = $true
            onlineHidesAndClearsRoom = $true; offlineShowsAndRequiresRoom = $true; candidateDateAndTaContextPreserved = $true
            modeChangeInvalidatesAvailabilityEvidenceAndSelectedSlots = $true; confirmBookingEnabled = $false
            onlineScheduleWritesEnabled = $false; availabilityProviderCallsEnabled = $false
            manualSchedulingPreserved = $true; candidateDashboardListDetailsAndHistoryPreserved = $true
        }
        deployment = $manifest.deployment; rollback = $manifest.rollback
    }
    [pscustomobject]@{ ReleaseVersion = '2.2C'; Manifest = $normalized; SourceManifest = $source; AncestorManifest = $ancestor }
}

function Test-CandidateConsoleReleaseState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ExpectedCurrentSha256,
        [Parameter(Mandatory)][string]$ExpectedPublishedSha256,
        [Parameter(Mandatory)][string]$ExpectedServedSha256,
        [Parameter(Mandatory)][string]$CurrentSha256,
        [Parameter(Mandatory)][string]$PublishedSha256,
        [Parameter(Mandatory)][string]$ServedSha256,
        [Parameter(Mandatory)][int]$CurrentComponentState,
        [Parameter(Mandatory)][int]$PublishedComponentState,
        [Parameter(Mandatory)][string]$CurrentVersion,
        [Parameter(Mandatory)][string]$PublishedVersion,
        [Parameter(Mandatory)][string]$CurrentETag,
        [Parameter(Mandatory)][string]$PublishedETag,
        [Parameter(Mandatory)][bool]$ExclusiveWindowConfirmed,
        [Parameter(Mandatory)][bool]$BackupVerified
    )

    $failures = [System.Collections.Generic.List[string]]::new()
    $currentVersionNumber = [long]0
    $publishedVersionNumber = [long]0
    if ($CurrentSha256 -cne $ExpectedCurrentSha256 -or
        $PublishedSha256 -cne $ExpectedPublishedSha256 -or
        $ServedSha256 -cne $ExpectedServedSha256) {
        [void]$failures.Add('LIVE_HASH_DRIFT')
    }
    if ($CurrentComponentState -ne 1 -or $PublishedComponentState -ne 0 -or
        -not [long]::TryParse($CurrentVersion, [ref]$currentVersionNumber) -or
        -not [long]::TryParse($PublishedVersion, [ref]$publishedVersionNumber) -or
        $currentVersionNumber -ne ($publishedVersionNumber + 1)) {
        [void]$failures.Add('DRAFT_STATE_INVALID')
    }
    if ($CurrentETag -cne ('W/"' + $CurrentVersion + '"') -or
        $PublishedETag -cne ('W/"' + $PublishedVersion + '"')) {
        [void]$failures.Add('ETAG_VERSION_MISMATCH')
    }
    if (-not $ExclusiveWindowConfirmed) {
        [void]$failures.Add('EXCLUSIVE_COORDINATION_MISSING')
    }
    if (-not $BackupVerified) {
        [void]$failures.Add('ROLLBACK_BACKUP_UNVERIFIED')
    }
    [pscustomobject]@{
        CanContinue = $failures.Count -eq 0
        Failures = @($failures)
    }
}

function New-CandidateConsoleReleasePublishXml {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$WebResourceIds)

    $expectedIds = @(
        'd83e5079-ced1-f111-a05a-7c1e52376817',
        'dbf3efa7-ced1-f111-a05a-002248a1ba20',
        '564803aa-ced1-f111-a05c-70a8a581cbfa'
    )
    if ($WebResourceIds.Count -ne 3 -or
        @($WebResourceIds | Select-Object -Unique).Count -ne 3 -or
        [string]::Join('|', @($WebResourceIds | Sort-Object)) -cne
            [string]::Join('|', @($expectedIds | Sort-Object))) {
        throw 'CANDIDATE_CONSOLE_RELEASE_PUBLISH_SCOPE_INVALID'
    }
    '<importexportxml><webresources>' +
        (($expectedIds | ForEach-Object { "<webresource>$_</webresource>" }) -join '') +
        '</webresources></importexportxml>'
}

function New-CandidateConsoleRecoveryBackupPackage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$Snapshot,
        [Parameter(Mandatory)][string]$OutputDirectoryPath,
        [Parameter(Mandatory)][string]$ExpectedCapturePurpose,
        [Parameter(Mandatory)][string]$ExpectedEnvironment,
        [Parameter(Mandatory)][string]$ExpectedApp,
        [Parameter(Mandatory)][string]$ExpectedSolution,
        [Parameter(Mandatory)][hashtable]$ResourceIdentities,
        [Parameter(Mandatory)][hashtable]$ReleaseResources,
        [Parameter(Mandatory)][string[]]$ResourceNames,
        [Parameter(Mandatory)][string]$RepositoryRoot
    )

    if (-not [IO.Path]::IsPathFullyQualified($OutputDirectoryPath)) {
        throw 'CANDIDATE_CONSOLE_RECOVERY_BACKUP_OUTPUT_PATH_INVALID'
    }
    $fullOutputPath = ConvertTo-BsoRsCanonicalPath -Path $OutputDirectoryPath
    if ((Test-BsoRsPathWithinDirectory -Path $fullOutputPath -Directory $RepositoryRoot) -or
        (Test-Path -LiteralPath $fullOutputPath) -or
        -not (Test-Path -LiteralPath (Split-Path -Parent $fullOutputPath) -PathType Container)) {
        throw 'CANDIDATE_CONSOLE_RECOVERY_BACKUP_OUTPUT_PATH_INVALID'
    }

    $expectedNames = @($ResourceNames | Sort-Object -CaseSensitive)
    $snapshotNames = @(
        $Snapshot.Resources | ForEach-Object { [string]$_.Name } | Sort-Object -CaseSensitive
    )
    $expectedIds = @(
        $ResourceNames |
            ForEach-Object { [string]$ResourceIdentities[$_].WebResourceId }
    )
    if ($Snapshot.NoProductionWrites -ne $true -or
        [string]$Snapshot.CapturePurpose -cne $ExpectedCapturePurpose -or
        [string]$Snapshot.Environment -cne $ExpectedEnvironment -or
        [string]$Snapshot.AppUniqueName -cne $ExpectedApp -or
        [string]$Snapshot.SolutionUniqueName -cne $ExpectedSolution -or
        @($Snapshot.Resources).Count -ne 3 -or
        [string]::Join('|', $snapshotNames) -cne [string]::Join('|', $expectedNames) -or
        [string]::Join('|', $expectedNames) -cne [string]::Join('|', $script:CandidateConsoleReleaseNames)) {
        throw 'CANDIDATE_CONSOLE_RECOVERY_BACKUP_SNAPSHOT_INVALID'
    }

    $packageRows = [System.Collections.Generic.List[object]]::new()
    $contents = [ordered]@{}
    $uniqueLayerIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    foreach ($resourceName in $ResourceNames) {
        $snapshotRow = @($Snapshot.Resources | Where-Object Name -CEQ $resourceName)
        $identity = $ResourceIdentities[$resourceName]
        $release = $ReleaseResources[$resourceName]
        if ($snapshotRow.Count -ne 1 -or $null -eq $identity -or $null -eq $release) {
            throw "CANDIDATE_CONSOLE_RECOVERY_BACKUP_RESOURCE_MAPPING_INVALID:$resourceName"
        }
        $row = $snapshotRow[0]
        $currentVersion = [long]0
        $publishedVersion = [long]0
        if ([string]$row.WebResourceId -ine [string]$identity.WebResourceId -or
            [string]$row.Name -cne $resourceName -or
            [string]$row.CurrentSha256 -cne [string]$release.previousSha256 -or
            [string]$row.PublishedSha256 -cne [string]$release.previousSha256 -or
            [string]$row.EffectiveSha256 -cne [string]$release.previousSha256 -or
            $row.PublishedMatchesCurrent -ne $true -or
            [int]$row.CurrentComponentState -ne 0 -or
            [int]$row.PublishedComponentState -ne 0 -or
            -not [long]::TryParse([string]$row.CurrentVersionNumber, [ref]$currentVersion) -or
            -not [long]::TryParse([string]$row.PublishedVersionNumber, [ref]$publishedVersion) -or
            $currentVersion -ne $publishedVersion -or
            [string]$row.CurrentETag -cne ('W/"' + $row.CurrentVersionNumber + '"') -or
            [string]$row.PublishedETag -cne ('W/"' + $row.PublishedVersionNumber + '"') -or
            [string]$row.PublishedWebResourceIdUnique -notmatch
                '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' -or
            -not $uniqueLayerIds.Add([string]$row.PublishedWebResourceIdUnique)) {
            throw "CANDIDATE_CONSOLE_RECOVERY_BACKUP_RESOURCE_BASELINE_MISMATCH:$resourceName"
        }
        try {
            $content = [Convert]::FromBase64String([string]$row.PublishedContentBase64)
        } catch {
            throw "CANDIDATE_CONSOLE_RECOVERY_BACKUP_RESOURCE_CONTENT_INVALID:$resourceName"
        }
        $contentHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData($content)
        ).ToLowerInvariant()
        if ($contentHash -cne [string]$release.previousSha256 -or
            [string]$row.CurrentContentBase64 -cne [string]$row.PublishedContentBase64) {
            throw "CANDIDATE_CONSOLE_RECOVERY_BACKUP_RESOURCE_BYTES_MISMATCH:$resourceName"
        }
        $fileName = $resourceName.Split('/')[-1]
        $contents[$fileName] = $content
        $packageRows.Add([ordered]@{
            Name = $resourceName
            File = $fileName
            WebResourceId = [string]$identity.WebResourceId
            WebResourceIdUnique = [string]$row.PublishedWebResourceIdUnique
            PublishedVersionNumber = [string]$row.PublishedVersionNumber
            CurrentETag = [string]$row.CurrentETag
            PublishedETag = [string]$row.PublishedETag
            CurrentSha256 = [string]$row.CurrentSha256
            PublishedSha256 = [string]$row.PublishedSha256
            ServedSha256 = [string]$row.EffectiveSha256
            BackupSha256 = $contentHash
            Bytes = $content.LongLength
            CurrentComponentState = 0
            PublishedComponentState = 0
            DraftCount = 0
        })
    }

    [void][IO.Directory]::CreateDirectory($fullOutputPath)
    foreach ($fileName in $contents.Keys) {
        $filePath = Join-Path $fullOutputPath $fileName
        $stream = [IO.File]::Open(
            $filePath,
            [IO.FileMode]::CreateNew,
            [IO.FileAccess]::Write,
            [IO.FileShare]::None
        )
        try { $stream.Write($contents[$fileName], 0, $contents[$fileName].Length) }
        finally { $stream.Dispose() }
        [IO.File]::SetAttributes(
            $filePath,
            [IO.File]::GetAttributes($filePath) -bor [IO.FileAttributes]::ReadOnly
        )
    }
    $backupManifest = [ordered]@{
        SchemaVersion = 1
        CapturePurpose = $ExpectedCapturePurpose
        EnvironmentName = $ExpectedEnvironment
        AppUniqueName = $ExpectedApp
        SolutionUniqueName = $ExpectedSolution
        CapturedAtUtc = [string]$Snapshot.CapturedOnUtc
        NoProductionWrites = $true
        ResourceCount = 3
        Resources = @($packageRows)
        ScopedPublishXmlDryRun = New-CandidateConsoleReleasePublishXml -WebResourceIds $expectedIds
        CapturePathIsCreateNew = $true
        ResourceFilesMarkedReadOnly = $true
        RestoreProcedure = @(
            'After separate owner approval only, re-read each resource by original WebResourceId and obtain a fresh individual-row ETag.',
            'Conditionally PATCH only the approved WebResourceIds with the captured original content; stop on any ETag or hash mismatch.',
            'Publish once with a WebResource-only PublishXml containing only the captured resource IDs; never use Publish All.',
            'Read back current, published, and served bytes and verify each against the captured SHA-256 values.',
            'This package does not prove a LIVE restore.'
        )
    }
    $manifestPath = Join-Path $fullOutputPath 'backup-manifest.json'
    $manifestBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $backupManifest -Depth 10)
    )
    $manifestStream = [IO.File]::Open(
        $manifestPath,
        [IO.FileMode]::CreateNew,
        [IO.FileAccess]::Write,
        [IO.FileShare]::None
    )
    try { $manifestStream.Write($manifestBytes, 0, $manifestBytes.Length) }
    finally { $manifestStream.Dispose() }
    [IO.File]::SetAttributes(
        $manifestPath,
        [IO.File]::GetAttributes($manifestPath) -bor [IO.FileAttributes]::ReadOnly
    )
    $manifestHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($manifestPath))
    ).ToLowerInvariant()
    [pscustomobject]@{
        ManifestPath = $manifestPath
        ManifestSha256 = $manifestHash
        ResourceCount = 3
        ResourceFilesMarkedReadOnly = $true
        BackupBytesVerified = $true
        LiveRollbackTested = $false
    }
}

function Test-CandidateConsolePr60Stage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StagePath,
        [Parameter(Mandatory)][pscustomobject]$StageManifest
    )

    $failure = 'CANDIDATE_CONSOLE_PR60_STAGE_INVALID'
    if (-not [IO.Path]::IsPathFullyQualified($StagePath)) { throw $failure }
    $stageRoot = [IO.Path]::GetFullPath($StagePath)
    if (-not (Test-Path -LiteralPath $stageRoot -PathType Container) -or
        ([IO.File]::GetAttributes($stageRoot) -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw $failure
    }

    $expectedEntries = @('inventory.json') + @(
        $StageManifest.resources | ForEach-Object { [string]$_.path }
    )
    $entries = @(Get-ChildItem -LiteralPath $stageRoot -Force)
    if ($entries.Count -ne $expectedEntries.Count -or
        @($entries | Where-Object {
            $_.PSIsContainer -or
            ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0
        }).Count -ne 0 -or
        [string]::Join('|', @($entries.Name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', @($expectedEntries | Sort-Object -CaseSensitive))) {
        throw $failure
    }

    $inventoryPath = Join-Path $stageRoot 'inventory.json'
    $inventoryBytes = [IO.File]::ReadAllBytes($inventoryPath)
    $inventoryHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($inventoryBytes)
    ).ToLowerInvariant()
    if ($inventoryHash -cne [string]$StageManifest.inventorySha256) { throw $failure }
    try {
        $inventory = [Text.Encoding]::UTF8.GetString($inventoryBytes) | ConvertFrom-Json
    } catch {
        throw $failure
    }
    $expectedNames = @($StageManifest.resources | ForEach-Object { [string]$_.path } |
        Sort-Object -CaseSensitive)
    $inventoryRows = @($inventory.resources)
    $inventoryNames = @($inventoryRows | ForEach-Object { [string]$_.path } |
        Sort-Object -CaseSensitive)
    if ($inventory.classification -cne 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE' -or
        $inventoryRows.Count -ne $StageManifest.resources.Count -or
        [string]::Join('|', $inventoryNames) -cne [string]::Join('|', $expectedNames)) {
        throw $failure
    }

    $paths = @{}
    foreach ($expected in $StageManifest.resources) {
        $name = [string]$expected.path
        $rows = @($inventoryRows | Where-Object { [string]$_.path -ceq $name })
        if ($name -notmatch '^[a-z0-9][a-z0-9.-]*$' -or
            $rows.Count -ne 1 -or
            [string]$expected.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]$rows[0].sha256 -cne [string]$expected.sha256) {
            throw $failure
        }
        $filePath = Join-Path $stageRoot $name
        $fileHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($filePath))
        ).ToLowerInvariant()
        if ($fileHash -cne [string]$expected.sha256) { throw $failure }
        $paths[$name] = $filePath
    }
    [pscustomobject]@{
        Inventory = $inventory
        InventorySha256 = $inventoryHash
        Paths = $paths
    }
}

function Test-CandidateConsolePr60PropertyNames {
    param(
        [AllowNull()][object]$Object,
        [Parameter(Mandatory)][string[]]$ExpectedNames
    )
    if ($null -eq $Object) { return $false }
    $actualNames = @($Object.PSObject.Properties.Name | Sort-Object -CaseSensitive)
    $expectedSorted = @($ExpectedNames | Sort-Object -CaseSensitive)
    [string]::Join('|', $actualNames) -ceq [string]::Join('|', $expectedSorted)
}

function Read-CandidateConsolePr60SignedEvidence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$EvidencePath,
        [Parameter(Mandatory)][string]$SignaturePath,
        [Parameter(Mandatory)][string]$TrustedSignerThumbprint,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$Purpose
    )

    $failure = 'CANDIDATE_CONSOLE_PR60_SIGNED_EVIDENCE_INVALID'
    $repository = ConvertTo-BsoRsCanonicalPath -Path $RepositoryRoot
    $paths = @()
    foreach ($path in @($EvidencePath, $SignaturePath)) {
        if (-not [IO.Path]::IsPathFullyQualified($path) -or
            -not (Test-Path -LiteralPath $path -PathType Leaf)) {
            throw $failure
        }
        $fullPath = ConvertTo-BsoRsCanonicalPath -Path $path
        if (Test-BsoRsPathWithinDirectory -Path $fullPath -Directory $repository) {
            throw $failure
        }
        $probe = Get-Item -LiteralPath $fullPath -Force
        while ($null -ne $probe) {
            if (($probe.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw $failure
            }
            $parentPath = [IO.Path]::GetDirectoryName($probe.FullName)
            if ([string]::IsNullOrWhiteSpace($parentPath) -or
                $parentPath -ceq $probe.FullName) { break }
            $probe = Get-Item -LiteralPath $parentPath -Force
        }
        $paths += $fullPath
    }

    $expectedThumbprint = $TrustedSignerThumbprint.Replace(' ', '').ToUpperInvariant()
    if ($expectedThumbprint -cnotmatch '^[0-9A-F]{40}$') { throw $failure }
    try {
        $content = [IO.File]::ReadAllBytes($paths[0])
        $signature = [IO.File]::ReadAllBytes($paths[1])
        $cms = [System.Security.Cryptography.Pkcs.SignedCms]::new(
            [System.Security.Cryptography.Pkcs.ContentInfo]::new($content),
            $true
        )
        $cms.Decode($signature)
        $cms.CheckSignature($true)
        if (-not $cms.Detached -or
            $cms.SignerInfos.Count -ne 1 -or
            $null -eq $cms.SignerInfos[0].Certificate -or
            $cms.SignerInfos[0].Certificate.Thumbprint.ToUpperInvariant() -cne $expectedThumbprint -or
            [Convert]::ToBase64String($cms.Encode()) -cne [Convert]::ToBase64String($signature)) {
            throw $failure
        }
        $document = [Text.UTF8Encoding]::new($false, $true).GetString($content) | ConvertFrom-Json
    } catch {
        throw $failure
    }
    if ([string]$document.purpose -cne $Purpose) { throw $failure }

    [pscustomobject]@{
        Document = $document
        Sha256 = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData($content)
        ).ToLowerInvariant()
        SignerThumbprint = $expectedThumbprint
    }
}

function Assert-CandidateConsolePr60ApplyEligible {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$Manifest,
        [Parameter(Mandatory)][pscustomobject]$Authorization,
        [Parameter(Mandatory)][string]$ProfileSha256,
        [Parameter(Mandatory)][string]$StageInventorySha256,
        [Parameter(Mandatory)][string]$InstalledBaselineSha256,
        [Parameter(Mandatory)][string]$RollbackManifestSha256,
        [Parameter(Mandatory)][string]$TargetEnvironmentName,
        [Parameter(Mandatory)][string]$TargetEnvironmentId,
        [Parameter(Mandatory)][string]$TargetOrganizationUrl,
        [Parameter(Mandatory)][string]$TargetOrganizationId,
        [Parameter(Mandatory)][string]$TargetAppUniqueName,
        [Parameter(Mandatory)][string]$TargetSolutionUniqueName,
        [datetimeoffset]$Now = [datetimeoffset]::UtcNow
    )

    if ($Manifest.status -cne 'READY_FOR_DEPLOYMENT' -or
        $Manifest.deploymentEligible -ne $true -or
        $Manifest.deployment.eligible -ne $true -or
        $Manifest.ownerDeploymentApproval -cne 'APPROVED_IN_DEPLOYMENT_REQUEST' -or
        $Manifest.exclusivePublishingWindow -cne 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE' -or
        $Manifest.rollback.backupCapturedReadOnly -ne $true -or
        $Manifest.rollback.liveRollbackTested -ne $false -or
        $Manifest.rollback.requiresSeparateApprovalAndFreshEtags -ne $true -or
        [string]$Manifest.rollback.backupManifestSha256 -cne $RollbackManifestSha256 -or
        $Authorization.schemaVersion -ne 1 -or
        -not (Test-CandidateConsolePr60PropertyNames -Object $Authorization -ExpectedNames @(
            'schemaVersion', 'purpose', 'sourceProfileSha256', 'stageInventorySha256',
            'installedBaselineSha256', 'rollbackManifestSha256', 'target',
            'authorizedResources', 'approval'
        )) -or
        -not (Test-CandidateConsolePr60PropertyNames -Object $Authorization.target -ExpectedNames @(
            'environmentName', 'environmentId', 'organizationUrl', 'organizationId',
            'appUniqueName', 'solutionUniqueName'
        )) -or
        -not (Test-CandidateConsolePr60PropertyNames -Object $Authorization.approval -ExpectedNames @(
            'deploymentApproved', 'exclusivePublishingWindowConfirmed', 'windowStartUtc',
            'windowEndUtc', 'publisherCoordinationReceiptSha256'
        )) -or
        [string]$Authorization.purpose -cne 'CANDIDATE_CONSOLE_PR60_APPLY_AUTHORIZATION' -or
        [string]$Authorization.sourceProfileSha256 -cne $ProfileSha256 -or
        [string]$Authorization.stageInventorySha256 -cne $StageInventorySha256 -or
        [string]$Authorization.installedBaselineSha256 -cne $InstalledBaselineSha256 -or
        [string]$Authorization.rollbackManifestSha256 -cne $RollbackManifestSha256 -or
        [string]$Authorization.target.environmentName -cne $TargetEnvironmentName -or
        [string]$Authorization.target.environmentId -ine $TargetEnvironmentId -or
        [string]$Authorization.target.organizationUrl.TrimEnd('/') -ine $TargetOrganizationUrl.TrimEnd('/') -or
        [string]$Authorization.target.organizationId -ine $TargetOrganizationId -or
        [string]$Authorization.target.appUniqueName -cne $TargetAppUniqueName -or
        [string]$Authorization.target.solutionUniqueName -cne $TargetSolutionUniqueName -or
        $Authorization.approval.deploymentApproved -ne $true -or
        $Authorization.approval.exclusivePublishingWindowConfirmed -ne $true -or
        [string]$Authorization.approval.publisherCoordinationReceiptSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        @($Authorization.authorizedResources | Sort-Object -CaseSensitive) -join '|' -cne
            'os_/bso/candidate-console.css|os_/bso/candidate-console.html|os_/bso/candidate-console.js') {
        throw 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY'
    }
    $windowStart = [datetimeoffset]::MinValue
    $windowEnd = [datetimeoffset]::MinValue
    $manifestWindowStart = [datetimeoffset]::MinValue
    $manifestWindowEnd = [datetimeoffset]::MinValue
    if (-not [datetimeoffset]::TryParse(
            [string]$Authorization.approval.windowStartUtc,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal,
            [ref]$windowStart
        ) -or
        -not [datetimeoffset]::TryParse(
            [string]$Authorization.approval.windowEndUtc,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal,
            [ref]$windowEnd
        ) -or
        -not [datetimeoffset]::TryParse(
            [string]$Manifest.exclusivePublishingWindowDetails.start,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::RoundtripKind,
            [ref]$manifestWindowStart
        ) -or
        -not [datetimeoffset]::TryParse(
            [string]$Manifest.exclusivePublishingWindowDetails.end,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::RoundtripKind,
            [ref]$manifestWindowEnd
        ) -or
        [string]$Authorization.approval.windowStartUtc -cnotmatch 'Z$' -or
        [string]$Authorization.approval.windowEndUtc -cnotmatch 'Z$' -or
        $windowStart.ToUniversalTime() -ne $manifestWindowStart.ToUniversalTime() -or
        $windowEnd.ToUniversalTime() -ne $manifestWindowEnd.ToUniversalTime() -or
        $windowEnd -le $windowStart -or
        $Now -lt $windowStart -or
        $Now -ge $windowEnd) {
        throw 'CANDIDATE_CONSOLE_PR60_RELEASE_NOT_READY'
    }
}

function Assert-CandidateConsolePr60SourcePins {
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Manifest)

    $sourceProfiles = @{
        'CANDIDATE_CONSOLE_PR60_THREE_RESOURCE_SOURCE' = @{
            Head = '79e32669e73135484a4b0c81bb78d195f6821bd7'
            Inventory = '14f47e81882b5c888ac09dcf84ab1c7634f717ebae7da501e418d7d9bfa9d8d8'
            StageHashes = @{
                'candidate-console-availability.js' = 'a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a'
                'candidate-console-environment.js' = 'bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab'
                'candidate-console-policy.js' = '7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4'
                'candidate-console.css' = '28815d060d8db4037a8751b71ffc21adcd2f9248212e3ba51545860ce695e14b'
                'candidate-console.html' = '63cce58868b7a88809339a5d84b03b5bc7e99d06dfcd854862c8b5e09fa0ca22'
                'candidate-console.js' = '60e8224021eeee1e64b1eda1d8dd3b168c2765a96f203744d1b2cc5d24176ca2'
            }
        }
        'CANDIDATE_CONSOLE_PR60_CANCEL_FIX_V2_THREE_RESOURCE_SOURCE' = @{
            Head = 'e75622c71884de8386ed30add8f5d0ba1f80b8bd'
            Inventory = '91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59'
            StageHashes = @{
                'candidate-console-availability.js' = 'a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a'
                'candidate-console-environment.js' = 'bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab'
                'candidate-console-policy.js' = '7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4'
                'candidate-console.css' = '28815d060d8db4037a8751b71ffc21adcd2f9248212e3ba51545860ce695e14b'
                'candidate-console.html' = '24921d55fdd69a3737d115a9cdbe0ff0f0566807d70fe68728b5ffc7bb61cd08'
                'candidate-console.js' = '01941061f1edecd3e30cee45ed7df09ca9f30cb8b429fd450c0a765354c07f9a'
            }
        }
    }
    $sourceProfile = $sourceProfiles[[string]$Manifest.profile]
    if ($null -eq $sourceProfile -or
        [string]$Manifest.sourceHead -cne $sourceProfile.Head) {
        throw 'CANDIDATE_CONSOLE_PR60_SOURCE_PIN_MISMATCH'
    }
    $expectedStageHashes = $sourceProfile.StageHashes
    $actualStageHashes = @{}
    foreach ($resource in $Manifest.stage.resources) {
        $path = [string]$resource.path
        if (-not $expectedStageHashes.ContainsKey($path) -or
            $actualStageHashes.ContainsKey($path) -or
            [string]$resource.sha256 -cne $expectedStageHashes[$path]) {
            throw 'CANDIDATE_CONSOLE_PR60_SOURCE_PIN_MISMATCH'
        }
        $actualStageHashes[$path] = [string]$resource.sha256
    }
    if ($actualStageHashes.Count -ne $expectedStageHashes.Count -or
        [string]$Manifest.stage.inventorySha256 -cne $sourceProfile.Inventory) {
        throw 'CANDIDATE_CONSOLE_PR60_SOURCE_PIN_MISMATCH'
    }
}

function Test-CandidateConsolePr60InstalledResource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$ApprovedResource,
        [Parameter(Mandatory)][string]$ActualResourceId,
        [Parameter(Mandatory)][pscustomobject]$ActualState,
        [Parameter(Mandatory)][int]$ActualSolutionMembershipCount
    )

    [string]$ApprovedResource.webResourceId -ieq $ActualResourceId -and
        [string]$ApprovedResource.webResourceIdUnique -ieq
            [string]$ActualState.WebResourceIdUnique -and
        [string]$ApprovedResource.currentSha256 -ceq
            [string]$ActualState.CurrentSha256 -and
        [string]$ApprovedResource.publishedSha256 -ceq
            [string]$ActualState.PublishedSha256 -and
        [string]$ApprovedResource.servedSha256 -ceq
            [string]$ActualState.EffectiveSha256 -and
        [string]$ApprovedResource.currentVersionNumber -ceq
            [string]$ActualState.CurrentVersionNumber -and
        [string]$ApprovedResource.publishedVersionNumber -ceq
            [string]$ActualState.PublishedVersionNumber -and
        [int]$ApprovedResource.currentComponentState -eq
            [int]$ActualState.CurrentComponentState -and
        [int]$ApprovedResource.publishedComponentState -eq
            [int]$ActualState.PublishedComponentState -and
        [int]$ApprovedResource.solutionMembershipCount -eq
            $ActualSolutionMembershipCount
}

function Get-CandidateConsolePr60ReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$StagePath,
        [Parameter(Mandatory)][hashtable]$ResourceIdentities,
        [Parameter(Mandatory)][string]$TargetEnvironmentName,
        [Parameter(Mandatory)][string]$TargetAppUniqueName,
        [Parameter(Mandatory)][string]$TargetSolutionUniqueName,
        [Parameter(Mandatory)][string]$TargetEnvironmentId,
        [Parameter(Mandatory)][string]$TargetOrganizationUrl,
        [Parameter(Mandatory)][string]$TargetOrganizationId,
        [Parameter(Mandatory)][string]$InstalledBaselinePath,
        [Parameter(Mandatory)][string]$InstalledBaselineSignaturePath,
        [Parameter(Mandatory)][string]$TrustedSignerThumbprint
    )

    $failure = 'CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE_INVALID'
    $expectedPaths = @(
        Join-Path $RepositoryRoot 'docs\CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json'
        Join-Path $RepositoryRoot 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
    )
    $manifestMatches = @($expectedPaths | Where-Object {
        Test-BsoRsCanonicalPathEqual -FirstPath $ManifestPath -SecondPath $_
    })
    if ($manifestMatches.Count -ne 1) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED'
    }
    $fullManifestPath = ConvertTo-BsoRsCanonicalPath -Path $ManifestPath
    $fullRoot = ConvertTo-BsoRsCanonicalPath -Path $RepositoryRoot
    $fullStage = ConvertTo-BsoRsCanonicalPath -Path $StagePath
    if (-not [IO.Path]::IsPathFullyQualified($StagePath) -or
        (Test-BsoRsPathWithinDirectory -Path $StagePath -Directory $RepositoryRoot)) {
        throw 'CANDIDATE_CONSOLE_PR60_STAGE_PATH_UNSAFE'
    }
    $manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
    $manifestBytes = [IO.File]::ReadAllBytes($ManifestPath)
    $profileHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($manifestBytes)
    ).ToLowerInvariant()
    $baselinePath = Join-Path $RepositoryRoot (
        'docs\' + [string]$manifest.baseline.manifest
    )
    if (-not (Test-Path -LiteralPath $baselinePath -PathType Leaf)) { throw $failure }
    $baselineHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($baselinePath))
    ).ToLowerInvariant()
    $baseline = Get-Content -LiteralPath $baselinePath -Raw | ConvertFrom-Json
    $expectedNames = @(
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.js'
    )
    $resourceNames = @($manifest.resources | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    $baselineRows = @($manifest.baseline.resources)
    $baselineNames = @($baselineRows | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    $historicalRows = @($baseline.publication.resources)
    $historicalNames = @($historicalRows | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    $sourceContract = switch ([string]$manifest.profile) {
        'CANDIDATE_CONSOLE_PR60_THREE_RESOURCE_SOURCE' {
            [pscustomobject]@{
                Path = [IO.Path]::GetFullPath((Join-Path $RepositoryRoot `
                    'docs\CANDIDATE_CONSOLE_PR60_RELEASE_PROFILE.json'))
                Head = '79e32669e73135484a4b0c81bb78d195f6821bd7'
            }
        }
        'CANDIDATE_CONSOLE_PR60_CANCEL_FIX_V2_THREE_RESOURCE_SOURCE' {
            [pscustomobject]@{
                Path = [IO.Path]::GetFullPath((Join-Path $RepositoryRoot `
                    'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'))
                Head = 'e75622c71884de8386ed30add8f5d0ba1f80b8bd'
            }
        }
        default { $null }
    }
    if ($manifest.manifestVersion -ne 1 -or
        $null -eq $sourceContract -or
        -not (Test-BsoRsCanonicalPathEqual `
            -FirstPath $fullManifestPath -SecondPath $sourceContract.Path) -or
        $manifest.scope -cne 'PR60_CANDIDATE_CONSOLE_MANUAL_SCHEDULING_UI_ONLY' -or
        $manifest.sourceHead -cne $sourceContract.Head -or
        $manifest.status -cnotin @('SOURCE_PINNED_BLOCKED', 'READY_FOR_DEPLOYMENT') -or
        $manifest.deploymentEligible -ne ($manifest.status -ceq 'READY_FOR_DEPLOYMENT') -or
        $manifest.environmentName -cne 'VN LMV IT' -or
        $manifest.appUniqueName -cne 'srapp' -or
        $manifest.solutionUniqueName -cne 'os_sr_bso_rs_support' -or
        $TargetEnvironmentName -cne $manifest.environmentName -or
        $TargetAppUniqueName -cne $manifest.appUniqueName -or
        $TargetSolutionUniqueName -cne $manifest.solutionUniqueName -or
        $manifest.deploymentHelperCompatibility -cne 'SUPPORTED_CANDIDATE_CONSOLE_PR60_PROFILE' -or
        [string]$manifest.baseline.manifest -cne 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json' -or
        $baselineHash -cne [string]$manifest.baseline.manifestSha256 -or
        $baseline.status -cne 'PUBLISHED' -or
        $baseline.deployment.eligible -ne $false -or
        $baseline.publication.currentPublishedServedHashesMatch -ne $true -or
        [string]::Join('|', $resourceNames) -cne [string]::Join('|', $expectedNames) -or
        [string]::Join('|', $baselineNames) -cne [string]::Join('|', $expectedNames) -or
        [string]::Join('|', $historicalNames) -cne [string]::Join('|', $expectedNames) -or
        $manifest.stage.classification -cne 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE' -or
        $manifest.stage.importable -ne $false -or
        $manifest.stageGeneratorPath -cne 'scripts/New-BsoRsCandidateConsoleOfflineStage.ps1' -or
        $manifest.stageGeneratorSha256 -cne 'cc6044cc6b89e456ec248d17c842fee901936c2b0bfb59cd23d2bd0298ab99da' -or
        $manifest.runtimeGates.isOperational -ne $false -or
        $manifest.runtimeGates.stage2Enabled -ne $false -or
        $manifest.runtimeGates.terminalDispatchEnabled -ne $false -or
        $manifest.runtimeGates.bookingApiRegistered -ne $false -or
        $manifest.runtimeGates.bookingKeysActive -ne $false -or
        $manifest.runtimeGates.bookingFlowActive -ne $false -or
        $manifest.uiContract.confirmBookingEnabled -ne $false -or
        $manifest.uiContract.onlineScheduleWritesEnabled -ne $false -or
        $manifest.uiContract.availabilityProviderCallsEnabled -ne $false -or
        $manifest.uiContract.manualSchedulingPreserved -ne $true -or
        $manifest.deployment.resourceCount -ne 3 -or
        [string]::Join('|', @($manifest.deployment.allowedResources | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $expectedNames) -or
        $manifest.deployment.publishAllXml -ne 0 -or
        $manifest.deployment.siteMapChanges -ne 0 -or
        $manifest.deployment.automaticRetries -ne 0 -or
        $manifest.deployment.candidateOrScheduleWrites -ne 0 -or
        $manifest.deployment.providerCalls -ne 0 -or
        $manifest.deployment.invitations -ne 0) {
        throw $failure
    }

    Assert-CandidateConsolePr60SourcePins -Manifest $manifest
    $stage = Test-CandidateConsolePr60Stage -StagePath $fullStage `
        -StageManifest $manifest.stage
    $signedBaseline = Read-CandidateConsolePr60SignedEvidence `
        -EvidencePath $InstalledBaselinePath `
        -SignaturePath $InstalledBaselineSignaturePath `
        -TrustedSignerThumbprint $TrustedSignerThumbprint `
        -RepositoryRoot $fullRoot `
        -Purpose 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
    $installedBaseline = $signedBaseline.Document
    $expectedTarget = [ordered]@{
        environmentName = $TargetEnvironmentName
        environmentId = $TargetEnvironmentId
        organizationUrl = $TargetOrganizationUrl.TrimEnd('/')
        organizationId = $TargetOrganizationId
        appUniqueName = $TargetAppUniqueName
        solutionUniqueName = $TargetSolutionUniqueName
    }
    $installedBaselineSchemaVersion = [int]$installedBaseline.schemaVersion
    if ($installedBaselineSchemaVersion -notin @(1, 2) -or
        -not (Test-CandidateConsolePr60PropertyNames -Object $installedBaseline -ExpectedNames @(
            'schemaVersion', 'purpose', 'sourceProfileSha256', 'stageInventorySha256',
            'cacheSemantics', 'target', 'resources'
        )) -or
        -not (Test-CandidateConsolePr60PropertyNames -Object $installedBaseline.target -ExpectedNames @(
            'environmentName', 'environmentId', 'organizationUrl', 'organizationId',
            'appUniqueName', 'solutionUniqueName'
        )) -or
        [string]$installedBaseline.sourceProfileSha256 -cne $profileHash -or
        [string]$installedBaseline.stageInventorySha256 -cne
            [string]$stage.InventorySha256 -or
        [string]$installedBaseline.cacheSemantics -cne
            'QUERY_STRING_IS_CACHE_BUSTER_RESOURCE_NAME_IS_AUTHORITATIVE' -or
        $installedBaseline.target.environmentName -cne $expectedTarget.environmentName -or
        $installedBaseline.target.environmentId -ine $expectedTarget.environmentId -or
        [string]$installedBaseline.target.organizationUrl.TrimEnd('/') -ine
            $expectedTarget.organizationUrl -or
        $installedBaseline.target.organizationId -ine $expectedTarget.organizationId -or
        $installedBaseline.target.appUniqueName -cne $expectedTarget.appUniqueName -or
        $installedBaseline.target.solutionUniqueName -cne $expectedTarget.solutionUniqueName) {
        throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
    }
    $installedRows = @($installedBaseline.resources)
    $installedNames = @($installedRows | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    $expectedInstalledNames = @(
        'os_/bso/candidate-console-availability.js',
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.js'
    )
    if ($installedRows.Count -ne $expectedInstalledNames.Count -or
        [string]::Join('|', $installedNames) -cne
            [string]::Join('|', $expectedInstalledNames)) {
        throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
    }
    $installedMap = @{}
    foreach ($row in $installedRows) {
        $name = [string]$row.name
        $rowProperties = @(
            'name', 'webResourceId', 'webResourceIdUnique', 'currentSha256',
            'publishedSha256', 'servedSha256', 'currentVersionNumber',
            'publishedVersionNumber', 'currentComponentState',
            'publishedComponentState', 'solutionMembershipCount'
        )
        if ($installedBaselineSchemaVersion -eq 2) {
            $rowProperties += @(
                'currentRowETagPresent', 'publishedRowETagPresent',
                'servedHttpETagPresent', 'servedHttpETagStatus', 'servedHttpETag'
            )
        }
        if ($name -ceq 'os_/bso/candidate-console-environment.js') {
            $rowProperties += 'configuration'
        }
        if (-not (Test-CandidateConsolePr60PropertyNames `
                -Object $row -ExpectedNames $rowProperties)) {
            throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
        }
        $hashes = @(
            [string]$row.currentSha256,
            [string]$row.publishedSha256,
            [string]$row.servedSha256
        )
        if ($hashes | Where-Object { $_ -cnotmatch '^[0-9a-f]{64}$' } |
            Select-Object -First 1) {
            throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
        }
        foreach ($identityName in @('webResourceId', 'webResourceIdUnique')) {
            if ([string]$row.$identityName -notmatch
                '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
                throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
            }
        }
        if ($hashes[0] -cne $hashes[1] -or $hashes[1] -cne $hashes[2] -or
            [int]$row.currentComponentState -ne 0 -or
            [int]$row.publishedComponentState -ne 0 -or
            [int]$row.solutionMembershipCount -ne 1 -or
            [string]::IsNullOrWhiteSpace([string]$row.currentVersionNumber) -or
            [string]::IsNullOrWhiteSpace([string]$row.publishedVersionNumber) -or
            [string]$row.currentVersionNumber -cne [string]$row.publishedVersionNumber) {
            throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
        }
        if ($installedBaselineSchemaVersion -eq 2) {
            $servedETagPresent = $row.servedHttpETagPresent
            $expectedServedETagStatus = if ($servedETagPresent -eq $true) {
                'AVAILABLE'
            } else {
                'UNAVAILABLE'
            }
            if ($row.currentRowETagPresent -isnot [bool] -or
                -not $row.currentRowETagPresent -or
                $row.publishedRowETagPresent -isnot [bool] -or
                -not $row.publishedRowETagPresent -or
                $servedETagPresent -isnot [bool] -or
                [string]$row.servedHttpETagStatus -cne $expectedServedETagStatus -or
                ($servedETagPresent -and
                    [string]::IsNullOrWhiteSpace([string]$row.servedHttpETag)) -or
                (-not $servedETagPresent -and $null -ne $row.servedHttpETag)) {
                throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
            }
        }
        if ($name -ceq 'os_/bso/candidate-console-environment.js') {
            try {
                Assert-BsoRsCandidateConsoleConfiguration `
                    -Configuration $row.configuration `
                    -ExpectedEnvironmentId ([string]$expectedTarget.environmentId) `
                    -ExpectedOrganizationId ([string]$expectedTarget.organizationId) `
                    -ExpectedOrganizationUrl ([string]$expectedTarget.organizationUrl) |
                    Out-Null
            } catch {
                throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
            }
        }
        $installedMap[$name] = $row
    }
    $resourceMap = @{}
    foreach ($resource in $manifest.resources) {
        $identity = $ResourceIdentities[[string]$resource.name]
        $historical = @($historicalRows | Where-Object { $_.name -ceq $resource.name })
        $baselinePin = @($baselineRows | Where-Object { $_.name -ceq $resource.name })
        $stageName = [string]$resource.stagePath
        $stageRows = @($manifest.stage.resources | Where-Object {
            [string]$_.path -ceq $stageName
        })
        if ($historical.Count -ne 1 -or $baselinePin.Count -ne 1 -or
            $null -eq $identity -or
            [string]$identity.WebResourceId -notmatch '^[0-9a-fA-F-]{36}$' -or
            [string]$identity.WebResourceIdUnique -notmatch '^[0-9a-fA-F-]{36}$' -or
            [string]$resource.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]$resource.previousSha256 -cne [string]$historical[0].sha256 -or
            [string]$baselinePin[0].sha256 -cne [string]$historical[0].sha256 -or
            [string]$baselinePin[0].currentSha256 -cne [string]$historical[0].sha256 -or
            [string]$baselinePin[0].publishedSha256 -cne [string]$historical[0].sha256 -or
            [string]$baselinePin[0].servedSha256 -cne [string]$historical[0].sha256 -or
            [string]$resource.previousSha256 -cne [string]$baselinePin[0].sha256 -or
            [string]$baselinePin[0].publishedVersion -cne [string]$historical[0].version -or
            $stageName -cne [string]$resource.name.Split('/')[-1] -or
            $stageRows.Count -ne 1 -or
            [string]$resource.sha256 -cne [string]$stageRows[0].sha256) {
            throw $failure
        }
        $installedPin = $installedMap[[string]$resource.name]
        if ($null -eq $installedPin -or
            [string]$installedPin.webResourceId -ine [string]$identity.WebResourceId -or
            [string]$installedPin.webResourceIdUnique -ine [string]$identity.WebResourceIdUnique -or
            [string]$installedPin.currentSha256 -cne [string]$historical[0].sha256 -or
            [string]$installedPin.publishedSha256 -cne [string]$historical[0].sha256 -or
            [string]$installedPin.servedSha256 -cne [string]$historical[0].sha256 -or
            [string]$installedPin.publishedVersionNumber -cne [string]$historical[0].version) {
            throw 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE_MISMATCH'
        }
        $resourceMap[[string]$resource.name] = [pscustomobject]@{
            Name = [string]$resource.name
            Sha256 = [string]$resource.sha256
            PreviousSha256 = [string]$resource.previousSha256
            Path = [string]$stage.Paths[$stageName]
        }
    }

    $dependencyMap = @{}
    foreach ($dependency in $manifest.dependencies) {
        $name = [string]$dependency.name
        $stageName = [string]$dependency.stagePath
        $rows = @($manifest.stage.resources | Where-Object { [string]$_.path -ceq $stageName })
        if ($name -notin @(
                'os_/bso/candidate-console-environment.js',
                'os_/bso/candidate-console-policy.js',
                'os_/bso/candidate-console-availability.js'
            ) -or $rows.Count -ne 1 -or
            [string]$dependency.sha256 -cne [string]$rows[0].sha256 -or
            $dependency.writeTarget -ne $false -or
            $dependencyMap.ContainsKey($name) -or
            $manifest.stage.classification -cne 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE') {
            throw $failure
        }
        $dependencyMap[$name] = [pscustomobject]@{
            Name = $name
            Sha256 = [string]$installedMap[$name].currentSha256
            StageSha256 = [string]$dependency.sha256
            Path = [string]$stage.Paths[$stageName]
        }
    }
    if ($dependencyMap.Count -ne 3 -or
        [string]::Join('|', @($dependencyMap.Keys | Sort-Object -CaseSensitive)) -cne
            'os_/bso/candidate-console-availability.js|os_/bso/candidate-console-environment.js|os_/bso/candidate-console-policy.js') {
        throw $failure
    }

    $htmlPath = [string]$resourceMap['os_/bso/candidate-console.html'].Path
    $html = [IO.File]::ReadAllText($htmlPath)
    $bindings = @(
        @{ Pattern = 'candidate-console\.css\?v=([0-9a-f]{12})'; Hash = $resourceMap['os_/bso/candidate-console.css'].Sha256 }
        @{ Pattern = 'candidate-console\.js\?v=([0-9a-f]{12})'; Hash = $resourceMap['os_/bso/candidate-console.js'].Sha256 }
        @{ Pattern = 'candidate-console-environment\.js\?v=([0-9a-f]{12})'; Hash = $dependencyMap['os_/bso/candidate-console-environment.js'].StageSha256 }
        @{ Pattern = 'candidate-console-policy\.js\?v=([0-9a-f]{12})'; Hash = $dependencyMap['os_/bso/candidate-console-policy.js'].StageSha256 }
    )
    foreach ($binding in $bindings) {
        $matches = [regex]::Matches($html, $binding.Pattern)
        if ($matches.Count -ne 1 -or
            [string]$matches[0].Groups[1].Value -cne $binding.Hash.Substring(0, 12)) {
            throw 'CANDIDATE_CONSOLE_PR60_CACHE_BINDING_INVALID'
        }
    }
    $scriptText = [IO.File]::ReadAllText([string]$resourceMap['os_/bso/candidate-console.js'].Path)
    if (-not $scriptText.Contains('availabilityRequestEnabled: false, manualSchedulingOperational: false') -or
        -not $scriptText.Contains('"RecordManualRound1Schedule"') -or
        -not $scriptText.Contains('Manual Scheduling does not request availability.') -or
        -not $scriptText.Contains('External booking is disabled; use the existing manual workflow if needed.')) {
        throw 'CANDIDATE_CONSOLE_PR60_RUNTIME_GATE_SIGNATURE_INVALID'
    }
    [pscustomobject]@{
        Manifest = $manifest
        Resources = $resourceMap
        Dependencies = $dependencyMap
        Baseline = $manifest.baseline
        StageInventorySha256 = $stage.InventorySha256
        ProfileSha256 = $profileHash
        InstalledBaseline = $installedBaseline
        InstalledBaselineSha256 = $signedBaseline.Sha256
    }
}

function Assert-CandidateConsolePr60TargetBoundHtmlArtifact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$SourceHtmlPath,
        [Parameter(Mandatory)][string]$ProfileSha256,
        [Parameter(Mandatory)][string]$StageInventorySha256,
        [Parameter(Mandatory)][object]$InstalledBaseline,
        [Parameter(Mandatory)][System.Collections.IDictionary]$ResourcePins,
        [Parameter(Mandatory)][string]$TargetEnvironmentName,
        [Parameter(Mandatory)][string]$TargetEnvironmentId,
        [Parameter(Mandatory)][string]$TargetOrganizationUrl,
        [Parameter(Mandatory)][string]$TargetOrganizationId,
        [Parameter(Mandatory)][string]$TargetAppUniqueName,
        [Parameter(Mandatory)][string]$TargetAppId,
        [Parameter(Mandatory)][string]$TargetSolutionUniqueName
    )

    $failure = 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_INVALID'
    $repository = ConvertTo-BsoRsCanonicalPath -Path $RepositoryRoot
    $manifestFullPath = ConvertTo-BsoRsCanonicalPath -Path $ManifestPath
    if (-not [IO.Path]::IsPathFullyQualified($ManifestPath) -or
        (Test-BsoRsPathWithinDirectory -Path $manifestFullPath -Directory $repository) -or
        -not (Test-Path -LiteralPath $manifestFullPath -PathType Leaf) -or
        ([IO.File]::GetAttributes($manifestFullPath) -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_PATH_INVALID'
    }
    $manifestParent = [IO.Path]::GetDirectoryName($manifestFullPath)
    $pathProbe = [IO.DirectoryInfo]::new($manifestParent)
    while ($null -ne $pathProbe) {
        if ($pathProbe.Exists -and
            ($pathProbe.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_PATH_INVALID'
        }
        $pathProbe = $pathProbe.Parent
    }
    $htmlPath = Join-Path $manifestParent 'candidate-console.html'
    if (-not (Test-Path -LiteralPath $htmlPath -PathType Leaf) -or
        ([IO.File]::GetAttributes($htmlPath) -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_PATH_INVALID'
    }

    try {
        $manifestBytes = [IO.File]::ReadAllBytes($manifestFullPath)
        $manifest = [Text.UTF8Encoding]::new($false, $true).GetString($manifestBytes) | ConvertFrom-Json
    } catch {
        throw $failure
    }
    if (-not (Test-CandidateConsolePr60PropertyNames -Object $manifest -ExpectedNames @(
            'schemaVersion', 'purpose', 'classification', 'deploymentEligible',
                'applyAuthorized', 'generatedAtUtc', 'source', 'target',
            'html', 'dependencyCacheBindings', 'preservedSourceCacheBindings',
            'transformation', 'writeAllowlist'
        ))) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_SCHEMA_FIELDS_INVALID'
    }
    if ($manifest.schemaVersion -isnot [long] -or $manifest.schemaVersion -ne 1) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_VERSION_INVALID'
    }
    if ([string]$manifest.purpose -cne 'CANDIDATE_CONSOLE_PR60_TARGET_BOUND_HTML_ARTIFACT' -or
        [string]$manifest.classification -cne 'UNSIGNED_REVIEW_ONLY_NOT_DEPLOYMENT_ELIGIBLE') {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_PURPOSE_INVALID'
    }
    if ($manifest.deploymentEligible -isnot [bool] -or $manifest.deploymentEligible -or
        $manifest.applyAuthorized -isnot [bool] -or $manifest.applyAuthorized) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_ELIGIBILITY_INVALID'
    }
    if ([string]$manifest.transformation -cne
        'ONLY_ENVIRONMENT_AND_POLICY_CACHE_TOKENS_REPLACED') {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TRANSFORMATION_INVALID'
    }
    $generatedAt = [DateTimeOffset]::MinValue
    if (-not [DateTimeOffset]::TryParse(
            [string]$manifest.generatedAtUtc,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal,
            [ref]$generatedAt
        ) -or $generatedAt.Offset -ne [TimeSpan]::Zero) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TIMESTAMP_INVALID'
    }
    if (-not (Test-CandidateConsolePr60PropertyNames -Object $manifest.source -ExpectedNames @(
            'profileSha256', 'stageInventorySha256', 'htmlSha256'
        ))) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_SOURCE_INVALID'
    }
    if (-not (Test-CandidateConsolePr60PropertyNames -Object $manifest.target -ExpectedNames @(
            'environmentName', 'environmentId', 'organizationUrl', 'organizationId',
            'appUniqueName', 'appId', 'solutionUniqueName'
        ))) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TARGET_INVALID'
    }
    if (-not (Test-CandidateConsolePr60PropertyNames -Object $manifest.html -ExpectedNames @(
            'fileName', 'sha256'
        ))) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_HTML_INVALID'
    }

    $target = $manifest.target
    $baselineTarget = $InstalledBaseline.target
    if ([string]$target.environmentName -cne $TargetEnvironmentName -or
        [string]$target.environmentId -ine $TargetEnvironmentId -or
        [string]$target.organizationUrl.TrimEnd('/') -ine $TargetOrganizationUrl.TrimEnd('/') -or
        [string]$target.organizationId -ine $TargetOrganizationId -or
        [string]$target.appUniqueName -cne $TargetAppUniqueName -or
        [string]$target.appId -ine $TargetAppId -or
        [string]$target.solutionUniqueName -cne $TargetSolutionUniqueName -or
        [string]$baselineTarget.environmentName -cne $TargetEnvironmentName -or
        [string]$baselineTarget.environmentId -ine $TargetEnvironmentId -or
        [string]$baselineTarget.organizationUrl.TrimEnd('/') -ine $TargetOrganizationUrl.TrimEnd('/') -or
        [string]$baselineTarget.organizationId -ine $TargetOrganizationId -or
        [string]$baselineTarget.appUniqueName -cne $TargetAppUniqueName -or
        [string]$baselineTarget.solutionUniqueName -cne $TargetSolutionUniqueName) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TARGET_MISMATCH'
    }

    $expectedWriteNames = @(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    ) | Sort-Object -CaseSensitive
    $writeNames = @($manifest.writeAllowlist | ForEach-Object { [string]$_ } |
        Sort-Object -CaseSensitive)
    if ($writeNames.Count -ne 3 -or
        [string]::Join('|', $writeNames) -cne [string]::Join('|', $expectedWriteNames) -or
        [string]$manifest.html.fileName -cne 'candidate-console.html' -or
        [string]$manifest.source.profileSha256 -cne $ProfileSha256 -or
        [string]$manifest.source.stageInventorySha256 -cne $StageInventorySha256 -or
        [string]$manifest.source.htmlSha256 -cne [string]$ResourcePins['os_/bso/candidate-console.html'].Sha256) {
        throw $failure
    }

    $dependencyNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    ) | Sort-Object -CaseSensitive
    $dependencyRows = @($manifest.dependencyCacheBindings)
    $actualDependencyNames = @($dependencyRows | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    if ($dependencyRows.Count -ne 2 -or
        [string]::Join('|', $actualDependencyNames) -cne [string]::Join('|', $dependencyNames)) {
        throw $failure
    }
    $installedRows = @{}
    foreach ($row in $InstalledBaseline.resources) {
        $name = [string]$row.name
        if ($installedRows.ContainsKey($name)) { throw $failure }
        $installedRows[$name] = $row
    }
    foreach ($dependency in $dependencyRows) {
        if (-not (Test-CandidateConsolePr60PropertyNames -Object $dependency -ExpectedNames @(
                'name', 'currentSha256', 'publishedSha256', 'servedSha256',
                'sourceCacheToken', 'targetCacheToken'
            ))) {
            throw $failure
        }
        $name = [string]$dependency.name
        $installed = $installedRows[$name]
        $digest = [string]$dependency.servedSha256
        if ($null -eq $installed -or $digest -cnotmatch '^[0-9a-f]{64}$' -or
            [string]$dependency.currentSha256 -cne $digest -or
            [string]$dependency.publishedSha256 -cne $digest -or
            [string]$installed.currentSha256 -cne $digest -or
            [string]$installed.publishedSha256 -cne $digest -or
            [string]$installed.servedSha256 -cne $digest -or
            [string]$dependency.targetCacheToken -cne $digest.Substring(0, 12)) {
            throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_DEPENDENCY_MISMATCH'
        }
    }

    if (-not (Test-CandidateConsolePr60PropertyNames `
            -Object $manifest.preservedSourceCacheBindings -ExpectedNames @(
                'candidate-console.css', 'candidate-console.js'
            ))) {
        throw $failure
    }
    $sourceBytes = [IO.File]::ReadAllBytes($SourceHtmlPath)
    $sourceHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($sourceBytes)
    ).ToLowerInvariant()
    if ($sourceHash -cne [string]$manifest.source.htmlSha256) { throw $failure }
    $sourceText = [Text.UTF8Encoding]::new($false, $true).GetString($sourceBytes)
    $artifactBytes = [IO.File]::ReadAllBytes($htmlPath)
    $artifactHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($artifactBytes)
    ).ToLowerInvariant()
    if ($artifactHash -cne [string]$manifest.html.sha256) { throw $failure }
    $artifactText = [Text.UTF8Encoding]::new($false, $true).GetString($artifactBytes)
    $expectedText = $sourceText
    foreach ($dependency in $dependencyRows) {
        $asset = ([string]$dependency.name).Split('/')[-1]
        if ([string]$dependency.sourceCacheToken -cnotmatch '^[0-9a-f]{12}$' -or
            [string]$dependency.targetCacheToken -cnotmatch '^[0-9a-f]{12}$') {
            throw $failure
        }
        $sourceReference = "$asset`?v=$([string]$dependency.sourceCacheToken)"
        $targetReference = "$asset`?v=$([string]$dependency.targetCacheToken)"
        if ([regex]::Matches($expectedText, [regex]::Escape($sourceReference)).Count -ne 1) {
            throw $failure
        }
        $expectedText = $expectedText.Replace($sourceReference, $targetReference)
    }
    $expectedBytes = [Text.UTF8Encoding]::new($false, $true).GetBytes($expectedText)
    if ([Convert]::ToBase64String($expectedBytes) -cne
        [Convert]::ToBase64String($artifactBytes)) {
        throw 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TRANSFORMATION_MISMATCH'
    }
    foreach ($asset in @('candidate-console.css', 'candidate-console.js')) {
        $pin = $ResourcePins["os_/bso/$asset"]
        $token = [string]$manifest.preservedSourceCacheBindings.$asset
        $expectedToken = ([string]$pin.Sha256).Substring(0, 12)
        if ($token -cne $expectedToken -or
            [regex]::Matches(
                $artifactText,
                "(?i)(?:src|href)=`"$([regex]::Escape($asset))\?v=$token`""
            ).Count -ne 1) {
            throw "CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_CACHE_BINDING_INVALID:$asset"
        }
    }

    [pscustomobject]@{
        Manifest = $manifest
        ManifestPath = $manifestFullPath
        HtmlPath = $htmlPath
        HtmlSha256 = $artifactHash
    }
}

Export-ModuleMember -Function @(
    'Get-CandidateConsolePhase22CReleasePlan',
    'Get-CandidateConsolePolishReleasePlan',
    'Test-CandidateConsoleReleaseState',
    'New-CandidateConsoleReleasePublishXml',
    'New-CandidateConsoleRecoveryBackupPackage',
    'Test-CandidateConsolePr60Stage',
    'Read-CandidateConsolePr60SignedEvidence',
    'Test-CandidateConsolePr60InstalledResource',
    'Get-CandidateConsolePr60ReleasePlan',
    'Assert-CandidateConsolePr60TargetBoundHtmlArtifact',
    'Assert-CandidateConsolePr60ApplyEligible',
    'Assert-CandidateConsolePr60SourcePins'
)
