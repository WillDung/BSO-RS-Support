Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'BsoRsPathValidation.psm1') -Force

$script:Pr60DiscoveryScopeFields = @(
    'environmentName',
    'environmentId',
    'organizationUrl',
    'organizationId',
    'appUniqueName',
    'appId',
    'solutionUniqueName'
)

function Read-CandidateConsolePr60DiscoveryScope {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ScopePath,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][object]$Profile
    )

    if (-not [IO.Path]::IsPathFullyQualified($ScopePath) -or
        -not (Test-Path -LiteralPath $ScopePath -PathType Leaf)) {
        throw 'PR60_DISCOVERY_SCOPE_FILE_INVALID'
    }
    $scopeFile = ConvertTo-BsoRsCanonicalPath -Path $ScopePath
    if (Test-BsoRsPathWithinDirectory -Path $scopeFile -Directory $RepositoryRoot) {
        throw 'PR60_DISCOVERY_SCOPE_MUST_BE_OUTSIDE_REPOSITORY'
    }
    $item = Get-Item -LiteralPath $scopeFile -Force
    while ($null -ne $item) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'PR60_DISCOVERY_SCOPE_LINKED_PATH_REJECTED'
        }
        $parent = [IO.Path]::GetDirectoryName($item.FullName)
        if ([string]::IsNullOrWhiteSpace($parent) -or
            (Test-BsoRsCanonicalPathEqual -FirstPath $parent -SecondPath $item.FullName)) {
            break
        }
        $item = Get-Item -LiteralPath $parent -Force
    }

    try {
        $scope = Get-Content -LiteralPath $scopeFile -Raw | ConvertFrom-Json
    } catch {
        throw 'PR60_DISCOVERY_SCOPE_JSON_INVALID'
    }
    $actualFields = @($scope.PSObject.Properties.Name | Sort-Object -CaseSensitive)
    $expectedFields = @($script:Pr60DiscoveryScopeFields | Sort-Object -CaseSensitive)
    if ([string]::Join('|', $actualFields) -cne [string]::Join('|', $expectedFields)) {
        throw 'PR60_DISCOVERY_SCOPE_FIELDS_INVALID'
    }
    if ([string]$scope.environmentName -cne [string]$Profile.environmentName -or
        [string]$scope.appUniqueName -cne [string]$Profile.appUniqueName -or
        [string]$scope.solutionUniqueName -cne [string]$Profile.solutionUniqueName) {
        throw 'PR60_DISCOVERY_SCOPE_PROFILE_MISMATCH'
    }

    foreach ($field in @('environmentId', 'organizationId', 'appId')) {
        $parsed = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$scope.$field, [ref]$parsed) -or
            $parsed -eq [Guid]::Empty) {
            throw 'PR60_DISCOVERY_SCOPE_GUID_INVALID'
        }
        $scope.$field = $parsed.ToString()
    }

    $organizationUri = $null
    if (-not [Uri]::TryCreate([string]$scope.organizationUrl, [UriKind]::Absolute, [ref]$organizationUri) -or
        $organizationUri.Scheme -cne 'https' -or
        $organizationUri.AbsolutePath -cne '/' -or
        -not [string]::IsNullOrEmpty($organizationUri.Query) -or
        -not [string]::IsNullOrEmpty($organizationUri.Fragment) -or
        -not [string]::IsNullOrEmpty($organizationUri.UserInfo)) {
        throw 'PR60_DISCOVERY_SCOPE_ORGANIZATION_URL_INVALID'
    }
    $scope.organizationUrl = $organizationUri.AbsoluteUri.TrimEnd('/')
    [pscustomobject]@{
        Target = $scope
        ScopeSha256 = (Get-FileHash -LiteralPath $scopeFile -Algorithm SHA256).Hash.ToLowerInvariant()
        ScopePath = $scopeFile
    }
}

