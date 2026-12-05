Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'BsoRsPathValidation.psm1')
Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleEnvironmentConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'CandidateConsolePr60Discovery.psm1')
Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleReleaseManifest.psm1')

function Get-Pr60CompatibilityCaptureBytes {
    param(
        [Parameter(Mandatory)][string]$EvidenceDirectory,
        [Parameter(Mandatory)][object[]]$Captures,
        [Parameter(Mandatory)][string]$ResourceName,
        [Parameter(Mandatory)][ValidateSet('current', 'published', 'served')][string]$Layer
    )
    $matches = @($Captures | Where-Object {
        [string]$_.resource -ceq $ResourceName -and [string]$_.layer -ceq $Layer
    })
    if ($matches.Count -ne 1) { throw 'PR60_COMPAT_CAPTURE_BINDING_INVALID' }
    [IO.File]::ReadAllBytes((Join-Path $EvidenceDirectory ([string]$matches[0].file)))
}

function Get-Pr60CompatibilityHash {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Get-Pr60CompatibilityCacheBindings {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes)
    $expectedAssets = @(
        'candidate-console-environment.js',
        'candidate-console-policy.js',
        'candidate-console.css',
        'candidate-console.js'
    )
    $bindings = @{}
    foreach ($asset in $expectedAssets) {
        $escaped = [regex]::Escape($asset)
        $matches = [regex]::Matches($text, "(?i)(?:src|href)=`"$escaped\?v=([0-9a-f]{12})`"")
        if ($matches.Count -ne 1) { throw 'PR60_COMPAT_CACHE_BINDING_INVALID' }
        $bindings[$asset] = $matches[0].Groups[1].Value
    }
    $bindings
}

function Assert-Pr60CompatibilityConfigurationEqual {
    param(
        [Parameter(Mandatory)][object]$Parsed,
        [Parameter(Mandatory)][object]$EvidenceConfiguration
    )
    $parsedProperties = @($Parsed.PSObject.Properties | Sort-Object Name -CaseSensitive)
    $evidenceProperties = @($EvidenceConfiguration.PSObject.Properties | Sort-Object Name -CaseSensitive)
    if ($parsedProperties.Count -ne $evidenceProperties.Count) {
        throw 'PR60_COMPAT_CONFIGURATION_CAPTURE_MISMATCH'
    }
    for ($index = 0; $index -lt $parsedProperties.Count; $index++) {
        $parsedProperty = $parsedProperties[$index]
        $evidenceProperty = $evidenceProperties[$index]
        if ($parsedProperty.Name -cne $evidenceProperty.Name -or
            $parsedProperty.Value.GetType() -ne $evidenceProperty.Value.GetType() -or
            $parsedProperty.Value -cne $evidenceProperty.Value) {
            throw 'PR60_COMPAT_CONFIGURATION_CAPTURE_MISMATCH'
        }
    }
}

function Assert-Pr60CompatibilityApiContract {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $source = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes)
    $start = $source.IndexOf('async function sendCandidateCoreRequest(', [StringComparison]::Ordinal)
    $end = $source.IndexOf('async function invokeCandidateCore(', [StringComparison]::Ordinal)
    if ($start -lt 0 -or $end -le $start) { throw 'PR60_COMPAT_API_CONTRACT_INVALID' }
    $requestFunction = $source.Substring($start, $end - $start)
    if ([regex]::Matches(
            $requestFunction,
            'fetch\("/api/data/v9\.2/os_sr_cact"\s*,\s*\{',
            [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
        ).Count -ne 1 -or
        $requestFunction -notmatch 'method:\s*"POST"' -or
        $requestFunction -notmatch 'credentials:\s*"same-origin"') {
        throw 'PR60_COMPAT_API_CONTRACT_INVALID'
    }
    $actionsMatch = [regex]::Match(
        $source,
        'const CORE_API_ACTIONS = new Set\(\[(?<actions>.*?)\]\);',
        [System.Text.RegularExpressions.RegexOptions]::Singleline
    )
    if (-not $actionsMatch.Success) { throw 'PR60_COMPAT_API_CONTRACT_INVALID' }
    $actions = @([regex]::Matches($actionsMatch.Groups['actions'].Value, '"([A-Za-z0-9]+)"') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -CaseSensitive)
    $expectedActions = @(
        'CreateCandidate', 'UpdateCandidate', 'RecordCall', 'ProceedToScheduling',
        'MarkRound1Scheduled', 'RecordManualRound1Schedule', 'RecordPass', 'RecordFail',
        'RequestReschedule', 'CancelRound1', 'GetRound1SchedulingCapabilities',
        'GetRound1Availability'
    ) | Sort-Object -CaseSensitive
    if ([string]::Join('|', $actions) -cne [string]::Join('|', $expectedActions)) {
        throw 'PR60_COMPAT_API_CONTRACT_INVALID'
    }
}

function Assert-Pr60CompatibilityPolicyContract {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $source = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes)
    foreach ($pattern in @(
            'normalModeEnabled\s*&&',
            'candidateOperationMode\s*!==\s*"SingleUserDev"',
            'configuration\.availabilityEnabled\s*===\s*true',
            'configuration\.syntheticDataOnly\s*!==\s*true',
            'configuration\.devDirectWriteFallbackEnabled\s*!==\s*false',
            'configuration\.diagnosticsMode\s*!==\s*"OFF"'
        )) {
        if ($source -notmatch $pattern) { throw 'PR60_COMPAT_POLICY_CONTRACT_INVALID' }
    }
}

function Test-CandidateConsolePr60OfflineCompatibility {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$EvidenceDirectory,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][object]$Profile,
        [Parameter(Mandatory)][string]$ProfilePath,
        [Parameter(Mandatory)][string]$StagePath,
        [Parameter(Mandatory)][string]$ApprovedPolicyManifestPath
    )

    $evidenceCheck = Test-CandidateConsolePr60DiscoveryEvidence `
        -EvidenceDirectory $EvidenceDirectory `
        -RepositoryRoot $RepositoryRoot `
        -Profile $Profile `
        -ProfilePath $ProfilePath `
        -StagePath $StagePath
    Assert-CandidateConsolePr60SourcePins -Manifest $Profile
    $stage = Test-CandidateConsolePr60Stage -StagePath $StagePath -StageManifest $Profile.stage
    if ($Profile.deploymentEligible -ne $false -or
        $Profile.deployment.eligible -ne $false -or
        $Profile.deployment.writesPerformed -ne $false -or
        $Profile.deployment.resourceCount -ne 3 -or
        $Profile.uiContract.confirmBookingEnabled -ne $false -or
        $Profile.uiContract.onlineScheduleWritesEnabled -ne $false -or
        $Profile.uiContract.availabilityProviderCallsEnabled -ne $false -or
        $Profile.uiContract.manualSchedulingPreserved -ne $true -or
        $Profile.runtimeGates.isOperational -ne $false -or
        $Profile.runtimeGates.stage2Enabled -ne $false -or
        $Profile.runtimeGates.terminalDispatchEnabled -ne $false -or
        $Profile.runtimeGates.bookingApiRegistered -ne $false -or
        $Profile.runtimeGates.bookingKeysActive -ne $false -or
        $Profile.runtimeGates.bookingFlowActive -ne $false) {
        throw 'PR60_COMPAT_RELEASE_GATES_INVALID'
    }

    $writeNames = @($Profile.resources | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    $baselineRows = @($Profile.baseline.resources)
    $baselineNames = @($baselineRows | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    if ($writeNames.Count -ne 3 -or $baselineNames.Count -ne 3 -or
        [string]::Join('|', $writeNames) -cne [string]::Join('|', $baselineNames)) {
        throw 'PR60_COMPAT_WRITE_ALLOWLIST_INVALID'
    }

    $dependencyRows = @($Profile.dependencies)
    if ($dependencyRows.Count -ne 3 -or @($dependencyRows | Where-Object {
            $_.writeTarget -ne $false -or [string]$_.name -in $writeNames
        }).Count -ne 0) {
        throw 'PR60_COMPAT_READ_ONLY_DEPENDENCIES_INVALID'
    }

    $policyManifest = Get-Content -LiteralPath $ApprovedPolicyManifestPath -Raw | ConvertFrom-Json
    $policyRows = @($policyManifest.resources | Where-Object {
        [string]$_.name -ceq 'os_/bso/candidate-console-policy.js'
    })
    if ($policyRows.Count -ne 1 -or
        [string]$policyRows[0].sha256 -cnotmatch '^[0-9a-f]{64}$') {
        throw 'PR60_COMPAT_APPROVED_POLICY_PIN_INVALID'
    }

    $evidencePath = Join-Path (ConvertTo-BsoRsCanonicalPath -Path $EvidenceDirectory) `
        'discovery-evidence.json'
    $evidence = Get-Content -LiteralPath $evidencePath -Raw | ConvertFrom-Json
    $evidenceResources = @{}
    foreach ($resource in $evidence.resources) {
        if ($evidenceResources.ContainsKey([string]$resource.name)) {
            throw 'PR60_COMPAT_RESOURCE_SET_INVALID'
        }
        $evidenceResources[[string]$resource.name] = $resource
    }
    foreach ($baseline in $baselineRows) {
        $name = [string]$baseline.name
        $resource = $evidenceResources[$name]
        if ($null -eq $resource -or
            [string]$resource.currentSha256 -cne [string]$baseline.currentSha256 -or
            [string]$resource.publishedSha256 -cne [string]$baseline.publishedSha256 -or
            [string]$resource.servedSha256 -cne [string]$baseline.servedSha256 -or
            [string]$resource.currentVersionNumber -cne [string]$baseline.publishedVersion -or
            [string]$resource.publishedVersionNumber -cne [string]$baseline.publishedVersion) {
            throw 'PR60_COMPAT_INSTALLED_WRITE_BASELINE_MISMATCH'
        }
    }

    $captures = @($evidence.captures)
    $servedHtml = Get-Pr60CompatibilityCaptureBytes `
        -EvidenceDirectory $EvidenceDirectory -Captures $captures `
        -ResourceName 'os_/bso/candidate-console.html' -Layer served
    $servedBindings = Get-Pr60CompatibilityCacheBindings -Bytes $servedHtml
    $sourceHtml = [IO.File]::ReadAllBytes($stage.Paths['candidate-console.html'])
    $sourceBindings = Get-Pr60CompatibilityCacheBindings -Bytes $sourceHtml
    foreach ($dependency in $dependencyRows) {
        $name = [string]$dependency.name
        $asset = $name.Split('/')[-1]
        if ($asset -ceq 'candidate-console-availability.js') { continue }
        $served = Get-Pr60CompatibilityCaptureBytes `
            -EvidenceDirectory $EvidenceDirectory -Captures $captures `
            -ResourceName $name -Layer served
        $servedHash = Get-Pr60CompatibilityHash -Bytes $served
        if ($servedBindings[$asset] -cne $servedHash.Substring(0, 12)) {
            throw "PR60_COMPAT_INSTALLED_CACHE_BINDING_INVALID:$asset"
        }
        $sourceName = [string]$dependency.stagePath
        $sourceRow = @($Profile.stage.resources | Where-Object {
            [string]$_.path -ceq $sourceName
        })
        if ($sourceRow.Count -ne 1 -or
            $sourceBindings[$asset] -cne ([string]$sourceRow[0].sha256).Substring(0, 12)) {
            throw "PR60_COMPAT_SOURCE_CACHE_BINDING_INVALID:$asset"
        }
    }
    foreach ($asset in @('candidate-console.css', 'candidate-console.js')) {
        $name = "os_/bso/$asset"
        $sourceRow = @($Profile.stage.resources | Where-Object {
            [string]$_.path -ceq $asset
        })
        $served = Get-Pr60CompatibilityCaptureBytes `
            -EvidenceDirectory $EvidenceDirectory -Captures $captures `
            -ResourceName $name -Layer served
        if ($sourceRow.Count -ne 1 -or
            $servedBindings[$asset] -cne (Get-Pr60CompatibilityHash -Bytes $served).Substring(0, 12) -or
            $sourceBindings[$asset] -cne ([string]$sourceRow[0].sha256).Substring(0, 12)) {
            throw "PR60_COMPAT_CACHE_BINDING_INVALID:$asset"
        }
    }

    $configurationName = 'os_/bso/candidate-console-environment.js'
    $configurationResource = $evidenceResources[$configurationName]
    $configurationBytes = Get-Pr60CompatibilityCaptureBytes `
        -EvidenceDirectory $EvidenceDirectory -Captures $captures `
        -ResourceName $configurationName -Layer served
    $configuration = ConvertFrom-BsoRsCandidateConsoleConfiguration `
        -Bytes $configurationBytes `
        -ExpectedEnvironmentId ([string]$evidence.target.environmentId) `
        -ExpectedOrganizationId ([string]$evidence.target.organizationId) `
        -ExpectedOrganizationUrl ([string]$evidence.target.organizationUrl)
    Assert-Pr60CompatibilityConfigurationEqual `
        -Parsed $configuration `
        -EvidenceConfiguration $configurationResource.configuration

    $approvedPolicyHash = [string]$policyRows[0].sha256
    if ([string]$evidenceResources['os_/bso/candidate-console-policy.js'].servedSha256 -cne
        $approvedPolicyHash) {
        throw 'PR60_COMPAT_INSTALLED_POLICY_PIN_MISMATCH'
    }
    Assert-Pr60CompatibilityPolicyContract -Bytes (
        [IO.File]::ReadAllBytes($stage.Paths['candidate-console-policy.js'])
    )
    Assert-Pr60CompatibilityApiContract -Bytes (
        [IO.File]::ReadAllBytes($stage.Paths['candidate-console.js'])
    )

    [pscustomobject]@{
        Result = 'PR60_OFFLINE_COMPATIBILITY_REVIEW_PASSED_NOT_DEPLOYMENT_ELIGIBLE'
        ResourceCount = [int]$evidenceCheck.ResourceCount
        CaptureCount = [int]$evidenceCheck.CaptureCount
        WriteResourceCount = [int]$writeNames.Count
        ReadOnlyDependencyCount = [int]$dependencyRows.Count
        EvidenceSha256 = [string]$evidenceCheck.EvidenceSha256
        StageInventorySha256 = [string]$stage.InventorySha256
        InstalledWriteBaselineMatched = $true
        InstalledReadOnlyDependenciesStable = $true
        InstalledPolicyPinMatched = $true
        InstalledAndSourceCacheBindingsMatched = $true
        CandidateCoreApiContractMatched = $true
        ConfigurationAndPolicyGatesRemainFailClosed = $true
        BaselinePrepared = $false
        DeploymentEligible = $false
        ApplyAuthorized = $false
    }
}

Export-ModuleMember -Function @('Test-CandidateConsolePr60OfflineCompatibility')
