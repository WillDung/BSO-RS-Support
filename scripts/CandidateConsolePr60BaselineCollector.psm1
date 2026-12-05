Set-StrictMode -Version Latest

$script:Pr60ResourceNames = @(
    'os_/bso/candidate-console.html',
    'os_/bso/candidate-console-availability.js',
    'os_/bso/candidate-console-environment.js',
    'os_/bso/candidate-console-policy.js',
    'os_/bso/candidate-console.css',
    'os_/bso/candidate-console.js'
)

function Get-Pr60Sha256 {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Assert-Pr60SafeExternalDirectory {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$RepositoryRoot
    )
    $fullPath = [IO.Path]::GetFullPath($Path)
    $repository = [IO.Path]::GetFullPath($RepositoryRoot).TrimEnd(
        [IO.Path]::DirectorySeparatorChar,
        [IO.Path]::AltDirectorySeparatorChar
    )
    $relative = [IO.Path]::GetRelativePath($repository, $fullPath)
    if ($relative -eq '.' -or
        (-not [IO.Path]::IsPathRooted($relative) -and $relative -ne '..' -and
            -not $relative.StartsWith('..' + [IO.Path]::DirectorySeparatorChar,
                [StringComparison]::Ordinal))) {
        throw 'PR60_COLLECTION_OUTPUT_MUST_BE_OUTSIDE_REPOSITORY'
    }
    if (Test-Path -LiteralPath $fullPath) { throw 'PR60_COLLECTION_OUTPUT_ALREADY_EXISTS' }
    $ancestor = [IO.Path]::GetDirectoryName($fullPath)
    while ($ancestor) {
        if (-not (Test-Path -LiteralPath $ancestor -PathType Container)) {
            throw 'PR60_COLLECTION_PARENT_DIRECTORY_MISSING'
        }
        $item = Get-Item -LiteralPath $ancestor -Force
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'PR60_COLLECTION_LINKED_PATH_REJECTED'
        }
        $next = [IO.Path]::GetDirectoryName($ancestor)
        if ($next -ceq $ancestor) { break }
        $ancestor = $next
    }
}

function Invoke-Pr60Read {
    param(
        [Parameter(Mandatory)][scriptblock]$ReadRequest,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Uri
    )
    $request = [pscustomobject]@{ Method = 'GET'; Kind = $Kind; Uri = $Uri }
    $response = & $ReadRequest $request
    if ($null -eq $response -or [int]$response.StatusCode -lt 200 -or
        [int]$response.StatusCode -ge 300) {
        throw "PR60_READ_FAILED:$Kind"
    }
    $response
}