function Assert-CandidateConsolePr60DiscoveryOperatorContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Scope,
        [Parameter(Mandatory)][object]$PacIdentity,
        [Parameter(Mandatory)][object]$AzContext,
        [Parameter(Mandatory)][object]$TokenClaims,
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow
    )

    $targetUrl = [Uri]([string]$Scope.organizationUrl)
    $pacUrl = $null
    $pacUserId = [Guid]::Empty
    $pacOrgId = [Guid]::Empty
    $pacEnvironmentId = [Guid]::Empty
    if (-not [Uri]::TryCreate([string]$PacIdentity.OrgUrl, [UriKind]::Absolute, [ref]$pacUrl) -or
        $pacUrl.Scheme -cne 'https' -or
        $pacUrl.Authority -ine $targetUrl.Authority -or
        $pacUrl.AbsolutePath -cne '/' -or $pacUrl.Query -or $pacUrl.Fragment -or
        $pacUrl.UserInfo -or
        -not [Guid]::TryParse([string]$PacIdentity.UserId, [ref]$pacUserId) -or
        -not [Guid]::TryParse([string]$PacIdentity.OrgId, [ref]$pacOrgId) -or
        -not [Guid]::TryParse([string]$PacIdentity.EnvironmentId, [ref]$pacEnvironmentId) -or
        $pacOrgId -ne [Guid]$Scope.organizationId -or
        $pacEnvironmentId -ne [Guid]$Scope.environmentId -or
        [string]::IsNullOrWhiteSpace([string]$PacIdentity.UserEmail)) {
        throw 'PR60_DISCOVERY_PAC_IDENTITY_MISMATCH'
    }
    if ([string]$AzContext.Account.Type -cne 'User' -or
        [string]$AzContext.Account.Id -ine [string]$PacIdentity.UserEmail -or
        [string]$AzContext.Tenant.Id -ine [string]$TokenClaims.tid) {
        throw 'PR60_DISCOVERY_AZ_IDENTITY_MISMATCH'
    }
    if (($null -ne $PacIdentity.PSObject.Properties['TenantId'] -and
            [string]$PacIdentity.TenantId -ine [string]$AzContext.Tenant.Id) -or
        ($null -ne $PacIdentity.PSObject.Properties['EnvironmentName'] -and
            [string]$PacIdentity.EnvironmentName -cne [string]$Scope.environmentName)) {
        throw 'PR60_DISCOVERY_PAC_AZ_SCOPE_MISMATCH'
    }

    $tokenUser = @(
        foreach ($claimName in @('preferred_username', 'upn', 'unique_name')) {
            if ($null -ne $TokenClaims.PSObject.Properties[$claimName]) {
                [string]$TokenClaims.PSObject.Properties[$claimName].Value
            }
        }
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -First 1
    $scopes = @(([string]$TokenClaims.scp) -split '\s+' |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $expiration = 0L
    $notBefore = 0L
    $audience = $null
    if (-not [long]::TryParse([string]$TokenClaims.exp, [ref]$expiration) -or
        -not [long]::TryParse([string]$TokenClaims.nbf, [ref]$notBefore) -or
        -not [Uri]::TryCreate([string]$TokenClaims.aud, [UriKind]::Absolute, [ref]$audience) -or
        $audience.Scheme -cne 'https' -or
        $audience.Authority -ine $targetUrl.Authority -or
        $audience.AbsolutePath -cne '/' -or $audience.Query -or $audience.Fragment -or
        [string]$TokenClaims.tid -ine [string]$AzContext.Tenant.Id -or
        $null -eq $tokenUser -or
        [string]$tokenUser -ine [string]$AzContext.Account.Id -or
        $scopes.Count -ne 1 -or 'user_impersonation' -cnotin $scopes -or
        [DateTimeOffset]::FromUnixTimeSeconds($expiration) -le $Now -or
        [DateTimeOffset]::FromUnixTimeSeconds($notBefore) -gt $Now) {
        throw 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID'
    }

    $accountHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData(
            [Text.Encoding]::UTF8.GetBytes(([string]$AzContext.Account.Id).Trim().ToLowerInvariant())
        )
    ).ToLowerInvariant()
    [pscustomobject]@{
        PacUserId = $pacUserId.ToString()
        AzTenantId = [string]$AzContext.Tenant.Id
        DelegatedAccountSha256 = $accountHash
        DelegatedAudience = $audience.Authority
        DelegatedScopes = @($scopes | Sort-Object -CaseSensitive)
        TokenExpiresAtUtc = [DateTimeOffset]::FromUnixTimeSeconds($expiration).ToString('o')
    }
}

