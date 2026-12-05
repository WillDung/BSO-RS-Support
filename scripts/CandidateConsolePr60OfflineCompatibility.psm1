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

function Get-Pr60CompatibilityResource {
    param(
        [Parameter(Mandatory)][hashtable]$Resources,
        [Parameter(Mandatory)][string]$Name
    )
    $resource = $Resources[$Name]
    if ($null -eq $resource) { throw 'PR60_COMPAT_RESOURCE_SET_INVALID' }
    $resource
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
    $installedLegacyCacheFindings = [System.Collections.Generic.List[object]]::new()
    foreach ($dependency in $dependencyRows) {
        $name = [string]$dependency.name
        $asset = $name.Split('/')[-1]
        if ($asset -ceq 'candidate-console-availability.js') { continue }
        $resource = Get-Pr60CompatibilityResource -Resources $evidenceResources -Name $name
        $served = Get-Pr60CompatibilityCaptureBytes `
            -EvidenceDirectory $EvidenceDirectory -Captures $captures `
            -ResourceName $name -Layer served
        $servedHash = Get-Pr60CompatibilityHash -Bytes $served
        if ([string]$resource.currentSha256 -cne $servedHash -or
            [string]$resource.publishedSha256 -cne $servedHash -or
            [string]$resource.servedSha256 -cne $servedHash) {
            throw "PR60_COMPAT_INSTALLED_DEPENDENCY_DRIFT:$asset"
        }
        $installedToken = [string]$servedBindings[$asset]
        if ($installedToken -cne $servedHash.Substring(0, 12)) {
            $installedLegacyCacheFindings.Add([ordered]@{
                resource = $name
                finding = 'LEGACY_HTML_CACHE_LABEL_DIFFERS_FROM_RETAINED_DEPENDENCY_HASH'
                htmlCacheToken = $installedToken
                retainedDependencySha256 = $servedHash
                retainedDependencyPrefix = $servedHash.Substring(0, 12)
            })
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
        InstalledEnvironmentAndPolicyDependenciesStable = $true
        InstalledPolicyPinMatched = $true
        InstalledAndSourceCacheBindingsMatched = ($installedLegacyCacheFindings.Count -eq 0)
        InstalledLegacyCacheFindings = @($installedLegacyCacheFindings)
        InstalledHtmlCssAndJsBindingsMatched = $true
        SourceCacheBindingsMatched = $true
        CandidateCoreApiContractMatched = $true
        ConfigurationAndPolicyGatesRemainFailClosed = $true
        BaselinePrepared = $false
        DeploymentEligible = $false
        ApplyAuthorized = $false
    }
}

function New-CandidateConsolePr60TargetBoundHtmlArtifact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$EvidenceDirectory,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][object]$Profile,
        [Parameter(Mandatory)][string]$ProfilePath,
        [Parameter(Mandatory)][string]$StagePath,
        [Parameter(Mandatory)][string]$ApprovedPolicyManifestPath,
        [Parameter(Mandatory)][string]$OutputDirectory
    )

    $review = Test-CandidateConsolePr60OfflineCompatibility `
        -EvidenceDirectory $EvidenceDirectory `
        -RepositoryRoot $RepositoryRoot `
        -Profile $Profile `
        -ProfilePath $ProfilePath `
        -StagePath $StagePath `
        -ApprovedPolicyManifestPath $ApprovedPolicyManifestPath

    $repository = [IO.Path]::GetFullPath($RepositoryRoot)
    $evidencePath = ConvertTo-BsoRsCanonicalPath -Path $EvidenceDirectory
    $stageRoot = ConvertTo-BsoRsCanonicalPath -Path $StagePath
    $output = [IO.Path]::GetFullPath($OutputDirectory)
    $outputParent = [IO.Path]::GetDirectoryName($output)
    if ([string]::IsNullOrWhiteSpace($outputParent) -or
        -not (Test-Path -LiteralPath $outputParent -PathType Container) -or
        (Test-Path -LiteralPath $output) -or
        (Test-BsoRsPathWithinDirectory -Path $output -Directory $repository) -or
        (Test-BsoRsPathWithinDirectory -Path $output -Directory $evidencePath) -or
        (Test-BsoRsPathWithinDirectory -Path $output -Directory $stageRoot) -or
        (Test-BsoRsPathWithinDirectory -Path $evidencePath -Directory $output) -or
        (Test-BsoRsPathWithinDirectory -Path $stageRoot -Directory $output) -or
        (Test-BsoRsPathWithinDirectory -Path $outputParent -Directory $repository) -or
        (Test-BsoRsPathWithinDirectory -Path $outputParent -Directory $evidencePath) -or
        (Test-BsoRsPathWithinDirectory -Path $outputParent -Directory $stageRoot)) {
        throw 'PR60_HTML_ARTIFACT_OUTPUT_DIRECTORY_INVALID'
    }
    $outputProbe = [IO.DirectoryInfo]::new($outputParent)
    while ($null -ne $outputProbe) {
        if ($outputProbe.Exists -and
            ($outputProbe.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'PR60_HTML_ARTIFACT_OUTPUT_DIRECTORY_INVALID'
        }
        $outputProbe = $outputProbe.Parent
    }

    $stage = Test-CandidateConsolePr60Stage -StagePath $StagePath -StageManifest $Profile.stage
    $evidenceFile = Join-Path $evidencePath 'discovery-evidence.json'
    $evidenceBytes = [IO.File]::ReadAllBytes($evidenceFile)
    $evidence = [Text.UTF8Encoding]::new($false, $true).GetString($evidenceBytes) | ConvertFrom-Json
    $profileBytes = [IO.File]::ReadAllBytes($ProfilePath)
    $sourceHtmlBytes = [IO.File]::ReadAllBytes($stage.Paths['candidate-console.html'])
    $sourceHtml = [Text.UTF8Encoding]::new($false, $true).GetString($sourceHtmlBytes)
    $sourceBindings = Get-Pr60CompatibilityCacheBindings -Bytes $sourceHtmlBytes
    $evidenceResources = @{}
    foreach ($resource in $evidence.resources) {
        $evidenceResources[[string]$resource.name] = $resource
    }

    $dependencyNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js'
    )
    $dependencyPins = [System.Collections.Generic.List[object]]::new()
    $generatedHtml = $sourceHtml
    foreach ($name in $dependencyNames) {
        $asset = $name.Split('/')[-1]
        $resource = Get-Pr60CompatibilityResource -Resources $evidenceResources -Name $name
        $served = Get-Pr60CompatibilityCaptureBytes -EvidenceDirectory $evidencePath `
            -Captures @($evidence.captures) -ResourceName $name -Layer served
        $servedHash = Get-Pr60CompatibilityHash -Bytes $served
        if ([string]$resource.currentSha256 -cne $servedHash -or
            [string]$resource.publishedSha256 -cne $servedHash -or
            [string]$resource.servedSha256 -cne $servedHash) {
            throw "PR60_HTML_ARTIFACT_DEPENDENCY_NOT_STABLE:$asset"
        }
        $cacheReference = [regex]::Escape($asset) + '\?v=[0-9a-f]{12}'
        if ([regex]::Matches($generatedHtml, $cacheReference).Count -ne 1) {
            throw "PR60_HTML_ARTIFACT_SOURCE_CACHE_BINDING_INVALID:$asset"
        }
        $sourceToken = [string]$sourceBindings[$asset]
        $targetToken = $servedHash.Substring(0, 12)
        $oldReference = "$asset`?v=$sourceToken"
        $newReference = "$asset`?v=$targetToken"
        $generatedHtml = $generatedHtml.Replace($oldReference, $newReference)
        $dependencyPins.Add([ordered]@{
            name = $name
            currentSha256 = [string]$resource.currentSha256
            publishedSha256 = [string]$resource.publishedSha256
            servedSha256 = [string]$resource.servedSha256
            sourceCacheToken = $sourceToken
            targetCacheToken = $targetToken
        })
    }

    $generatedBytes = [Text.UTF8Encoding]::new($false, $true).GetBytes($generatedHtml)
    $reverseHtml = $generatedHtml
    foreach ($dependency in $dependencyPins) {
        $asset = ([string]$dependency.name).Split('/')[-1]
        $reverseHtml = $reverseHtml.Replace(
            "$asset`?v=$([string]$dependency.targetCacheToken)",
            "$asset`?v=$([string]$dependency.sourceCacheToken)"
        )
    }
    $reversedBytes = [Text.UTF8Encoding]::new($false, $true).GetBytes($reverseHtml)
    if ([Convert]::ToBase64String($sourceHtmlBytes) -cne
        [Convert]::ToBase64String($reversedBytes)) {
        throw 'PR60_HTML_ARTIFACT_TRANSFORMATION_INVALID'
    }

    $finalBindings = Get-Pr60CompatibilityCacheBindings -Bytes $generatedBytes
    foreach ($asset in @('candidate-console.css', 'candidate-console.js')) {
        if ($finalBindings[$asset] -cne $sourceBindings[$asset]) {
            throw "PR60_HTML_ARTIFACT_NONDEPENDENCY_CACHE_CHANGED:$asset"
        }
    }
    foreach ($dependency in $dependencyPins) {
        $asset = ([string]$dependency.name).Split('/')[-1]
        if ($finalBindings[$asset] -cne [string]$dependency.targetCacheToken) {
            throw "PR60_HTML_ARTIFACT_DEPENDENCY_CACHE_INVALID:$asset"
        }
    }

    $htmlHash = Get-Pr60CompatibilityHash -Bytes $generatedBytes
    $manifest = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_TARGET_BOUND_HTML_ARTIFACT'
        classification = 'UNSIGNED_REVIEW_ONLY_NOT_DEPLOYMENT_ELIGIBLE'
        deploymentEligible = $false
        applyAuthorized = $false
        generatedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        source = [ordered]@{
            profileSha256 = Get-Pr60CompatibilityHash -Bytes $profileBytes
            stageInventorySha256 = [string]$stage.InventorySha256
            htmlSha256 = Get-Pr60CompatibilityHash -Bytes $sourceHtmlBytes
        }
        target = [ordered]@{
            environmentName = [string]$evidence.target.environmentName
            environmentId = [string]$evidence.target.environmentId
            organizationUrl = [string]$evidence.target.organizationUrl
            organizationId = [string]$evidence.target.organizationId
            appUniqueName = [string]$evidence.target.appUniqueName
            appId = [string]$evidence.target.appId
            solutionUniqueName = [string]$evidence.target.solutionUniqueName
        }
        html = [ordered]@{
            fileName = 'candidate-console.html'
            sha256 = $htmlHash
        }
        dependencyCacheBindings = @($dependencyPins)
        preservedSourceCacheBindings = [ordered]@{
            'candidate-console.css' = [string]$sourceBindings['candidate-console.css']
            'candidate-console.js' = [string]$sourceBindings['candidate-console.js']
        }
        transformation = 'ONLY_ENVIRONMENT_AND_POLICY_CACHE_TOKENS_REPLACED'
        writeAllowlist = @(
            'os_/bso/candidate-console.html',
            'os_/bso/candidate-console.css',
            'os_/bso/candidate-console.js'
        )
    }

    $utf8 = [Text.UTF8Encoding]::new($false)
    $manifestBytes = $utf8.GetBytes((ConvertTo-Json -InputObject $manifest -Depth 10) + "`n")
    $temporaryDirectory = Join-Path $outputParent ('.pr60-html-artifact-' + [guid]::NewGuid().ToString('N'))
    $temporaryHtml = Join-Path $temporaryDirectory 'candidate-console.html'
    $temporaryManifest = Join-Path $temporaryDirectory 'artifact-manifest.json'
    try {
        $null = [IO.Directory]::CreateDirectory($temporaryDirectory)
        [IO.File]::WriteAllBytes($temporaryHtml, $generatedBytes)
        [IO.File]::WriteAllBytes($temporaryManifest, $manifestBytes)
        [IO.Directory]::Move($temporaryDirectory, $output)
    } catch {
        if (Test-Path -LiteralPath $temporaryDirectory) {
            Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force
        }
        throw
    }
    $htmlPath = Join-Path $output 'candidate-console.html'
    $manifestPath = Join-Path $output 'artifact-manifest.json'

    [pscustomobject]@{
        Result = 'PR60_TARGET_BOUND_HTML_ARTIFACT_CREATED_REVIEW_ONLY'
        HtmlPath = $htmlPath
        ManifestPath = $manifestPath
        HtmlSha256 = $htmlHash
        EvidenceSha256 = [string]$review.EvidenceSha256
        StageInventorySha256 = [string]$stage.InventorySha256
        InstalledLegacyCacheFindings = @($review.InstalledLegacyCacheFindings)
        DeploymentEligible = $false
        ApplyAuthorized = $false
    }
}

function Test-CandidateConsolePr60TargetBoundHtmlArtifact {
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
    Assert-CandidateConsolePr60TargetBoundHtmlArtifact @PSBoundParameters
}

Export-ModuleMember -Function @(
    'Test-CandidateConsolePr60OfflineCompatibility',
    'New-CandidateConsolePr60TargetBoundHtmlArtifact',
    'Test-CandidateConsolePr60TargetBoundHtmlArtifact'
)