function Get-Pr60Configuration {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes)
    $match = [regex]::Match(
        $text,
        '(?s)Object\.freeze\(\s*\{(?<fields>.*?)\}\s*\)',
    [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    )
    if (-not $match.Success) { throw 'PR60_CONFIG_PARSE_FAILED' }
    $fields = $match.Groups['fields'].Value
    $values = @{}
    $pattern = '(?m)^\s*(?<key>[A-Za-z][A-Za-z0-9]*)\s*:\s*(?:"(?<string>[^"\r\n]*)"|(?<boolean>true|false))\s*,?\s*$'
    foreach ($line in ($fields -split "`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $field = [regex]::Match($line, $pattern)
        if (-not $field.Success -or $values.ContainsKey($field.Groups['key'].Value)) {
            throw 'PR60_CONFIG_PARSE_FAILED'
        }
        $key = $field.Groups['key'].Value
        $values[$key] = if ($field.Groups['boolean'].Success) {
            [bool]::Parse($field.Groups['boolean'].Value)
        } else {
            $field.Groups['string'].Value
        }
    }
    $required = @(
        'mode', 'environmentId', 'organizationId', 'organizationUrl',
        'candidateCoreEnabled', 'syntheticDataOnly', 'normalModeEnabled',
        'devDirectWriteFallbackEnabled', 'diagnosticsMode'
    )
    $allowed = @($required) + 'candidateOperationMode'
    if (@($required | Where-Object { -not $values.ContainsKey($_) }).Count -gt 0 -or
        @($values.Keys | Where-Object { $_ -notin $allowed }).Count -gt 0) {
        throw 'PR60_CONFIG_PARSE_FAILED'
    }
    $configuration = [ordered]@{
        mode = [string]$values.mode
        environmentId = [string]$values.environmentId
        organizationId = [string]$values.organizationId
        organizationUrl = [string]$values.organizationUrl
        candidateCoreEnabled = [bool]$values.candidateCoreEnabled
        syntheticDataOnly = [bool]$values.syntheticDataOnly
        normalModeEnabled = [bool]$values.normalModeEnabled
        devDirectWriteFallbackEnabled = [bool]$values.devDirectWriteFallbackEnabled
        diagnosticsMode = [string]$values.diagnosticsMode
    }
    if ($values.ContainsKey('candidateOperationMode')) {
        $configuration.candidateOperationMode = [string]$values.candidateOperationMode
    }
    $configuration
}

function Get-Pr60WebResourceRows {
    param(
        [Parameter(Mandatory)][scriptblock]$ReadRequest,
        [Parameter(Mandatory)][string]$ApiRoot,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ResourceId
    )
    $currentPath = "webresources/Microsoft.Dynamics.CRM.RetrieveUnpublishedMultiple()?%24select=webresourceid,webresourceidunique,name,content,componentstate,versionnumber&%24filter=webresourceid%20eq%20$ResourceId"
    $publishedPath = "webresources($ResourceId)?%24select=webresourceid,webresourceidunique,name,content,componentstate,versionnumber"
    $currentResponse = Invoke-Pr60Read $ReadRequest "current:$Name" "$ApiRoot$currentPath"
    $publishedResponse = Invoke-Pr60Read $ReadRequest "published:$Name" "$ApiRoot$publishedPath"
    $currentRows = @($currentResponse.Json.value | Where-Object {
        [string]$_.webresourceid -ieq $ResourceId -and [string]$_.name -ceq $Name
    })
    $published = $publishedResponse.Json
    if ($currentRows.Count -ne 1 -or $null -eq $published -or
        [string]$published.webresourceid -ine $ResourceId -or
        [string]$published.name -cne $Name) {
        throw "PR60_RESOURCE_MISSING_OR_AMBIGUOUS:$Name"
    }
    $current = $currentRows[0]
    foreach ($row in @($current, $published)) {
        $parsed = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$row.webresourceidunique, [ref]$parsed) -or
            [int]$row.componentstate -ne 0 -or
            [string]::IsNullOrWhiteSpace([string]$row.versionnumber)) {
            throw "PR60_RESOURCE_STATE_INVALID:$Name"
        }
    }
    $currentBytes = [Convert]::FromBase64String([string]$current.content)
    $publishedBytes = [Convert]::FromBase64String([string]$published.content)
    if ($currentBytes.Length -eq 0 -or $publishedBytes.Length -eq 0) {
        throw "PR60_RESOURCE_CONTENT_MISSING:$Name"
    }
    [pscustomobject]@{
        Current = $current
        Published = $published
        CurrentBytes = $currentBytes
        PublishedBytes = $publishedBytes
        CurrentHash = Get-Pr60Sha256 $currentBytes
        PublishedHash = Get-Pr60Sha256 $publishedBytes
        CurrentETag = if (-not [string]::IsNullOrWhiteSpace(
                [string]$currentResponse.Headers['ETag'])) {
            [string]$currentResponse.Headers['ETag']
        } else {
            [string]$current.'@odata.etag'
        }
        PublishedETag = if (-not [string]::IsNullOrWhiteSpace(
                [string]$publishedResponse.Headers['ETag'])) {
            [string]$publishedResponse.Headers['ETag']
        } else {
            [string]$published.'@odata.etag'
        }
    }
}