function Test-CandidateConsolePr60DiscoveryEvidence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$EvidenceDirectory,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][object]$Profile,
        [Parameter(Mandatory)][string]$ProfilePath,
        [Parameter(Mandatory)][string]$StagePath
    )
    Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleReleaseManifest.psm1') -Force
    $directory = ConvertTo-BsoRsCanonicalPath -Path $EvidenceDirectory
    if (Test-BsoRsPathWithinDirectory -Path $directory -Directory $RepositoryRoot) {
        throw 'PR60_DISCOVERY_EVIDENCE_MUST_BE_OUTSIDE_REPOSITORY'
    }
    $currentPath = $directory
    while ($currentPath) {
        $pathItem = Get-Item -LiteralPath $currentPath -Force -ErrorAction Stop
        if (($pathItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'PR60_DISCOVERY_EVIDENCE_LINKED_PATH_REJECTED'
        }
        $parentPath = [IO.Path]::GetDirectoryName($pathItem.FullName)
        if ([string]::IsNullOrWhiteSpace($parentPath) -or
            (Test-BsoRsCanonicalPathEqual -FirstPath $parentPath -SecondPath $pathItem.FullName)) {
            break
        }
        $currentPath = $parentPath
    }
    $evidencePath = Join-Path $directory 'discovery-evidence.json'
    if (-not (Test-Path -LiteralPath $evidencePath -PathType Leaf)) {
        throw 'PR60_DISCOVERY_EVIDENCE_MISSING'
    }
    if ((Get-Item -LiteralPath $evidencePath -Force).Attributes -band
        [IO.FileAttributes]::ReparsePoint) {
        throw 'PR60_DISCOVERY_EVIDENCE_LINKED_PATH_REJECTED'
    }
    $item = Get-Item -LiteralPath $directory -Force
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw 'PR60_DISCOVERY_EVIDENCE_LINKED_PATH_REJECTED'
    }
    $evidence = Get-Content -LiteralPath $evidencePath -Raw | ConvertFrom-Json
    $expectedPurpose = 'CANDIDATE_CONSOLE_PR60_READ_ONLY_DISCOVERY'
    $evidenceSchemaVersion = [int]$evidence.schemaVersion
    if ($evidenceSchemaVersion -notin @(1, 2) -or
        [string]$evidence.purpose -cne $expectedPurpose -or
        [string]$evidence.classification -cne 'UNSIGNED_DISCOVERY_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE' -or
        $evidence.deploymentEligible -ne $false -or
        $evidence.applyAuthorized -ne $false -or
        [string]$evidence.sourceProfileSha256 -cne
            (Get-FileHash -LiteralPath $ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant() -or
        [string]$evidence.stageInventorySha256 -cne
            [string](Test-CandidateConsolePr60Stage -StagePath $StagePath -StageManifest $Profile.stage).InventorySha256 -or
        [string]$evidence.scopeFileSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$evidence.operatorIdentity.pacUserId -cnotmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$evidence.operatorIdentity.whoAmIUserId -ine [string]$evidence.operatorIdentity.pacUserId -or
        [string]$evidence.operatorIdentity.azTenantId -cnotmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$evidence.operatorIdentity.delegatedAccountSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [int]$evidence.appSolutionMembershipCount -ne 1 -or
        [int]$evidence.transport.nonGetRequestCount -ne 0 -or
        $evidence.transport.redirectsAllowed -ne $false -or
        $evidence.transport.retriesAllowed -ne $false -or
        [int]$evidence.transport.resourceRecheckCount -ne 6) {
        throw 'PR60_DISCOVERY_EVIDENCE_INVALID'
    }
    $targetFields = @($evidence.target.PSObject.Properties.Name | Sort-Object -CaseSensitive)
    if ([string]::Join('|', $targetFields) -cne
        'appId|appUniqueName|environmentId|environmentName|organizationId|organizationUrl|solutionUniqueName' -or
        [string]$evidence.target.environmentName -cne [string]$Profile.environmentName -or
        [string]$evidence.target.appUniqueName -cne [string]$Profile.appUniqueName -or
        [string]$evidence.target.solutionUniqueName -cne [string]$Profile.solutionUniqueName) {
        throw 'PR60_DISCOVERY_EVIDENCE_TARGET_INVALID'
    }
    foreach ($field in @('environmentId', 'organizationId', 'appId')) {
        $parsed = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$evidence.target.$field, [ref]$parsed) -or
            $parsed -eq [Guid]::Empty) {
            throw 'PR60_DISCOVERY_EVIDENCE_TARGET_INVALID'
        }
    }
    $targetUri = $null
    if (-not [Uri]::TryCreate([string]$evidence.target.organizationUrl, [UriKind]::Absolute, [ref]$targetUri) -or
        $targetUri.Scheme -cne 'https' -or $targetUri.AbsolutePath -cne '/' -or
        $targetUri.Query -or $targetUri.Fragment -or $targetUri.UserInfo) {
        throw 'PR60_DISCOVERY_EVIDENCE_TARGET_INVALID'
    }
    $collectedAt = [DateTimeOffset]::MinValue
    $tokenExpiry = [DateTimeOffset]::MinValue
    if (-not [DateTimeOffset]::TryParse([string]$evidence.collectedAtUtc, [ref]$collectedAt) -or
        -not [DateTimeOffset]::TryParse(
            [string]$evidence.operatorIdentity.tokenExpiresAtUtc,
            [ref]$tokenExpiry
        ) -or $tokenExpiry -le $collectedAt -or
        [string]$evidence.operatorIdentity.delegatedAudience -ine $targetUri.Authority -or
        [string]::Join('|', @($evidence.operatorIdentity.delegatedScopes)) -cne
            'user_impersonation') {
        throw 'PR60_DISCOVERY_EVIDENCE_OPERATOR_IDENTITY_INVALID'
    }
    if ($evidence.transport.allowedMethod -cne 'GET' -or
        $evidence.transport.requests.Count -ne [int]$evidence.transport.requestCount -or
        @($evidence.transport.requests | Where-Object {
            $_.method -cne 'GET' -or [int]$_.statusCode -lt 200 -or [int]$_.statusCode -ge 300
        }).Count -gt 0 -or
        @($evidence.transport.requests | Where-Object { $_.kind -ceq 'whoami' }).Count -ne 1 -or
        @($evidence.transport.requests | Where-Object { $_.kind -ceq 'solution' }).Count -ne 1 -or
        @($evidence.transport.requests | Where-Object { $_.kind -ceq 'app' }).Count -ne 1) {
        throw 'PR60_DISCOVERY_TRANSPORT_EVIDENCE_INVALID'
    }
    $expectedResourceNames = @(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console-availability.js',
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    )
    $resourceNames = @($evidence.resources | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    if ($evidence.resources.Count -ne 6 -or
        [string]::Join('|', $resourceNames) -cne
            [string]::Join('|', @($expectedResourceNames | Sort-Object -CaseSensitive)) -or
        $evidence.captures.Count -ne 18) {
        throw 'PR60_DISCOVERY_EVIDENCE_RESOURCE_SET_INVALID'
    }
    $expectedFiles = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    [void]$expectedFiles.Add('discovery-evidence.json')
    $captureKeys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $captureByKey = @{}
    foreach ($capture in $evidence.captures) {
        if ([string]$capture.file -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}-(current|published|served)\.bin$' -or
            [string]$capture.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]$capture.resource -cnotin $expectedResourceNames -or
            [string]$capture.layer -cnotin @('current', 'published', 'served') -or
            -not $captureKeys.Add("$($capture.resource)|$($capture.layer)")) {
            throw 'PR60_DISCOVERY_EVIDENCE_CAPTURE_INVALID'
        }
        $capturePath = Join-Path $directory ([string]$capture.file)
        if (-not (Test-Path -LiteralPath $capturePath -PathType Leaf) -or
            (Get-Item -LiteralPath $capturePath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'PR60_DISCOVERY_EVIDENCE_CAPTURE_MISSING'
        }
        $hash = (Get-FileHash -LiteralPath $capturePath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($hash -cne [string]$capture.sha256) { throw 'PR60_DISCOVERY_EVIDENCE_CAPTURE_HASH_MISMATCH' }
        $captureByKey["$($capture.resource)|$($capture.layer)"] = $capture
        [void]$expectedFiles.Add([string]$capture.file)
    }
    $resourceIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $resourceUniqueIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($resource in $evidence.resources) {
        $name = [string]$resource.name
        $resourceId = [Guid]::Empty
        $uniqueId = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$resource.webResourceId, [ref]$resourceId) -or
            -not [Guid]::TryParse([string]$resource.webResourceIdUnique, [ref]$uniqueId) -or
            $resourceId -eq [Guid]::Empty -or $uniqueId -eq [Guid]::Empty -or
            -not $resourceIds.Add($resourceId.ToString()) -or
            -not $resourceUniqueIds.Add($uniqueId.ToString()) -or
            [string]$resource.currentSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]$resource.publishedSha256 -cne [string]$resource.currentSha256 -or
            [string]$resource.servedSha256 -cne [string]$resource.currentSha256 -or
            [string]::IsNullOrWhiteSpace([string]$resource.currentETag) -or
            [string]::IsNullOrWhiteSpace([string]$resource.publishedETag) -or
            ($evidenceSchemaVersion -eq 1 -and
                [string]::IsNullOrWhiteSpace([string]$resource.servedETag)) -or
            ($evidenceSchemaVersion -eq 2 -and (
                $resource.currentRowETagPresent -isnot [bool] -or
                -not $resource.currentRowETagPresent -or
                $resource.publishedRowETagPresent -isnot [bool] -or
                -not $resource.publishedRowETagPresent -or
                $resource.servedHttpETagPresent -isnot [bool] -or
                [string]$resource.servedHttpETagStatus -cne $(if (
                    $resource.servedHttpETagPresent
                ) { 'AVAILABLE' } else { 'UNAVAILABLE' }) -or
                ($resource.servedHttpETagPresent -and
                    [string]::IsNullOrWhiteSpace([string]$resource.servedETag)) -or
                (-not $resource.servedHttpETagPresent -and
                    $null -ne $resource.servedETag)
            )) -or
            [string]::IsNullOrWhiteSpace([string]$resource.currentVersionNumber) -or
            [string]$resource.currentVersionNumber -cne [string]$resource.publishedVersionNumber -or
            [int]$resource.currentComponentState -ne 0 -or
            [int]$resource.publishedComponentState -ne 0 -or
            [int]$resource.solutionMembershipCount -ne 1) {
            throw 'PR60_DISCOVERY_EVIDENCE_RESOURCE_INVALID'
        }
        foreach ($layer in @('current', 'published', 'served')) {
            $capture = $captureByKey["$name|$layer"]
            $expectedHash = switch ($layer) {
                'current' { [string]$resource.currentSha256 }
                'published' { [string]$resource.publishedSha256 }
                'served' { [string]$resource.servedSha256 }
            }
            $expectedEtag = switch ($layer) {
                'current' { [string]$resource.currentETag }
                'published' { [string]$resource.publishedETag }
                'served' { [string]$resource.servedETag }
            }
            if ($null -eq $capture -or [string]$capture.sha256 -cne $expectedHash -or
                [string]$capture.etag -cne $expectedEtag) {
                throw 'PR60_DISCOVERY_EVIDENCE_CAPTURE_BINDING_INVALID'
            }
            if ($evidenceSchemaVersion -eq 2) {
                $expectedETagStatus = if ([string]::IsNullOrWhiteSpace([string]$expectedEtag)) {
                    'UNAVAILABLE'
                } else {
                    'PRESENT'
                }
                if ([string]$capture.etagStatus -cne $expectedETagStatus) {
                    throw 'PR60_DISCOVERY_EVIDENCE_CAPTURE_BINDING_INVALID'
                }
            }
            if ($layer -ceq 'served') {
                if ($null -ne $capture.version -or
                    $capture.versionSource -cne 'NOT_EXPOSED_BY_SERVED_ENDPOINT' -or
                    [string]$capture.correlatedPublishedVersion -cne
                        [string]$resource.publishedVersionNumber) {
                    throw 'PR60_DISCOVERY_EVIDENCE_SERVED_VERSION_INVALID'
                }
            } elseif ([string]$capture.version -cne [string]$resource.currentVersionNumber -or
                $capture.versionSource -cne 'WEBRESOURCE_ROW') {
                throw 'PR60_DISCOVERY_EVIDENCE_ROW_VERSION_INVALID'
            }
        }
        if ($name -ceq 'os_/bso/candidate-console-environment.js') {
            $configuration = $resource.configuration
            if ($null -eq $configuration -or
                [string]$configuration.environmentId -ine [string]$evidence.target.environmentId -or
                [string]$configuration.organizationId -ine [string]$evidence.target.organizationId -or
                [string]$configuration.organizationUrl.TrimEnd('/') -ine
                    [string]$evidence.target.organizationUrl.TrimEnd('/') -or
                [string]$configuration.mode -notin @('DEV', 'TEST', 'PROD') -or
                [string]$configuration.diagnosticsMode -notin @('OFF', 'SAFE')) {
                throw 'PR60_DISCOVERY_EVIDENCE_CONFIGURATION_INVALID'
            }
        } elseif ($null -ne $resource.configuration) {
            throw 'PR60_DISCOVERY_EVIDENCE_CONFIGURATION_INVALID'
        }
    }
    $htmlCapture = $captureByKey['os_/bso/candidate-console.html|served']
    if ($null -eq $htmlCapture) { throw 'PR60_DISCOVERY_EVIDENCE_CACHE_BINDINGS_INVALID' }
    $htmlBytes = [IO.File]::ReadAllBytes((Join-Path $directory ([string]$htmlCapture.file)))
    $htmlText = [Text.UTF8Encoding]::new($false, $true).GetString($htmlBytes)
    $expectedCacheNames = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    )
    $cacheNames = @($evidence.htmlCacheBindings.PSObject.Properties.Name | Sort-Object -CaseSensitive)
    if ([string]::Join('|', $cacheNames) -cne
        [string]::Join('|', @($expectedCacheNames | Sort-Object -CaseSensitive))) {
        throw 'PR60_DISCOVERY_EVIDENCE_CACHE_BINDINGS_INVALID'
    }
    foreach ($cacheName in $expectedCacheNames) {
        $asset = [regex]::Escape($cacheName.Split('/')[-1])
        $references = [regex]::Matches(
            $htmlText,
            "(?i)(?:src|href)=`"$asset\?v=([0-9a-f]{12})`""
        )
        if ([string]$evidence.htmlCacheBindings.$cacheName -cnotmatch '^[0-9a-f]{12}$' -or
            $references.Count -ne 1 -or
            $references[0].Groups[1].Value -cne [string]$evidence.htmlCacheBindings.$cacheName) {
            throw 'PR60_DISCOVERY_EVIDENCE_CACHE_BINDINGS_INVALID'
        }
    }
    $expectedKinds = @('whoami', 'solution', 'app', 'app-membership')
    foreach ($resourceName in $expectedResourceNames) {
        $expectedKinds += @(
            "identity:$resourceName",
            "current:$resourceName",
            "current:$resourceName",
            "published:$resourceName",
            "published:$resourceName",
            "membership:$resourceName",
            "served:$resourceName",
            "served-recheck:$resourceName"
        )
    }
    $actualKinds = @($evidence.transport.requests | ForEach-Object { [string]$_.kind } |
        Sort-Object -CaseSensitive)
    if ([string]::Join('|', $actualKinds) -cne
        [string]::Join('|', @($expectedKinds | Sort-Object -CaseSensitive))) {
        throw 'PR60_DISCOVERY_TRANSPORT_ALLOWLIST_INVALID'
    }
    $allEntries = @(Get-ChildItem -LiteralPath $directory -Force -Recurse)
    if (@($allEntries | Where-Object { $_.PSIsContainer }).Count -gt 0) {
        throw 'PR60_DISCOVERY_EVIDENCE_FILE_SET_INVALID'
    }
    $actualFiles = @($allEntries | Where-Object { -not $_.PSIsContainer } |
        ForEach-Object { $_.Name } | Sort-Object -CaseSensitive)
    $expectedFileNames = @($expectedFiles | Sort-Object -CaseSensitive)
    if ([string]::Join('|', $actualFiles) -cne [string]::Join('|', $expectedFileNames) -or
        (Test-Path -LiteralPath (Join-Path $directory 'installed-baseline-review-required.json')) -or
        (Test-Path -LiteralPath (Join-Path $directory 'target-identity.json.p7s'))) {
        throw 'PR60_DISCOVERY_EVIDENCE_FILE_SET_INVALID'
    }
    [pscustomobject]@{
        Result = 'UNSIGNED_DISCOVERY_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE'
        ResourceCount = 6
        CaptureCount = 18
        EvidenceSha256 = (Get-FileHash -LiteralPath $evidencePath -Algorithm SHA256).Hash.ToLowerInvariant()
        StageInventorySha256 = [string]$evidence.stageInventorySha256
        DeploymentEligible = $false
    }
}

Export-ModuleMember -Function @(
    'Read-CandidateConsolePr60DiscoveryScope',
    'Assert-CandidateConsolePr60DiscoveryOperatorContext',
    'Test-CandidateConsolePr60DiscoveryEvidence'
)
