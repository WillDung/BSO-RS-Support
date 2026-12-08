Set-StrictMode -Version Latest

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
    if ([IO.Path]::GetFullPath($ManifestPath) -cne [IO.Path]::GetFullPath($expectedPath)) {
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
    if ([IO.Path]::GetFullPath($ancestorPath) -cne [IO.Path]::GetFullPath($Phase22BManifestPath)) {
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
    if ([IO.Path]::GetFullPath($ManifestPath) -cne [IO.Path]::GetFullPath($expectedPath)) {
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
    $fullOutputPath = [IO.Path]::GetFullPath($OutputDirectoryPath)
    $fullRepositoryRoot = [IO.Path]::GetFullPath($RepositoryRoot).TrimEnd('\') + '\'
    if ($fullOutputPath.StartsWith($fullRepositoryRoot, [StringComparison]::OrdinalIgnoreCase) -or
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

function Get-CandidateConsoleMinutePreciseReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ManifestPath,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][hashtable]$ResourceIdentities,
        [Parameter(Mandatory)][hashtable]$SourcePaths,
        [switch]$Scheduling24Release,
        [switch]$Scheduling24UiOnlyCompatibility
    )

    if ($Scheduling24UiOnlyCompatibility -and -not $Scheduling24Release) {
        throw 'CANDIDATE_CONSOLE_SCHEDULING_2_4_COMPATIBILITY_MODE_INVALID'
    }

    $expectedManifestName = if ($Scheduling24Release) {
        'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json'
    } else {
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
    }
    $expectedPath = Join-Path $RepositoryRoot "docs\$expectedManifestName"
    if ([IO.Path]::GetFullPath($ManifestPath) -cne [IO.Path]::GetFullPath($expectedPath)) {
        throw 'CANDIDATE_CONSOLE_RELEASE_MANIFEST_FORMAT_UNSUPPORTED'
    }

    $manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
    $expectedScope = if ($Scheduling24Release) {
        'P0_FINAL_SCHEDULING_DEMO_UI_ONLY'
    } else {
        'P0_MINUTE_PRECISE_SCHEDULING_UI_ONLY'
    }
    $expectedSourceManifest = if ($Scheduling24Release) {
        'CANDIDATE_CONSOLE_SCHEDULING_2_4_LOCAL_MANIFEST.json'
    } else {
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_LOCAL_MANIFEST.json'
    }
    $expectedAncestorManifest = if ($Scheduling24Release) {
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
    } else {
        'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'
    }
    $expectedCompatibility = if ($Scheduling24Release) {
        'SUPPORTED_SCHEDULING_2_4_MANIFEST'
    } else {
        'SUPPORTED_MINUTE_PRECISE_SCHEDULING_MANIFEST'
    }
    if ($manifest.manifestVersion -ne 1 -or
        $manifest.scope -cne $expectedScope -or
        $manifest.status -cnotin @(
            'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED',
            'READY_FOR_DEPLOYMENT',
            'PUBLISHED'
        ) -or
        $manifest.environmentName -cne 'VN LMV IT' -or
        $manifest.appUniqueName -cne 'srapp' -or
        $manifest.solutionUniqueName -cne 'os_sr_bso_rs_support' -or
        $manifest.deploymentHelperCompatibility -cne $expectedCompatibility -or
        $manifest.sourceManifest -cne $expectedSourceManifest -or
        $manifest.ancestorManifest -cne $expectedAncestorManifest -or
        $manifest.exclusivePublishingWindow -cnotin @(
            'NOT_CONFIRMED_FOR_THIS_RELEASE',
            'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
        )) {
        throw 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST_INVALID'
    }

    $sourceManifest = Get-Content -LiteralPath (
        Join-Path $RepositoryRoot "docs\$($manifest.sourceManifest)"
    ) -Raw | ConvertFrom-Json
    $ancestor = Get-Content -LiteralPath (
        Join-Path $RepositoryRoot "docs\$($manifest.ancestorManifest)"
    ) -Raw | ConvertFrom-Json
    $ancestorSource = Get-Content -LiteralPath (
        Join-Path $RepositoryRoot "docs\$($ancestor.sourceManifest)"
    ) -Raw | ConvertFrom-Json
    $expectedNames = @($script:CandidateConsoleReleaseNames | Sort-Object -CaseSensitive)
    $expectedSourceScope = if ($Scheduling24Release) {
        'P0_FINAL_SCHEDULING_DEMO_UI_LOCAL_ONLY'
    } else {
        'P0_MINUTE_PRECISE_SCHEDULING_UI_LOCAL_ONLY'
    }
    $expectedAncestorScope = if ($Scheduling24Release) {
        'P0_MINUTE_PRECISE_SCHEDULING_UI_ONLY'
    } else {
        'PHASE_2_2C_UI_POLISH_ONLY'
    }
    $expectedAncestorSourceManifest = if ($Scheduling24Release) {
        'CANDIDATE_CONSOLE_MINUTE_PRECISE_LOCAL_MANIFEST.json'
    } else {
        'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json'
    }
    $ancestorPublishedEvidenceValid = if ($Scheduling24Release) {
        $ancestor.publication.result -ceq 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PUBLISHED' -and
        $ancestor.publication.publishedReadback -ceq 'CURRENT_PUBLISHED_SERVED_GET_RECONCILED' -and
        $ancestor.publication.publishXmlScope -ceq '3 exact web resources' -and
        $ancestor.publication.publishAllXml -eq 0
    } else {
        $ancestor.publication.result -ceq 'PUBLISHED_AND_INDEPENDENTLY_VERIFIED' -and
        $ancestor.publication.exactThreeResourceScope -eq $true -and
        $ancestor.publication.currentPublishedServedHashesMatch -eq $true
    }
    $ancestorSourceDeploymentEligible = if ($Scheduling24Release) {
        $ancestorSource.deploymentEligible
    } else {
        $ancestorSource.deployment.eligible
    }
    $uiContractValid = if ($Scheduling24Release) {
        $manifest.uiContract.finalFlow -ceq
            'Talent Acquisition > Meeting Room > Interview Date > Load Availability > Select Time > Confirm Schedule' -and
        [string]::Join('|', @($manifest.uiContract.selectionModes)) -ceq
            'CONTIGUOUS_15_MINUTE_FREE_SLOTS|COMMON_FREE_WINDOWS_EXACT_MINUTE' -and
        [string]::Join('|', @($manifest.uiContract.autoRefreshOn)) -ceq 'TA|Room|Date' -and
        $manifest.uiContract.detailedIntervalsUnmerged -eq $true -and
        $manifest.uiContract.exactMinuteProviderTimestamps -eq $true -and
        $manifest.uiContract.exactIntervalRevalidation -eq $true -and
        $manifest.uiContract.singleConfirmationAction -eq $true -and
        $manifest.uiContract.manualScheduleOperation -ceq 'RecordManualRound1Schedule' -and
        $manifest.uiContract.separateManualSchedulingWorkflow -eq $true -and
        $manifest.uiContract.manualFallbackPreservedUntilProviderOperational -eq $true -and
        $manifest.uiContract.availabilityRequestsEnabled -eq $true -and
        $manifest.uiContract.providerOperational -eq $false -and
        $manifest.uiContract.externalBookingEnabled -eq $false -and
        $manifest.uiContract.candidateDashboardListDetailsAndHistoryPreserved -eq $true
    } else {
        $manifest.uiContract.minutePrecision -eq $true -and
        $manifest.uiContract.fixedFifteenMinuteGrid -eq $false -and
        $manifest.uiContract.selectableMergedCommonFreeWindows -eq $true -and
        $manifest.uiContract.detailedBusyFreeIntervalsRemainUnmerged -eq $true -and
        $manifest.uiContract.taAndRoomAvailabilityAreSeparate -eq $true -and
        $manifest.uiContract.customInterviewDuration -eq $true -and
        $manifest.uiContract.immediateConflictValidation -eq $true -and
        $manifest.uiContract.exactIntervalRevalidation -eq $true -and
        $manifest.uiContract.manualSchedulingPreserved -eq $true -and
        $manifest.uiContract.providerUnavailableStateHonest -eq $true -and
        $manifest.uiContract.bookingEnabled -eq $false -and
        $manifest.uiContract.availabilityRequestsEnabled -eq $false
    }
    $coreCompatibilityValid = if ($Scheduling24UiOnlyCompatibility) {
        $manifest.coreCompatibility.packageId -ceq 'os_sr_cact_pkg' -and
        $manifest.coreCompatibility.requiredVersion -ceq '1.0.19.0' -and
        $manifest.coreCompatibility.packageSha256 -cmatch '^[0-9a-f]{64}$' -and
        $manifest.coreCompatibility.assemblySha256 -cmatch '^[0-9a-f]{64}$' -and
        $manifest.coreCompatibility.availabilityRequestEnabled -eq $true -and
        $manifest.coreCompatibility.providerOperational -eq $false -and
        $manifest.coreCompatibility.trustedResultHandoffRequired -eq $true -and
        $manifest.uiOnlyCompatibility.profile -ceq 'CORE_1_0_16_MANUAL_ONLY' -and
        $manifest.uiOnlyCompatibility.coreSourceCommit -ceq
            '7a378e1bc2a37efc653c39a7eaf23da13e1cf6fa' -and
        $manifest.uiOnlyCompatibility.coreAssemblyVersion -ceq '1.0.16.0' -and
        $manifest.uiOnlyCompatibility.availabilityQueryAssemblyVersion -ceq '1.0.3.0' -and
        $manifest.uiOnlyCompatibility.availabilityRequestEnabled -eq $false -and
        $manifest.uiOnlyCompatibility.providerOperational -eq $false -and
        $manifest.uiOnlyCompatibility.manualSchedulingOperational -eq $true -and
        $manifest.uiOnlyCompatibility.manualScheduleOperation -ceq 'RecordManualRound1Schedule' -and
        $manifest.uiOnlyCompatibility.externalBookingEnabled -eq $false
    } elseif ($Scheduling24Release) {
        $manifest.coreCompatibility.packageId -ceq 'os_sr_cact_pkg' -and
        $manifest.coreCompatibility.requiredVersion -ceq '1.0.19.0' -and
        $manifest.coreCompatibility.packageSha256 -cmatch '^[0-9a-f]{64}$' -and
        $manifest.coreCompatibility.assemblySha256 -cmatch '^[0-9a-f]{64}$' -and
        $manifest.coreCompatibility.availabilityRequestEnabled -eq $true -and
        $manifest.coreCompatibility.providerOperational -eq $false -and
        $manifest.coreCompatibility.trustedResultHandoffRequired -eq $true
    } else {
        $manifest.coreCompatibility.installedVersion -ceq '1.0.16.0' -and
        $manifest.coreCompatibility.providerOperational -eq $false -and
        $manifest.coreCompatibility.trustedResultHandoffRequired -eq $true
    }
    $availabilityDependencyValid = if ($Scheduling24Release) {
        $manifest.availabilityQuery.packageId -ceq 'os_sr_avqg_pkg' -and
        $manifest.availabilityQuery.assemblyName -ceq 'os_sr_avqg' -and
        $manifest.availabilityQuery.version -ceq '1.0.4' -and
        $manifest.availabilityQuery.assemblyVersion -ceq '1.0.4.0' -and
        $manifest.availabilityQuery.packageSha256 -cmatch '^[0-9a-f]{64}$' -and
        $manifest.availabilityQuery.assemblySha256 -cmatch '^[0-9a-f]{64}$' -and
        $manifest.flow.provider -ceq 'Microsoft Graph getSchedule' -and
        $manifest.flow.endpoint -ceq 'POST /v1.0/me/calendar/getSchedule' -and
        $manifest.flow.handoff -ceq 'os_sr_avq_complete.ProviderResponse' -and
        $manifest.flow.productionState -ceq 'Draft/Draft' -and
        $manifest.flow.runtimeIdentityVerified -eq $false -and
        $manifest.flow.credentialUsabilityVerified -eq $false
    } else {
        $true
    }
    if ($sourceManifest.scope -cne $expectedSourceScope -or
        $sourceManifest.status -cne 'LOCAL_ONLY_NOT_DEPLOYED' -or
        $sourceManifest.deploymentEligible -ne $false -or
        $sourceManifest.ancestorManifest -cne $manifest.ancestorManifest -or
        @($sourceManifest.resources).Count -ne 3 -or
        $ancestor.scope -cne $expectedAncestorScope -or
        $ancestor.status -cne 'PUBLISHED' -or
        $ancestor.sourceManifest -cne $expectedAncestorSourceManifest -or
        -not $ancestorPublishedEvidenceValid -or
        $ancestor.publication.cacheReferencesVerified -ne $true -or
        $ancestorSource.status -cne 'LOCAL_ONLY_NOT_DEPLOYED' -or
        $ancestorSourceDeploymentEligible -ne $false -or
        @($ancestorSource.resources).Count -ne 3 -or
        @($ancestor.publication.resources).Count -ne 3 -or
        [string]::Join('|', @($manifest.resources | ForEach-Object name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $expectedNames) -or
        [string]::Join('|', @($sourceManifest.resources | ForEach-Object name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $expectedNames) -or
        $manifest.ownerDeploymentApproval -cnotin @(
            'PENDING_OWNER_PUBLICATION_APPROVAL',
            'APPROVED_IN_DEPLOYMENT_REQUEST'
        ) -or
        -not $uiContractValid -or
        $manifest.coreCompatibility.capabilitiesAction -cne 'GetRound1SchedulingCapabilities' -or
        $manifest.coreCompatibility.availabilityAction -cne 'GetRound1Availability' -or
        $manifest.coreCompatibility.manualSchedulingAction -cne 'RecordManualRound1Schedule' -or
        -not $coreCompatibilityValid -or
        -not $availabilityDependencyValid -or
        $manifest.deployment.resourceCount -ne 3 -or
        [string]::Join('|', @($manifest.deployment.allowedResources | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', $expectedNames) -or
        $manifest.deployment.publishAllXml -ne 0 -or
        $manifest.deployment.siteMapChanges -ne 0 -or
        $manifest.deployment.automaticRetries -ne 0 -or
        $manifest.deployment.flowChanges -ne 0 -or
        $manifest.deployment.backendChanges -ne 0 -or
        $manifest.deployment.configurationChanges -ne 0 -or
        $manifest.deployment.candidateOrScheduleWrites -ne 0 -or
        $manifest.deployment.providerCalls -ne 0 -or
        $manifest.deployment.invitations -ne 0 -or
        $manifest.rollback.liveRollbackTested -ne $false -or
        $manifest.rollback.requiresSeparateApprovalAndFreshEtags -ne $true) {
        throw 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_SCOPE_INVALID'
    }

    $ready = $manifest.status -ceq 'READY_FOR_DEPLOYMENT'
    $published = $manifest.status -ceq 'PUBLISHED'
    if (($manifest.status -ceq 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED' -and
            ($manifest.ownerDeploymentApproval -cnotin @(
                 'PENDING_OWNER_PUBLICATION_APPROVAL',
                 'APPROVED_IN_DEPLOYMENT_REQUEST'
             ) -or
             $manifest.deployment.eligible -ne $false -or
             $manifest.deployment.writesPerformed -ne $false)) -or
        ($ready -and
            ($manifest.ownerDeploymentApproval -cne 'APPROVED_IN_DEPLOYMENT_REQUEST' -or
             $manifest.exclusivePublishingWindow -cne 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE' -or
             $manifest.deployment.eligible -ne $true -or
             $manifest.deployment.writesPerformed -ne $false)) -or
        ($published -and
            ($manifest.ownerDeploymentApproval -cne 'APPROVED_IN_DEPLOYMENT_REQUEST' -or
             $manifest.deployment.eligible -ne $false -or
             $manifest.deployment.writesPerformed -ne $true)) -or
        (($ready -or $published) -and
            ($manifest.rollback.backupCapturedReadOnly -ne $true -or
             $manifest.rollback.backupManifestSha256 -cnotmatch '^[0-9a-f]{64}$')) -or
        ($manifest.rollback.backupCapturedReadOnly -eq $true -and
            $manifest.rollback.backupManifestSha256 -cnotmatch '^[0-9a-f]{64}$') -or
        ($manifest.rollback.backupCapturedReadOnly -eq $false -and
            -not [string]::IsNullOrWhiteSpace([string]$manifest.rollback.backupManifestSha256))) {
        throw 'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_GATES_INVALID'
    }

    $ancestorResources = @{}
    foreach ($item in $ancestorSource.resources) { $ancestorResources[[string]$item.name] = $item }
    $publishedResources = @{}
    foreach ($item in $ancestor.publication.resources) { $publishedResources[[string]$item.name] = $item }
    $normalizedResources = [System.Collections.Generic.List[object]]::new()
    $normalizedBaseline = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $script:CandidateConsoleReleaseNames) {
        $pin = @($manifest.resources | Where-Object name -CEQ $name)
        $sourcePin = @($sourceManifest.resources | Where-Object name -CEQ $name)
        $ancestorPin = $ancestorResources[$name]
        $publishedPin = $publishedResources[$name]
        $identity = $ResourceIdentities[$name]
        if ($pin.Count -ne 1 -or $sourcePin.Count -ne 1 -or
            $null -eq $ancestorPin -or $null -eq $publishedPin -or $null -eq $identity -or
            [string]$pin[0].webResourceId -ine [string]$identity.WebResourceId -or
            [string]$sourcePin[0].webResourceId -ine [string]$identity.WebResourceId -or
            [string]$pin[0].sha256 -cne [string]$sourcePin[0].sha256 -or
            [string]$pin[0].previousSha256 -cne [string]$ancestorPin.sha256 -or
            [string]$publishedPin.sha256 -cne [string]$pin[0].previousSha256 -or
            [string]$publishedPin.version -cnotmatch '^[0-9]+$' -or
            [string]$pin[0].sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]$pin[0].previousSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            -not (Test-Path -LiteralPath $SourcePaths[$name] -PathType Leaf) -or
            (Get-FileHash -LiteralPath $SourcePaths[$name] -Algorithm SHA256).Hash.ToLowerInvariant() -cne
                [string]$pin[0].sha256) {
            throw "CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_PIN_INVALID:$name"
        }
        $normalizedResources.Add([pscustomobject]@{
            name = $name
            sha256 = [string]$pin[0].sha256
            previousSha256 = [string]$pin[0].previousSha256
            cacheToken = if ($name -ne 'os_/bso/candidate-console.html') {
                [string]$pin[0].cacheToken
            } else { '' }
            cacheReferences = if ($name -eq 'os_/bso/candidate-console.html') {
                $pin[0].cacheReferences
            } else { $null }
        })
        $normalizedBaseline.Add([pscustomobject]@{
            name = $name
            sha256 = [string]$pin[0].previousSha256
            currentSha256 = [string]$pin[0].previousSha256
            publishedSha256 = [string]$pin[0].previousSha256
            servedSha256 = [string]$pin[0].previousSha256
            draftCount = 0
            webResourceId = [string]$identity.WebResourceId
            publishedVersion = [string]$publishedPin.version
        })
    }

    $htmlPin = @($normalizedResources | Where-Object name -CEQ 'os_/bso/candidate-console.html')[0]
    $cssPin = @($normalizedResources | Where-Object name -CEQ 'os_/bso/candidate-console.css')[0]
    $jsPin = @($normalizedResources | Where-Object name -CEQ 'os_/bso/candidate-console.js')[0]
    $htmlText = Get-Content -LiteralPath $SourcePaths['os_/bso/candidate-console.html'] -Raw
    if ($cssPin.cacheToken -cne $cssPin.sha256.Substring(0, 12) -or
        $jsPin.cacheToken -cne $jsPin.sha256.Substring(0, 12) -or
        $htmlPin.cacheReferences.stylesheet -cne "candidate-console.css?v=$($cssPin.cacheToken)" -or
        $htmlPin.cacheReferences.javascript -cne "candidate-console.js?v=$($jsPin.cacheToken)" -or
        -not $htmlText.Contains([string]$htmlPin.cacheReferences.stylesheet) -or
        -not $htmlText.Contains([string]$htmlPin.cacheReferences.javascript)) {
        throw 'CANDIDATE_CONSOLE_MINUTE_PRECISE_CACHE_PIN_INVALID'
    }

    $window = $manifest.exclusivePublishingWindowDetails
    if ($null -eq $window) {
        $window = [pscustomobject]@{
            start = ''; end = ''; timeZone = 'Asia/Ho_Chi_Minh'
            exclusivePublisherCoordination = ''; coordinationEvidence = ''
            coordinationReceiptTimestampLocal = ''; coordinationObservedAtUtc = ''
        }
    }
    $normalized = [pscustomobject]@{
        manifestVersion = 1
        releaseVersion = if ($Scheduling24Release) { '2.4' } else { '2.3' }
        scope = $manifest.scope
        status = if ($manifest.status -ceq 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED') {
            'PREPARED_BLOCKED'
        } else { $manifest.status }
        environmentName = $manifest.environmentName
        appUniqueName = $manifest.appUniqueName
        solutionUniqueName = $manifest.solutionUniqueName
        ownerDeploymentApproval = $manifest.ownerDeploymentApproval
        deploymentHelperCompatibility = $expectedCompatibility
        exclusivePublishingWindow = [string]$manifest.exclusivePublishingWindow
        exclusivePublishingWindowDetails = $window
        resources = @($normalizedResources)
        baseline = [pscustomobject]@{
            release = if ($Scheduling24Release) { '2.3' } else { 'PHASE_2_2C' }
            manifest = if ($Scheduling24Release) {
                'CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json'
            } else {
                'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json'
            }
            resources = @($normalizedBaseline)
            allCurrentPublishedServedMatch = $true
            allDraftCountsZero = $true
        }
        uiContract = if ($Scheduling24Release) {
            $manifest.uiContract
        } else {
            [pscustomobject]@{
            control = 'Required native radio group inside fieldset/legend, styled as a segmented control'
            options = @('Online', 'Offline')
            keyboardOperable = $true
            selectedAndFocusVisibleStyles = $true
            onlineHidesAndClearsRoom = $true
            offlineShowsAndRequiresRoom = $true
            candidateDateAndTaContextPreserved = $true
            modeChangeInvalidatesAvailabilityEvidenceAndSelectedSlots = $true
            minutePrecision = $true
            selectableMergedCommonFreeWindows = $true
            detailedBusyFreeIntervalsRemainUnmerged = $true
            confirmBookingEnabled = $false
            onlineScheduleWritesEnabled = $false
            availabilityProviderCallsEnabled = $false
            providerTrust = 'BLOCKED'
            availabilityRequestsEnabled = $false
            manualSchedulingPreserved = $true
            candidateDashboardListDetailsAndHistoryPreserved = $true
            }
        }
        coreCompatibility = $manifest.coreCompatibility
        uiOnlyCompatibility = if ($Scheduling24Release) { $manifest.uiOnlyCompatibility } else { $null }
        availabilityQuery = if ($Scheduling24Release) { $manifest.availabilityQuery } else { $null }
        flow = if ($Scheduling24Release) { $manifest.flow } else { $null }
        deployment = $manifest.deployment
        rollback = $manifest.rollback
    }
    [pscustomobject]@{
        ReleaseVersion = if ($Scheduling24Release) { '2.4' } else { '2.3' }
        CompatibilityProfile = if ($Scheduling24UiOnlyCompatibility) {
            'UI_ONLY_CORE_1.0.16'
        } elseif ($Scheduling24Release) {
            'CORE_1.0.19_AVQ_1.0.4'
        } else {
            'CORE_1.0.16'
        }
        Manifest = $normalized
        SourceManifest = $sourceManifest
        AncestorManifest = $ancestor
    }
}

function Test-CandidateConsoleReleaseOwnerApproval {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][string]$OwnerDeploymentApproval,
        [switch]$MinutePreciseRelease
    )

    if ($MinutePreciseRelease -and $Status -ceq 'PREPARED_BLOCKED') {
        return $OwnerDeploymentApproval -cin @(
            'PENDING_OWNER_PUBLICATION_APPROVAL',
            'APPROVED_IN_DEPLOYMENT_REQUEST'
        )
    }

    return $OwnerDeploymentApproval -ceq 'APPROVED_IN_DEPLOYMENT_REQUEST'
}

function Test-CandidateConsoleRecoveryRestoreState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$State,
        [Parameter(Mandatory)][string]$ExpectedWebResourceId,
        [Parameter(Mandatory)][string]$ExpectedCandidateSha256
    )

    $failures = [System.Collections.Generic.List[string]]::new()
    $version = [long]0
    $versionsValid = [long]::TryParse([string]$State.CurrentVersionNumber, [ref]$version) -and
        [string]$State.CurrentVersionNumber -ceq [string]$State.PublishedVersionNumber
    $currentUniqueId = [Guid]::Empty
    $publishedUniqueId = [Guid]::Empty
    $layerIdsValid = [Guid]::TryParse(
        [string]$State.CurrentWebResourceIdUnique, [ref]$currentUniqueId
    ) -and [Guid]::TryParse(
        [string]$State.PublishedWebResourceIdUnique, [ref]$publishedUniqueId
    )
    if ([string]$ExpectedCandidateSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$State.WebResourceId -ine $ExpectedWebResourceId) {
        [void]$failures.Add('RESOURCE_IDENTITY_OR_PIN_INVALID')
    }
    if ([string]$State.CurrentSha256 -cne $ExpectedCandidateSha256 -or
        [string]$State.PublishedSha256 -cne $ExpectedCandidateSha256 -or
        [string]$State.EffectiveSha256 -cne $ExpectedCandidateSha256 -or
        $State.PublishedMatchesCurrent -ne $true) {
        [void]$failures.Add('CURRENT_PUBLISHED_OR_SERVED_HASH_MISMATCH')
    }
    if ([int]$State.CurrentComponentState -ne 0 -or
        [int]$State.PublishedComponentState -ne 0 -or
        -not $versionsValid -or
        -not $layerIdsValid) {
        [void]$failures.Add('DRAFT_OR_LAYER_IDENTITY_MISMATCH')
    }
    if ([string]$State.CurrentETag -cne ('W/"' + $State.CurrentVersionNumber + '"') -or
        [string]$State.PublishedETag -cne ('W/"' + $State.PublishedVersionNumber + '"')) {
        [void]$failures.Add('ETAG_VERSION_MISMATCH')
    }
    [pscustomobject]@{
        CanRestore = $failures.Count -eq 0
        Failures = @($failures)
    }
}

Export-ModuleMember -Function @(
    'Get-CandidateConsolePhase22CReleasePlan',
    'Get-CandidateConsolePolishReleasePlan',
    'Get-CandidateConsoleMinutePreciseReleasePlan',
    'Test-CandidateConsoleReleaseOwnerApproval',
    'Test-CandidateConsoleReleaseState',
    'Test-CandidateConsoleRecoveryRestoreState',
    'New-CandidateConsoleReleasePublishXml',
    'New-CandidateConsoleRecoveryBackupPackage'
)