function Invoke-CandidateConsolePr60BaselineCollection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Profile,
        [Parameter(Mandatory)][string]$ProfilePath,
        [Parameter(Mandatory)][string]$StagePath,
        [Parameter(Mandatory)][object]$Target,
        [Parameter(Mandatory)][string]$TargetIdentitySha256,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$OutputDirectory,
        [Parameter(Mandatory)][scriptblock]$ReadRequest
    )
    Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleReleaseManifest.psm1') -Force
    Assert-CandidateConsolePr60SourcePins -Manifest $Profile
    if ($Profile.deploymentEligible -ne $false -or
        [string]$Profile.status -cne 'SOURCE_PINNED_BLOCKED' -or
        [string]$TargetIdentitySha256 -cnotmatch '^[0-9a-f]{64}$') {
        throw 'PR60_COLLECTION_PROFILE_OR_TARGET_EVIDENCE_INVALID'
    }
    $stage = Test-CandidateConsolePr60Stage -StagePath $StagePath -StageManifest $Profile.stage
    $profileHash = (Get-FileHash -LiteralPath $ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $targetRequired = @(
        'environmentName', 'environmentId', 'organizationUrl', 'organizationId',
        'appUniqueName', 'appId', 'solutionUniqueName', 'resources'
    )
    if ([string]::Join('|', @($Target.PSObject.Properties.Name | Sort-Object -CaseSensitive)) -cne
        [string]::Join('|', @($targetRequired | Sort-Object -CaseSensitive)) -or
        [string]$Target.environmentName -cne [string]$Profile.environmentName -or
        [string]$Target.appUniqueName -cne [string]$Profile.appUniqueName -or
        [string]$Target.solutionUniqueName -cne [string]$Profile.solutionUniqueName) {
        throw 'PR60_COLLECTION_TARGET_IDENTITY_MISMATCH'
    }
    $targetUri = [Uri]([string]$Target.organizationUrl)
    if (-not $targetUri.IsAbsoluteUri -or $targetUri.Scheme -cne 'https' -or
        $targetUri.AbsolutePath -cne '/' -or $targetUri.Query -or
        $targetUri.Fragment -or $targetUri.UserInfo) {
        throw 'PR60_COLLECTION_TARGET_IDENTITY_INVALID'
    }
    $organizationId = [Guid]::Empty
    $environmentId = [Guid]::Empty
    $appId = [Guid]::Empty
    if (-not [Guid]::TryParse([string]$Target.organizationId, [ref]$organizationId) -or
        -not [Guid]::TryParse([string]$Target.environmentId, [ref]$environmentId) -or
        -not [Guid]::TryParse([string]$Target.appId, [ref]$appId)) {
        throw 'PR60_COLLECTION_TARGET_IDENTITY_INVALID'
    }
    $identityRows = @($Target.resources)
    if ($identityRows.Count -ne $script:Pr60ResourceNames.Count) {
        throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
    }
    $resourceIds = @{}
    $uniqueResourceIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    $uniqueResourceUniqueIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    foreach ($identity in $identityRows) {
        $identityPropertyNames = @($identity.PSObject.Properties.Name | Sort-Object -CaseSensitive)
        if ([string]$identity.name -cnotin $script:Pr60ResourceNames -or
            $resourceIds.ContainsKey([string]$identity.name) -or
            [string]::Join('|', $identityPropertyNames) -cne
                'name|webResourceId|webResourceIdUnique') {
            throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
        }
        $parsedIds = [System.Collections.Generic.List[string]]::new()
        foreach ($field in @('webResourceId', 'webResourceIdUnique')) {
            $parsed = [Guid]::Empty
            if (-not [Guid]::TryParse([string]$identity.$field, [ref]$parsed)) {
                throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
            }
            $parsedIds.Add($parsed.ToString())
        }
        if (-not $uniqueResourceIds.Add($parsedIds[0]) -or
            -not $uniqueResourceUniqueIds.Add($parsedIds[1])) {
            throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
        }
        $resourceIds[[string]$identity.name] = $identity
    }
    if ($resourceIds.Count -ne $script:Pr60ResourceNames.Count) {
        throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
    }
    Assert-Pr60SafeExternalDirectory -Path $OutputDirectory -RepositoryRoot $RepositoryRoot

    $organizationUrl = ([string]$Target.organizationUrl).TrimEnd('/')
    $origin = [Uri]$organizationUrl
    $apiRoot = "$organizationUrl/api/data/v9.2/"
    $who = (Invoke-Pr60Read $ReadRequest 'whoami' "${apiRoot}WhoAmI").Json
    if ([string]$who.OrganizationId -ine [string]$Target.organizationId) {
        throw 'PR60_COLLECTION_ORGANIZATION_MISMATCH'
    }
    $solutionFilter = [Uri]::EscapeDataString("uniquename eq '$($Target.solutionUniqueName)'")
    $solutions = (Invoke-Pr60Read $ReadRequest 'solution' (
        "${apiRoot}solutions?%24select=solutionid,uniquename&%24filter=$solutionFilter"
    )).Json
    if (@($solutions.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.solutionUniqueName
    }).Count -ne 1) { throw 'PR60_COLLECTION_SOLUTION_MISSING_OR_AMBIGUOUS' }
    $solutionId = [string](@($solutions.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.solutionUniqueName
    })[0].solutionid)
    $appFilter = [Uri]::EscapeDataString("uniquename eq '$($Target.appUniqueName)'")
    $apps = (Invoke-Pr60Read $ReadRequest 'app' (
        "${apiRoot}appmodules?%24select=appmoduleid,uniquename,statecode&%24filter=$appFilter"
    )).Json
    $appRows = @($apps.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.appUniqueName -and
        [string]$_.appmoduleid -ieq [string]$Target.appId
    })
    if ($appRows.Count -ne 1 -or [int]$appRows[0].statecode -ne 0) {
        throw 'PR60_COLLECTION_APP_MISSING_OR_AMBIGUOUS'
    }
    $resourceEvidence = [System.Collections.Generic.List[object]]::new()
    $captures = [System.Collections.Generic.List[object]]::new()
    $byName = @{}
    $cacheBindings = @{}
    foreach ($name in $script:Pr60ResourceNames) {
        $identity = $resourceIds[$name]
        $escapedName = [Uri]::EscapeDataString($name)
        $nameFilter = [Uri]::EscapeDataString("name eq '$name'")
        $rows = (Invoke-Pr60Read $ReadRequest "identity:$name" (
            "${apiRoot}webresources?%24select=webresourceid,webresourceidunique,name&%24filter=$nameFilter"
        )).Json
        $matches = @($rows.value | Where-Object { [string]$_.name -ceq $name })
        if ($matches.Count -ne 1 -or
            [string]$matches[0].webresourceid -ine [string]$identity.webResourceId -or
            [string]$matches[0].webresourceidunique -ine [string]$identity.webResourceIdUnique) {
            throw "PR60_RESOURCE_IDENTITY_MISMATCH:$name"
        }
        $state = Get-Pr60WebResourceRows $ReadRequest $apiRoot $name `
            ([string]$identity.webResourceId)
        if ($state.CurrentHash -cne $state.PublishedHash -or
            [string]$state.Current.versionnumber -cne [string]$state.Published.versionnumber -or
            [string]::IsNullOrWhiteSpace($state.CurrentETag) -or
            [string]::IsNullOrWhiteSpace($state.PublishedETag) -or
            [string]$state.Current.webresourceidunique -ine [string]$identity.webResourceIdUnique -or
            [string]$state.Published.webresourceidunique -ine [string]$identity.webResourceIdUnique) {
            throw "PR60_DRAFT_OR_VERSION_DRIFT:$name"
        }
        $membershipFilter = [Uri]::EscapeDataString(
            "_solutionid_value eq $solutionId and objectid eq $($identity.webResourceId)"
        )
        $membership = (Invoke-Pr60Read $ReadRequest "membership:$name" (
            "${apiRoot}solutioncomponents?%24select=objectid,componenttype&%24filter=$membershipFilter"
        )).Json
        $members = @($membership.value | Where-Object {
            [int]$_.componenttype -eq 61 -and
            [string]$_.objectid -ieq [string]$identity.webResourceId
        })
        if ($members.Count -ne 1) { throw "PR60_SOLUTION_MEMBERSHIP_MISMATCH:$name" }
        $cacheKey = if ($cacheBindings.ContainsKey($name)) {
            [string]$cacheBindings[$name]
        } else {
            $state.CurrentHash.Substring(0, 12)
        }
        $servedUri = [Uri]::new($origin, "/WebResources/${name}?v=$cacheKey")
        if ($servedUri.Scheme -cne 'https' -or
            $servedUri.Authority -ine $origin.Authority -or
            $servedUri.UserInfo -or $servedUri.Fragment) {
            throw 'PR60_SERVED_RESOURCE_ORIGIN_INVALID'
        }
        $served = Invoke-Pr60Read $ReadRequest "served:$name" $servedUri.AbsoluteUri
        $servedBytes = [byte[]]$served.Bytes
        if ($servedBytes.Length -eq 0) { throw "PR60_SERVED_RESOURCE_EMPTY:$name" }
        $servedHash = Get-Pr60Sha256 $servedBytes
        if ($servedHash -cne $state.PublishedHash -or
            [string]::IsNullOrWhiteSpace([string]$served.Headers['ETag'])) {
            throw "PR60_SERVED_OR_ETAG_DRIFT:$name"
        }
        $byName[$name] = [pscustomobject]@{
            State = $state
            ServedBytes = $servedBytes
            ServedHash = $servedHash
            ServedUri = $servedUri.AbsoluteUri
            ServedETag = [string]$served.Headers['ETag']
            ServedCacheControl = [string]$served.Headers['Cache-Control']
        }
        if ($name -ceq 'os_/bso/candidate-console.html') {
            $htmlText = [Text.UTF8Encoding]::new($false, $true).GetString($servedBytes)
            foreach ($assetName in @(
                'os_/bso/candidate-console-environment.js',
                'os_/bso/candidate-console-policy.js',
                'os_/bso/candidate-console.css',
                'os_/bso/candidate-console.js'
            )) {
                $asset = [regex]::Escape($assetName.Split('/')[-1])
                $reference = [regex]::Matches(
                    $htmlText,
                    "(?i)(?:src|href)=`"$asset\?v=([0-9a-f]{12})`""
                )
                if ($reference.Count -ne 1) {
                    throw "PR60_CACHE_BINDING_INCOMPATIBLE:$assetName"
                }
                $cacheBindings[$assetName] = $reference[0].Groups[1].Value
            }
        }
        $row = [ordered]@{
            name = $name
            webResourceId = [string]$identity.webResourceId
            webResourceIdUnique = [string]$identity.webResourceIdUnique
            currentSha256 = $state.CurrentHash
            publishedSha256 = $state.PublishedHash
            servedSha256 = $servedHash
            currentVersionNumber = [string]$state.Current.versionnumber
            publishedVersionNumber = [string]$state.Published.versionnumber
            currentComponentState = [int]$state.Current.componentstate
            publishedComponentState = [int]$state.Published.componentstate
            solutionMembershipCount = $members.Count
        }
        if ($name -ceq 'os_/bso/candidate-console-environment.js') {
            $configuration = Get-Pr60Configuration $servedBytes
            if ([string]$configuration.environmentId -ine [string]$Target.environmentId -or
                [string]$configuration.organizationId -ine [string]$Target.organizationId -or
                [string]$configuration.organizationUrl.TrimEnd('/') -ine $organizationUrl -or
                [string]$configuration.mode -notin @('DEV', 'TEST', 'PROD') -or
                [string]$configuration.diagnosticsMode -notin @('OFF', 'SAFE') -or
                ($configuration.Contains('candidateOperationMode') -and
                    [string]$configuration.candidateOperationMode -cne 'SingleUserDev')) {
                throw 'PR60_CONFIGURED_ENVIRONMENT_MISMATCH'
            }
            $row.configuration = $configuration
        }
        $previousPin = @($Profile.baseline.resources | Where-Object {
            [string]$_.name -ceq $name
        })
        if ($previousPin.Count -gt 1) { throw "PR60_PROFILE_BASELINE_AMBIGUOUS:$name" }
        if ($previousPin.Count -eq 1 -and (
            $state.CurrentHash -cne [string]$previousPin[0].currentSha256 -or
            $state.PublishedHash -cne [string]$previousPin[0].publishedSha256 -or
            $servedHash -cne [string]$previousPin[0].servedSha256 -or
            [string]$state.Published.versionnumber -cne [string]$previousPin[0].publishedVersion -or
            $state.CurrentHash -cne [string]$previousPin[0].sha256
        )) {
            throw "PR60_PROFILE_BASELINE_MISMATCH:$name"
        }
        $resourceEvidence.Add([pscustomobject]$row)
        foreach ($layer in @(
            @{ Name = 'current'; Bytes = $state.CurrentBytes; ETag = $state.CurrentETag; Version = [string]$state.Current.versionnumber; Hash = $state.CurrentHash },
            @{ Name = 'published'; Bytes = $state.PublishedBytes; ETag = $state.PublishedETag; Version = [string]$state.Published.versionnumber; Hash = $state.PublishedHash },
            @{ Name = 'served'; Bytes = $servedBytes; ETag = [string]$served.Headers['ETag']; Version = $null; VersionSource = 'NOT_EXPOSED_BY_SERVED_ENDPOINT'; Hash = $servedHash }
        )) {
            $captureName = "$(([string]$identity.webResourceId).ToLowerInvariant())-$($layer.Name).bin"
            $captures.Add([pscustomobject]@{
                file = $captureName
                resource = $name
                layer = $layer.Name
                sha256 = $layer.Hash
                etag = $layer.ETag
                version = $layer.Version
                bytes = $layer.Bytes
            })
        }
    }
    foreach ($name in $script:Pr60ResourceNames) {
        $identity = $resourceIds[$name]
        $before = $byName[$name]
        $fresh = Get-Pr60WebResourceRows $ReadRequest $apiRoot $name `
            ([string]$identity.webResourceId)
        if ($fresh.CurrentHash -cne $before.State.CurrentHash -or
            $fresh.PublishedHash -cne $before.State.PublishedHash -or
            [string]$fresh.Current.versionnumber -cne [string]$before.State.Current.versionnumber -or
            [string]$fresh.Published.versionnumber -cne [string]$before.State.Published.versionnumber -or
            $fresh.CurrentETag -cne $before.State.CurrentETag -or
            $fresh.PublishedETag -cne $before.State.PublishedETag) {
            throw "PR60_RESOURCE_CHANGED_DURING_COLLECTION:$name"
        }
        $freshServed = Invoke-Pr60Read $ReadRequest "served-recheck:$name" $before.ServedUri
        $freshServedBytes = [byte[]]$freshServed.Bytes
        if ((Get-Pr60Sha256 $freshServedBytes) -cne $before.ServedHash -or
            [string]$freshServed.Headers['ETag'] -cne $before.ServedETag) {
            throw "PR60_SERVED_RESOURCE_CHANGED_DURING_COLLECTION:$name"
        }
    }
    $baseline = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
        sourceProfileSha256 = $profileHash
        stageInventorySha256 = [string]$stage.InventorySha256
        cacheSemantics = 'QUERY_STRING_IS_CACHE_BUSTER_RESOURCE_NAME_IS_AUTHORITATIVE'
        target = [ordered]@{
            environmentName = [string]$Target.environmentName
            environmentId = [string]$Target.environmentId
            organizationUrl = $organizationUrl
            organizationId = [string]$Target.organizationId
            appUniqueName = [string]$Target.appUniqueName
            solutionUniqueName = [string]$Target.solutionUniqueName
        }
        resources = @($resourceEvidence)
    }
    $record = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_UNSIGNED_BASELINE_COLLECTION'
        classification = 'UNSIGNED_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE'
        deploymentEligible = $false
        collectedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        sourceProfileSha256 = $profileHash
        stageInventorySha256 = [string]$stage.InventorySha256
        targetIdentitySha256 = $TargetIdentitySha256
        target = $baseline.target
        cacheSemantics = $baseline.cacheSemantics
        htmlCacheBindings = $cacheBindings
        resources = @($captures | ForEach-Object {
            [ordered]@{
                file = $_.file
                resource = $_.resource
                layer = $_.layer
                sha256 = $_.sha256
                etag = $_.etag
                version = $_.version
                versionSource = if ($null -eq $_.Version) {
                    'NOT_EXPOSED_BY_SERVED_ENDPOINT'
                } else {
                    'WEBRESOURCE_ROW'
                }
                correlatedPublishedVersion = if ($null -eq $_.Version) {
                    [string]$byName[$_.resource].State.Published.versionnumber
                } else { $null }
            }
        })
        reviewBaselineSha256 = $null
    }
    $utf8 = [Text.UTF8Encoding]::new($false)
    $baselineBytes = $utf8.GetBytes((ConvertTo-Json -InputObject $baseline -Depth 15) + "`n")
    $record.reviewBaselineSha256 = Get-Pr60Sha256 $baselineBytes
    $parent = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($OutputDirectory))
    $temporary = Join-Path $parent ('.pr60-collection-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temporary)
    try {
        foreach ($capture in $captures) {
            [IO.File]::WriteAllBytes((Join-Path $temporary $capture.file), $capture.bytes)
        }
        [IO.File]::WriteAllBytes((Join-Path $temporary 'installed-baseline-review-required.json'), $baselineBytes)
        $recordBytes = $utf8.GetBytes((ConvertTo-Json -InputObject $record -Depth 15) + "`n")
        [IO.File]::WriteAllBytes((Join-Path $temporary 'collection-record.json'), $recordBytes)
        [IO.Directory]::Move($temporary, [IO.Path]::GetFullPath($OutputDirectory))
    } catch {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Recurse -Force
        }
        throw
    }
    [pscustomobject]@{
        Result = 'UNSIGNED_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE'
        ResourceCount = $resourceEvidence.Count
        CaptureCount = $captures.Count
        BaselineSha256 = Get-Pr60Sha256 $baselineBytes
        ProfileSha256 = $profileHash
        StageInventorySha256 = [string]$stage.InventorySha256
        OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
        DeploymentEligible = $false
    }
}

Export-ModuleMember -Function @('Invoke-CandidateConsolePr60BaselineCollection')
