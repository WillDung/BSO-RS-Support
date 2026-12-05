Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot 'BsoRsPathValidation.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleEnvironmentConfiguration.psm1') -Force

$script:Pr60ResourceNames = @(
    'os_/bso/candidate-console.html',
    'os_/bso/candidate-console-availability.js',
    'os_/bso/candidate-console-environment.js',
    'os_/bso/candidate-console-policy.js',
    'os_/bso/candidate-console.css',
    'os_/bso/candidate-console.js'
)

function Get-Pr60Sha256 {
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function ConvertTo-CandidateConsolePr60ReadResponse {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$HttpResponse,
        [Parameter(Mandatory)][string]$RequestKind,
        [switch]$WebResource
    )
    $statusCode = 0
    if (-not [int]::TryParse([string]$HttpResponse.StatusCode, [ref]$statusCode) -or
        $statusCode -lt 100 -or $statusCode -gt 599) {
        throw "PR60_READ_RESPONSE_STATUS_INVALID:$RequestKind"
    }
    $result = [ordered]@{
        StatusCode = $statusCode
        Headers = $HttpResponse.Headers
        Bytes = [byte[]]@()
        Json = $null
        ErrorCode = $null
        CorrelationId = $null
    }
    if ($WebResource) {
        try {
            $result.Bytes = [byte[]]$HttpResponse.RawContentStream.ToArray()
        } catch {
            if ($statusCode -ge 200 -and $statusCode -lt 300) {
                throw "PR60_READ_BYTES_INVALID:$RequestKind"
            }
        }
    } elseif (-not [string]::IsNullOrWhiteSpace([string]$HttpResponse.Content)) {
        $json = $null
        try { $json = [string]$HttpResponse.Content | ConvertFrom-Json } catch {}
        if ($statusCode -ge 200 -and $statusCode -lt 300) {
            if ($null -eq $json) {
                throw "PR60_READ_JSON_INVALID:$RequestKind"
            }
            $result.Json = $json
        } elseif ($null -ne $json -and
            $null -ne $json.PSObject.Properties['error'] -and
            $null -ne $json.error -and
            $null -ne $json.error.PSObject.Properties['code'] -and
            [string]$json.error.code -cmatch '^0x[0-9A-Fa-f]{8}$') {
            $result.ErrorCode = [string]$json.error.code
        }
    }
    if ($statusCode -lt 200 -or $statusCode -ge 300) {
        foreach ($headerName in @('x-ms-service-request-id', 'REQ_ID')) {
            $headerValue = [string]$HttpResponse.Headers[$headerName]
            $correlationId = [Guid]::Empty
            if ([Guid]::TryParse($headerValue, [ref]$correlationId) -and
                $correlationId -ne [Guid]::Empty) {
                $result.CorrelationId = $correlationId.ToString('D')
                break
            }
        }
    }
    [pscustomobject]$result
}

function Assert-Pr60SafeExternalDirectory {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$RepositoryRoot
    )
    $fullPath = ConvertTo-BsoRsCanonicalPath -Path $Path
    if (Test-BsoRsPathWithinDirectory -Path $fullPath -Directory $RepositoryRoot) {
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

function Get-Pr60HeaderValue {
    param(
        [AllowNull()][object]$Headers,
        [Parameter(Mandatory)][string]$Name
    )
    if ($null -eq $Headers) { return $null }
    try { $value = $Headers[$Name] } catch { return $null }
    if ($null -eq $value) { return $null }
    [string]::Join(',', @($value | ForEach-Object { [string]$_ }))
}

function Get-Pr60HeaderClassification {
    param([AllowNull()][object]$Headers)
    $headersAvailable = $null -ne $Headers
    $contentType = Get-Pr60HeaderValue -Headers $Headers -Name 'Content-Type'
    $mimeType = if ([string]::IsNullOrWhiteSpace($contentType)) {
        ''
    } else {
        ($contentType -split ';', 2)[0].Trim().ToLowerInvariant()
    }
    $contentTypeClass = if (-not $headersAvailable) {
        'UNAVAILABLE'
    } else {
        switch -Exact ($mimeType) {
            'text/html' { 'HTML' }
            'text/css' { 'CSS' }
            { $_ -in @('application/javascript', 'text/javascript', 'application/ecmascript', 'text/ecmascript') } {
                'JAVASCRIPT'
            }
            'application/json' { 'JSON' }
            '' { 'MISSING' }
            default { 'OTHER' }
        }
    }
    $encoding = Get-Pr60HeaderValue -Headers $Headers -Name 'Content-Encoding'
    $encodingClasses = @()
    if (-not [string]::IsNullOrWhiteSpace($encoding)) {
        $encodingClasses = @($encoding -split ',' | ForEach-Object {
            switch -Exact ($_.Trim().ToLowerInvariant()) {
                'identity' { 'IDENTITY' }
                'gzip' { 'GZIP' }
                'br' { 'BROTLI' }
                'deflate' { 'DEFLATE' }
                default { 'OTHER' }
            }
        })
    }
    $lengthValue = Get-Pr60HeaderValue -Headers $Headers -Name 'Content-Length'
    $contentLength = $null
    $parsedLength = [long]0
    if ([long]::TryParse(
            $lengthValue,
            [Globalization.NumberStyles]::None,
            [Globalization.CultureInfo]::InvariantCulture,
            [ref]$parsedLength
        ) -and $parsedLength -ge 0) {
        $contentLength = $parsedLength
    }
    [ordered]@{
        etagPresent = if (-not $headersAvailable) {
            $null
        } else {
            -not [string]::IsNullOrWhiteSpace(
                (Get-Pr60HeaderValue -Headers $Headers -Name 'ETag')
            )
        }
        contentTypeClass = $contentTypeClass
        contentEncodingHeaderPresent = if (-not $headersAvailable) {
            $null
        } else {
            -not [string]::IsNullOrWhiteSpace($encoding)
        }
        contentEncodingClasses = @($encodingClasses)
        contentLengthHeaderPresent = if (-not $headersAvailable) {
            $null
        } else {
            -not [string]::IsNullOrWhiteSpace($lengthValue)
        }
        contentLength = $contentLength
    }
}

function Write-Pr60ServedFailureDiagnostic {
    param(
        [Parameter(Mandatory)][string]$OutputDirectory,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$ProfileHash,
        [Parameter(Mandatory)][string]$StageInventoryHash,
        [Parameter(Mandatory)][string]$ResourceName,
        [Parameter(Mandatory)][string]$FailureCategory,
        [Parameter(Mandatory)][object]$State,
        [AllowNull()][object]$ServedResponse,
        [AllowNull()][AllowEmptyCollection()][byte[]]$ServedBytes,
        [AllowNull()][object]$HttpStatusCode,
        [AllowNull()][string]$PreviousServedHash,
        [AllowNull()][string]$PreviousServedETag,
        [bool]$PreviousServedETagObservationKnown = $false,
        [bool]$TransportFailure = $false
    )
    if ($ResourceName -cnotin $script:Pr60ResourceNames) {
        throw 'PR60_DIAGNOSTIC_RESOURCE_INVALID'
    }
    $servedHash = $null
    if ($null -ne $ServedBytes) { $servedHash = Get-Pr60Sha256 $ServedBytes }
    $headers = if ($null -ne $ServedResponse -and
        $null -ne $ServedResponse.PSObject.Properties['Headers']) {
        $ServedResponse.Headers
    } else { $null }
    $safeHeaderClassification = if ($null -ne $ServedResponse -and
        $null -ne $ServedResponse.PSObject.Properties['DiagnosticHeaders']) {
        $ServedResponse.DiagnosticHeaders
    } else { $null }
    $status = $null
    $parsedStatus = 0
    if ([int]::TryParse([string]$HttpStatusCode, [ref]$parsedStatus) -and
        $parsedStatus -ge 100 -and $parsedStatus -le 599) {
        $status = $parsedStatus
    } elseif ($null -ne $ServedResponse -and
        [int]::TryParse([string]$ServedResponse.StatusCode, [ref]$parsedStatus) -and
        $parsedStatus -ge 100 -and $parsedStatus -le 599) {
        $status = $parsedStatus
    }
    $etagPresent = if ($null -ne $safeHeaderClassification) {
        [bool]$safeHeaderClassification.etagPresent
    } elseif ($null -eq $headers) {
        $null
    } else {
        -not [string]::IsNullOrWhiteSpace(
            (Get-Pr60HeaderValue -Headers $headers -Name 'ETag')
        )
    }
    $headerClassification = if ($null -ne $safeHeaderClassification) {
        $safeHeaderClassification
    } else {
        Get-Pr60HeaderClassification -Headers $headers
    }
    $diagnostic = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_SERVED_FAILURE_DIAGNOSTIC'
        classification = 'LOCAL_DIAGNOSTIC_ONLY_NOT_EVIDENCE'
        deploymentEligible = $false
        applyAuthorized = $false
        observedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        sourceProfileSha256 = $ProfileHash
        stageInventorySha256 = $StageInventoryHash
        resource = $ResourceName
        failureCategory = $FailureCategory
        request = [ordered]@{
            method = 'GET'
            responseStatusCode = $status
            transportFailure = $TransportFailure
        }
        layers = [ordered]@{
            current = [ordered]@{
                byteLength = [long]$State.CurrentBytes.Length
                sha256 = [string]$State.CurrentHash
                rowETagPresent = -not [string]::IsNullOrWhiteSpace([string]$State.CurrentETag)
                responseStatusCode = [int]$State.CurrentStatusCode
            }
            published = [ordered]@{
                byteLength = [long]$State.PublishedBytes.Length
                sha256 = [string]$State.PublishedHash
                rowETagPresent = -not [string]::IsNullOrWhiteSpace([string]$State.PublishedETag)
                responseStatusCode = [int]$State.PublishedStatusCode
            }
            served = [ordered]@{
                byteLength = if ($null -eq $ServedBytes) { $null } else { [long]$ServedBytes.Length }
                sha256 = $servedHash
                httpETagPresent = $etagPresent
                responseStatusCode = $status
                headers = $headerClassification
            }
        }
        comparisons = [ordered]@{
            servedBytesMatchCurrent = if ($null -eq $servedHash) {
                $null
            } else {
                $servedHash -ceq [string]$State.CurrentHash
            }
            servedBytesMatchPublished = if ($null -eq $servedHash) {
                $null
            } else {
                $servedHash -ceq [string]$State.PublishedHash
            }
            servedHttpETagPresent = $etagPresent
            servedBytesMatchPreviousObservation = if ([string]::IsNullOrWhiteSpace($PreviousServedHash) -or
                $null -eq $servedHash) {
                $null
            } else {
                $servedHash -ceq $PreviousServedHash
            }
            servedHttpETagMatchesPreviousObservation = if (
                -not $PreviousServedETagObservationKnown -or $null -eq $etagPresent
            ) {
                $null
            } elseif ([string]::IsNullOrWhiteSpace($PreviousServedETag)) {
                -not $etagPresent
            } elseif (-not $etagPresent) {
                $false
            } else {
                [string](Get-Pr60HeaderValue -Headers $headers -Name 'ETag') -ceq $PreviousServedETag
            }
        }
    }
    $diagnosticBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $diagnostic -Depth 10) + "`n"
    )
    if ($diagnosticBytes.Length -gt 16384) {
        throw 'PR60_DIAGNOSTIC_SIZE_LIMIT_EXCEEDED'
    }
    $diagnosticPath = [IO.Path]::GetFullPath($OutputDirectory) + '.served-diagnostic.json'
    Assert-Pr60SafeExternalDirectory -Path $diagnosticPath -RepositoryRoot $RepositoryRoot
    $parent = [IO.Path]::GetDirectoryName($diagnosticPath)
    $temporary = Join-Path $parent ('.pr60-served-diagnostic-' + [guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllBytes($temporary, $diagnosticBytes)
        [IO.File]::Move($temporary, $diagnosticPath)
    } finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Force
        }
    }
}

function Write-Pr60ConfigurationFailureDiagnostic {
    param(
        [Parameter(Mandatory)][string]$OutputDirectory,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$ProfileHash,
        [Parameter(Mandatory)][string]$StageInventoryHash,
        [Parameter(Mandatory)][object]$State,
        [Parameter(Mandatory)][object]$ServedResponse,
        [Parameter(Mandatory)][byte[]]$ServedBytes,
        [Parameter(Mandatory)][System.Exception]$Exception
    )
    $diagnostic = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_CONFIGURATION_FAILURE_DIAGNOSTIC'
        classification = 'LOCAL_DIAGNOSTIC_ONLY_NOT_EVIDENCE'
        deploymentEligible = $false
        applyAuthorized = $false
        observedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        sourceProfileSha256 = $ProfileHash
        stageInventorySha256 = $StageInventoryHash
        configuration = Get-BsoRsCandidateConsoleConfigurationFailureDiagnostic `
            -Exception $Exception
        layers = [ordered]@{
            current = [ordered]@{
                statusCode = [int]$State.CurrentStatusCode
                byteLength = [long]$State.CurrentBytes.Length
                sha256 = [string]$State.CurrentHash
            }
            published = [ordered]@{
                statusCode = [int]$State.PublishedStatusCode
                byteLength = [long]$State.PublishedBytes.Length
                sha256 = [string]$State.PublishedHash
            }
            served = [ordered]@{
                statusCode = [int]$ServedResponse.StatusCode
                byteLength = [long]$ServedBytes.Length
                sha256 = Get-Pr60Sha256 $ServedBytes
            }
        }
    }
    $diagnosticBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $diagnostic -Depth 10) + "`n"
    )
    if ($diagnosticBytes.Length -gt 16384) {
        throw 'PR60_DIAGNOSTIC_SIZE_LIMIT_EXCEEDED'
    }
    $diagnosticPath = [IO.Path]::GetFullPath($OutputDirectory) +
        '.configuration-diagnostic.json'
    Assert-Pr60SafeExternalDirectory -Path $diagnosticPath -RepositoryRoot $RepositoryRoot
    $parent = [IO.Path]::GetDirectoryName($diagnosticPath)
    $temporary = Join-Path $parent ('.pr60-configuration-diagnostic-' +
        [guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllBytes($temporary, $diagnosticBytes)
        [IO.File]::Move($temporary, $diagnosticPath)
    } finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Force
        }
    }
}

function Invoke-Pr60Read {
    param(
        [Parameter(Mandatory)][scriptblock]$ReadRequest,
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Uri,
        [System.Collections.Generic.List[object]]$RequestAudit
    )
    $request = [pscustomobject]@{ Method = 'GET'; Kind = $Kind; Uri = $Uri }
    $response = & $ReadRequest $request
    if ($null -eq $response) {
        throw "PR60_READ_FAILED:$Kind:NO_RESPONSE"
    }
    $statusCode = 0
    if (-not [int]::TryParse([string]$response.StatusCode, [ref]$statusCode) -or
        $statusCode -lt 100 -or $statusCode -gt 599) {
        throw "PR60_READ_FAILED:$Kind:INVALID_STATUS"
    }
    if ($statusCode -lt 200 -or $statusCode -ge 300) {
        $diagnostic = "PR60_READ_FAILED:${Kind}:HTTP_$statusCode"
        $errorCode = if ($null -ne $response.PSObject.Properties['ErrorCode']) {
            [string]$response.ErrorCode
        } else { '' }
        if ($errorCode -cmatch '^0x[0-9A-Fa-f]{8}$') {
            $diagnostic += ":CODE_$($errorCode.ToLowerInvariant())"
        }
        $correlationId = [Guid]::Empty
        $correlationValue = if ($null -ne $response.PSObject.Properties['CorrelationId']) {
            [string]$response.CorrelationId
        } else { '' }
        if ([Guid]::TryParse($correlationValue, [ref]$correlationId) -and
            $correlationId -ne [Guid]::Empty) {
            $diagnostic += ":CORRELATION_$($correlationId.ToString('D'))"
        }
        $failure = [InvalidOperationException]::new($diagnostic)
        $failure.Data['Pr60Response'] = [pscustomobject]@{
            StatusCode = $statusCode
            DiagnosticHeaders = Get-Pr60HeaderClassification -Headers $response.Headers
        }
        throw $failure
    }
    if ($null -ne $RequestAudit) {
        $RequestAudit.Add([pscustomobject]@{
            method = 'GET'
            kind = $Kind
            statusCode = [int]$response.StatusCode
        })
    }
    $response
}

function Get-Pr60Configuration {
    param(
        [Parameter(Mandatory)][byte[]]$Bytes,
        [Parameter(Mandatory)][string]$EnvironmentId,
        [Parameter(Mandatory)][string]$OrganizationId,
        [Parameter(Mandatory)][string]$OrganizationUrl
    )
    ConvertFrom-BsoRsCandidateConsoleConfiguration `
        -Bytes $Bytes `
        -ExpectedEnvironmentId $EnvironmentId `
        -ExpectedOrganizationId $OrganizationId `
        -ExpectedOrganizationUrl $OrganizationUrl
}

function Get-Pr60WebResourceRows {
    param(
        [Parameter(Mandatory)][scriptblock]$ReadRequest,
        [Parameter(Mandatory)][string]$ApiRoot,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ResourceId,
        [System.Collections.Generic.List[object]]$RequestAudit
    )
    $currentPath = "webresourceset/Microsoft.Dynamics.CRM.RetrieveUnpublishedMultiple()?%24select=webresourceid,webresourceidunique,name,content,componentstate,versionnumber&%24filter=webresourceid%20eq%20$ResourceId"
    $publishedPath = "webresourceset($ResourceId)?%24select=webresourceid,webresourceidunique,name,content,componentstate,versionnumber"
    $currentResponse = Invoke-Pr60Read $ReadRequest "current:$Name" `
        "$ApiRoot$currentPath" $RequestAudit
    $publishedResponse = Invoke-Pr60Read $ReadRequest "published:$Name" `
        "$ApiRoot$publishedPath" $RequestAudit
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
        CurrentStatusCode = [int]$currentResponse.StatusCode
        PublishedStatusCode = [int]$publishedResponse.StatusCode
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
        [Parameter(Mandatory)][scriptblock]$ReadRequest,
        [switch]$DiscoveryOnly,
        [object]$OperatorIdentity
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
        'appUniqueName', 'appId', 'solutionUniqueName'
    )
    if (-not $DiscoveryOnly) { $targetRequired += 'resources' }
    if ([string]::Join('|', @($Target.PSObject.Properties.Name | Sort-Object -CaseSensitive)) -cne
        [string]::Join('|', @($targetRequired | Sort-Object -CaseSensitive)) -or
        [string]$Target.environmentName -cne [string]$Profile.environmentName -or
        [string]$Target.appUniqueName -cne [string]$Profile.appUniqueName -or
        [string]$Target.solutionUniqueName -cne [string]$Profile.solutionUniqueName) {
        if ($DiscoveryOnly) { throw 'PR60_DISCOVERY_SCOPE_PROFILE_MISMATCH' }
        throw 'PR60_COLLECTION_TARGET_IDENTITY_MISMATCH'
    }
    if ($DiscoveryOnly -and ($null -eq $OperatorIdentity -or
        [string]$OperatorIdentity.pacUserId -cnotmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$OperatorIdentity.azTenantId -cnotmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$OperatorIdentity.delegatedAccountSha256 -cnotmatch '^[0-9a-f]{64}$')) {
        throw 'PR60_DISCOVERY_OPERATOR_IDENTITY_REQUIRED'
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
    $resourceIds = @{}
    $uniqueResourceIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    $uniqueResourceUniqueIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    if (-not $DiscoveryOnly) {
        $identityRows = @($Target.resources)
        if ($identityRows.Count -ne $script:Pr60ResourceNames.Count) {
            throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
        }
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
    } elseif ($null -eq $OperatorIdentity) {
        throw 'PR60_COLLECTION_TARGET_RESOURCE_IDENTITY_INVALID'
    }
    Assert-Pr60SafeExternalDirectory -Path $OutputDirectory -RepositoryRoot $RepositoryRoot

    $organizationUrl = ([string]$Target.organizationUrl).TrimEnd('/')
    $origin = [Uri]$organizationUrl
    $apiRoot = "$organizationUrl/api/data/v9.2/"
    $requestAudit = [System.Collections.Generic.List[object]]::new()
    $who = (Invoke-Pr60Read $ReadRequest 'whoami' "${apiRoot}WhoAmI" `
        $requestAudit).Json
    if ([string]$who.OrganizationId -ine [string]$Target.organizationId) {
        throw 'PR60_COLLECTION_ORGANIZATION_MISMATCH'
    }
    if ($DiscoveryOnly -and
        [string]$who.UserId -ine [string]$OperatorIdentity.pacUserId) {
        throw 'PR60_DISCOVERY_WHOAMI_USER_MISMATCH'
    }
    $solutionFilter = [Uri]::EscapeDataString("uniquename eq '$($Target.solutionUniqueName)'")
    $solutions = (Invoke-Pr60Read $ReadRequest 'solution' (
        "${apiRoot}solutions?%24select=solutionid,uniquename&%24filter=$solutionFilter"
    ) $requestAudit).Json
    if (@($solutions.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.solutionUniqueName
    }).Count -ne 1) { throw 'PR60_COLLECTION_SOLUTION_MISSING_OR_AMBIGUOUS' }
    $solutionId = [string](@($solutions.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.solutionUniqueName
    })[0].solutionid)
    $solutionGuid = [Guid]::Empty
    if (-not [Guid]::TryParse($solutionId, [ref]$solutionGuid) -or
        $solutionGuid -eq [Guid]::Empty) {
        throw 'PR60_COLLECTION_SOLUTION_ID_INVALID'
    }
    $appFilter = [Uri]::EscapeDataString("uniquename eq '$($Target.appUniqueName)'")
    $apps = (Invoke-Pr60Read $ReadRequest 'app' (
        "${apiRoot}appmodules?%24select=appmoduleid,uniquename,statecode&%24filter=$appFilter"
    ) $requestAudit).Json
    $appRows = @($apps.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.appUniqueName -and
        [string]$_.appmoduleid -ieq [string]$Target.appId
    })
    if ($appRows.Count -ne 1 -or [int]$appRows[0].statecode -ne 0) {
        throw 'PR60_COLLECTION_APP_MISSING_OR_AMBIGUOUS'
    }
    if ($DiscoveryOnly) {
        $appMembership = (Invoke-Pr60Read $ReadRequest 'app-membership' (
            "${apiRoot}solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value%20eq%20$solutionId%20and%20objectid%20eq%20$($Target.appId)"
        ) $requestAudit).Json
        $appMembers = @($appMembership.value | Where-Object {
            [int]$_.componenttype -eq 80 -and
            [string]$_.objectid -ieq [string]$Target.appId
        })
        if ($appMembers.Count -ne 1) {
            throw 'PR60_DISCOVERY_APP_SOLUTION_MEMBERSHIP_MISMATCH'
        }
    }
    $resourceEvidence = [System.Collections.Generic.List[object]]::new()
    $captures = [System.Collections.Generic.List[object]]::new()
    $byName = @{}
    $cacheBindings = @{}
    foreach ($name in $script:Pr60ResourceNames) {
        $nameFilter = [Uri]::EscapeDataString("name eq '$name'")
        $rows = (Invoke-Pr60Read $ReadRequest "identity:$name" (
            "${apiRoot}webresourceset?%24select=webresourceid,webresourceidunique,name&%24filter=$nameFilter"
        ) $requestAudit).Json
        $matches = @($rows.value | Where-Object { [string]$_.name -ceq $name })
        if ($DiscoveryOnly) {
            if ($matches.Count -ne 1) {
                throw "PR60_RESOURCE_MISSING_OR_AMBIGUOUS:$name"
            }
            $identity = [pscustomobject]@{
                name = $name
                webResourceId = [string]$matches[0].webresourceid
                webResourceIdUnique = [string]$matches[0].webresourceidunique
            }
            $parsedResourceId = [Guid]::Empty
            $parsedUniqueId = [Guid]::Empty
            if (-not [Guid]::TryParse($identity.webResourceId, [ref]$parsedResourceId) -or
                -not [Guid]::TryParse($identity.webResourceIdUnique, [ref]$parsedUniqueId) -or
                $parsedResourceId -eq [Guid]::Empty -or $parsedUniqueId -eq [Guid]::Empty -or
                -not $uniqueResourceIds.Add($parsedResourceId.ToString()) -or
                -not $uniqueResourceUniqueIds.Add($parsedUniqueId.ToString())) {
                throw "PR60_RESOURCE_IDENTITY_AMBIGUOUS:$name"
            }
            $resourceIds[$name] = $identity
        } else {
            $identity = $resourceIds[$name]
        }
        if ($matches.Count -ne 1 -or
            [string]$matches[0].webresourceid -ine [string]$identity.webResourceId -or
            [string]$matches[0].webresourceidunique -ine [string]$identity.webResourceIdUnique) {
            throw "PR60_RESOURCE_IDENTITY_MISMATCH:$name"
        }
        $state = Get-Pr60WebResourceRows $ReadRequest $apiRoot $name `
            ([string]$identity.webResourceId) $requestAudit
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
        ) $requestAudit).Json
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
        try {
            $served = Invoke-Pr60Read $ReadRequest "served:$name" `
                $servedUri.AbsoluteUri $requestAudit
        } catch {
            $readFailure = $_
            $readError = $readFailure.Exception.Message
            $failureResponse = if ($readFailure.Exception.Data.Contains('Pr60Response')) {
                $readFailure.Exception.Data['Pr60Response']
            } else { $null }
            $statusMatch = [regex]::Match(
                $readError,
                '^PR60_READ_FAILED:served:[^:]+:HTTP_(?<status>[0-9]{3})(?:$|:)'
            )
            $statusCode = if ($statusMatch.Success) {
                [int]$statusMatch.Groups['status'].Value
            } else { $null }
            $transportFailure = $readError -match
                '^PR60_DISCOVERY_READ_TRANSPORT_FAILED:served:|^PR60_READ_FAILED:served:[^:]+:NO_RESPONSE$'
            $failureCategory = if ($transportFailure) {
                'SERVED_TRANSPORT_FAILURE'
            } elseif ($null -ne $statusCode) {
                'SERVED_HTTP_FAILURE'
            } else {
                'SERVED_RESPONSE_UNAVAILABLE'
            }
            Write-Pr60ServedFailureDiagnostic `
                -OutputDirectory $OutputDirectory `
                -RepositoryRoot $RepositoryRoot `
                -ProfileHash $profileHash `
                -StageInventoryHash ([string]$stage.InventorySha256) `
                -ResourceName $name `
                -FailureCategory $failureCategory `
                -State $state `
                -ServedResponse $failureResponse `
                -ServedBytes $null `
                -HttpStatusCode $statusCode `
                -TransportFailure $transportFailure
            throw $readError
        }
        $servedBytes = [byte[]]$served.Bytes
        if ($servedBytes.Length -eq 0) {
            Write-Pr60ServedFailureDiagnostic `
                -OutputDirectory $OutputDirectory `
                -RepositoryRoot $RepositoryRoot `
                -ProfileHash $profileHash `
                -StageInventoryHash ([string]$stage.InventorySha256) `
                -ResourceName $name `
                -FailureCategory 'SERVED_RESPONSE_EMPTY' `
                -State $state `
                -ServedResponse $served `
                -ServedBytes $servedBytes `
                -HttpStatusCode ([int]$served.StatusCode)
            throw "PR60_SERVED_RESOURCE_EMPTY:$name"
        }
        $servedHash = Get-Pr60Sha256 $servedBytes
        $servedEtag = Get-Pr60HeaderValue -Headers $served.Headers -Name 'ETag'
        if ([string]::IsNullOrWhiteSpace($servedEtag)) { $servedEtag = $null }
        $servedEtagPresent = $null -ne $servedEtag
        $servedBytesMatchPublished = $servedHash -ceq $state.PublishedHash
        if (-not $servedBytesMatchPublished) {
            Write-Pr60ServedFailureDiagnostic `
                -OutputDirectory $OutputDirectory `
                -RepositoryRoot $RepositoryRoot `
                -ProfileHash $profileHash `
                -StageInventoryHash ([string]$stage.InventorySha256) `
                -ResourceName $name `
                -FailureCategory 'SERVED_BYTES_MISMATCH' `
                -State $state `
                -ServedResponse $served `
                -ServedBytes $servedBytes `
                -HttpStatusCode ([int]$served.StatusCode)
            throw "PR60_SERVED_OR_ETAG_DRIFT:$name"
        }
        $byName[$name] = [pscustomobject]@{
            State = $state
            ServedBytes = $servedBytes
            ServedHash = $servedHash
            ServedUri = $servedUri.AbsoluteUri
            ServedETag = $servedEtag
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
            currentRowETagPresent = -not [string]::IsNullOrWhiteSpace([string]$state.CurrentETag)
            publishedRowETagPresent = -not [string]::IsNullOrWhiteSpace([string]$state.PublishedETag)
            servedHttpETagPresent = $servedEtagPresent
            servedHttpETagStatus = if ($servedEtagPresent) { 'AVAILABLE' } else { 'UNAVAILABLE' }
            servedHttpETag = $servedEtag
            currentVersionNumber = [string]$state.Current.versionnumber
            publishedVersionNumber = [string]$state.Published.versionnumber
            currentComponentState = [int]$state.Current.componentstate
            publishedComponentState = [int]$state.Published.componentstate
            solutionMembershipCount = $members.Count
        }
        if ($name -ceq 'os_/bso/candidate-console-environment.js') {
            try {
                $configuration = Get-Pr60Configuration `
                    -Bytes $servedBytes `
                    -EnvironmentId ([string]$Target.environmentId) `
                    -OrganizationId ([string]$Target.organizationId) `
                    -OrganizationUrl $organizationUrl
            } catch {
                Write-Pr60ConfigurationFailureDiagnostic `
                    -OutputDirectory $OutputDirectory `
                    -RepositoryRoot $RepositoryRoot `
                    -ProfileHash $profileHash `
                    -StageInventoryHash ([string]$stage.InventorySha256) `
                    -State $state `
                    -ServedResponse $served `
                    -ServedBytes $servedBytes `
                    -Exception $_.Exception
                throw 'PR60_CONFIG_PARSE_FAILED'
            }
            $row.configuration = $configuration
        }
        if (-not $DiscoveryOnly) {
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
        }
        $resourceEvidence.Add([pscustomobject]$row)
        foreach ($layer in @(
            @{ Name = 'current'; Bytes = $state.CurrentBytes; ETag = $state.CurrentETag; Version = [string]$state.Current.versionnumber; Hash = $state.CurrentHash },
            @{ Name = 'published'; Bytes = $state.PublishedBytes; ETag = $state.PublishedETag; Version = [string]$state.Published.versionnumber; Hash = $state.PublishedHash },
            @{ Name = 'served'; Bytes = $servedBytes; ETag = $servedEtag; Version = $null; VersionSource = 'NOT_EXPOSED_BY_SERVED_ENDPOINT'; Hash = $servedHash }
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
            ([string]$identity.webResourceId) $requestAudit
        if ($fresh.CurrentHash -cne $before.State.CurrentHash -or
            $fresh.PublishedHash -cne $before.State.PublishedHash -or
            [string]$fresh.Current.versionnumber -cne [string]$before.State.Current.versionnumber -or
            [string]$fresh.Published.versionnumber -cne [string]$before.State.Published.versionnumber -or
            $fresh.CurrentETag -cne $before.State.CurrentETag -or
            $fresh.PublishedETag -cne $before.State.PublishedETag) {
            throw "PR60_RESOURCE_CHANGED_DURING_COLLECTION:$name"
        }
        try {
            $freshServed = Invoke-Pr60Read $ReadRequest "served-recheck:$name" `
                $before.ServedUri $requestAudit
        } catch {
            $readFailure = $_
            $readError = $readFailure.Exception.Message
            $failureResponse = if ($readFailure.Exception.Data.Contains('Pr60Response')) {
                $readFailure.Exception.Data['Pr60Response']
            } else { $null }
            $statusMatch = [regex]::Match(
                $readError,
                '^PR60_READ_FAILED:served-recheck:[^:]+:HTTP_(?<status>[0-9]{3})(?:$|:)'
            )
            $statusCode = if ($statusMatch.Success) {
                [int]$statusMatch.Groups['status'].Value
            } else { $null }
            $transportFailure = $readError -match
                '^PR60_DISCOVERY_READ_TRANSPORT_FAILED:served-recheck:|^PR60_READ_FAILED:served-recheck:[^:]+:NO_RESPONSE$'
            Write-Pr60ServedFailureDiagnostic `
                -OutputDirectory $OutputDirectory `
                -RepositoryRoot $RepositoryRoot `
                -ProfileHash $profileHash `
                -StageInventoryHash ([string]$stage.InventorySha256) `
                -ResourceName $name `
                -FailureCategory $(if ($transportFailure) {
                    'SERVED_READBACK_TRANSPORT_FAILURE'
                } elseif ($null -ne $statusCode) {
                    'SERVED_READBACK_HTTP_FAILURE'
                } else {
                    'SERVED_READBACK_UNAVAILABLE'
                }) `
                -State $before.State `
                -ServedResponse $failureResponse `
                -ServedBytes $null `
                -HttpStatusCode $statusCode `
                -PreviousServedHash $before.ServedHash `
                -PreviousServedETag $before.ServedETag `
                -PreviousServedETagObservationKnown $true `
                -TransportFailure $transportFailure
            throw $readError
        }
        $freshServedBytes = [byte[]]$freshServed.Bytes
        $freshServedHash = Get-Pr60Sha256 $freshServedBytes
        $freshServedETag = Get-Pr60HeaderValue -Headers $freshServed.Headers -Name 'ETag'
        if ([string]::IsNullOrWhiteSpace($freshServedETag)) { $freshServedETag = $null }
        $servedETagChanged = if ($null -eq $freshServedETag -and
            $null -eq $before.ServedETag) {
            $false
        } elseif ($null -eq $freshServedETag -or $null -eq $before.ServedETag) {
            $true
        } else {
            [string]$freshServedETag -cne [string]$before.ServedETag
        }
        if ($freshServedHash -cne $before.ServedHash -or $servedETagChanged) {
            Write-Pr60ServedFailureDiagnostic `
                -OutputDirectory $OutputDirectory `
                -RepositoryRoot $RepositoryRoot `
                -ProfileHash $profileHash `
                -StageInventoryHash ([string]$stage.InventorySha256) `
                -ResourceName $name `
                -FailureCategory 'SERVED_READBACK_DRIFT' `
                -State $before.State `
                -ServedResponse $freshServed `
                -ServedBytes $freshServedBytes `
                -HttpStatusCode ([int]$freshServed.StatusCode) `
                -PreviousServedHash $before.ServedHash `
                -PreviousServedETag $before.ServedETag `
                -PreviousServedETagObservationKnown $true
            throw "PR60_SERVED_RESOURCE_CHANGED_DURING_COLLECTION:$name"
        }
    }
    $baseline = [ordered]@{
        schemaVersion = 2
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
        schemaVersion = 2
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
                etagStatus = if ([string]::IsNullOrWhiteSpace([string]$_.etag)) {
                    'UNAVAILABLE'
                } else {
                    'PRESENT'
                }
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
    $discoveryBytes = $null
    if ($DiscoveryOnly) {
        $nonGetCount = @($requestAudit | Where-Object { $_.method -cne 'GET' }).Count
        $resourceRecheckCount = @($requestAudit | Where-Object {
            [string]$_.kind -like 'served-recheck:*'
        }).Count
        if ($requestAudit.Count -eq 0 -or $nonGetCount -ne 0 -or
            $resourceRecheckCount -ne $script:Pr60ResourceNames.Count) {
            throw 'PR60_DISCOVERY_TRANSPORT_AUDIT_INVALID'
        }
        $discoveryEvidence = [ordered]@{
            schemaVersion = 2
            purpose = 'CANDIDATE_CONSOLE_PR60_READ_ONLY_DISCOVERY'
            classification = 'UNSIGNED_DISCOVERY_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE'
            deploymentEligible = $false
            applyAuthorized = $false
            collectedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
            scopeFileSha256 = $TargetIdentitySha256
            sourceProfileSha256 = $profileHash
            stageInventorySha256 = [string]$stage.InventorySha256
            target = [ordered]@{
                environmentName = [string]$Target.environmentName
                environmentId = [string]$Target.environmentId
                organizationUrl = $organizationUrl
                organizationId = [string]$Target.organizationId
                appUniqueName = [string]$Target.appUniqueName
                appId = [string]$Target.appId
                solutionUniqueName = [string]$Target.solutionUniqueName
            }
            appSolutionMembershipCount = if ($DiscoveryOnly) { $appMembers.Count } else { $null }
            operatorIdentity = [ordered]@{
                pacUserId = [string]$OperatorIdentity.PacUserId
                whoAmIUserId = [string]$who.UserId
                azTenantId = [string]$OperatorIdentity.AzTenantId
                delegatedAccountSha256 = [string]$OperatorIdentity.DelegatedAccountSha256
                delegatedAudience = [string]$OperatorIdentity.DelegatedAudience
                delegatedScopes = @($OperatorIdentity.DelegatedScopes)
                tokenExpiresAtUtc = [string]$OperatorIdentity.TokenExpiresAtUtc
            }
            cacheSemantics = $baseline.cacheSemantics
            htmlCacheBindings = $cacheBindings
            resources = @($resourceEvidence | ForEach-Object {
                $observed = $byName[[string]$_.name]
                [ordered]@{
                    name = [string]$_.name
                    webResourceId = [string]$_.webResourceId
                    webResourceIdUnique = [string]$_.webResourceIdUnique
                    currentSha256 = [string]$_.currentSha256
                    publishedSha256 = [string]$_.publishedSha256
                    servedSha256 = [string]$_.servedSha256
                    currentRowETagPresent = [bool]$_.currentRowETagPresent
                    publishedRowETagPresent = [bool]$_.publishedRowETagPresent
                    servedHttpETagPresent = [bool]$_.servedHttpETagPresent
                    servedHttpETagStatus = [string]$_.servedHttpETagStatus
                    servedETag = $_.servedHttpETag
                    currentVersionNumber = [string]$_.currentVersionNumber
                    publishedVersionNumber = [string]$_.publishedVersionNumber
                    currentETag = [string]$observed.State.CurrentETag
                    publishedETag = [string]$observed.State.PublishedETag
                    currentComponentState = [int]$_.currentComponentState
                    publishedComponentState = [int]$_.publishedComponentState
                    solutionMembershipCount = [int]$_.solutionMembershipCount
                    configuration = if ($null -ne $_.PSObject.Properties['configuration']) {
                        $_.configuration
                    } else { $null }
                }
            })
            captures = @($captures | ForEach-Object {
                [ordered]@{
                    file = $_.file
                    resource = $_.resource
                    layer = $_.layer
                    sha256 = $_.sha256
                    etag = $_.etag
                    etagStatus = if ([string]::IsNullOrWhiteSpace([string]$_.etag)) {
                        'UNAVAILABLE'
                    } else {
                        'PRESENT'
                    }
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
            transport = [ordered]@{
                allowedMethod = 'GET'
                requestCount = $requestAudit.Count
                nonGetRequestCount = $nonGetCount
                redirectsAllowed = $false
                retriesAllowed = $false
                resourceRecheckCount = $resourceRecheckCount
                requests = @($requestAudit)
            }
        }
        $discoveryBytes = $utf8.GetBytes(
            (ConvertTo-Json -InputObject $discoveryEvidence -Depth 20) + "`n"
        )
    } else {
        $baselineBytes = $utf8.GetBytes((ConvertTo-Json -InputObject $baseline -Depth 15) + "`n")
        $record.reviewBaselineSha256 = Get-Pr60Sha256 $baselineBytes
    }
    $parent = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($OutputDirectory))
    $temporary = Join-Path $parent ('.pr60-collection-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temporary)
    try {
        foreach ($capture in $captures) {
            [IO.File]::WriteAllBytes((Join-Path $temporary $capture.file), $capture.bytes)
        }
        if ($DiscoveryOnly) {
            [IO.File]::WriteAllBytes((Join-Path $temporary 'discovery-evidence.json'), $discoveryBytes)
        } else {
            [IO.File]::WriteAllBytes(
                (Join-Path $temporary 'installed-baseline-review-required.json'),
                $baselineBytes
            )
            $recordBytes = $utf8.GetBytes((ConvertTo-Json -InputObject $record -Depth 15) + "`n")
            [IO.File]::WriteAllBytes((Join-Path $temporary 'collection-record.json'), $recordBytes)
        }
        [IO.Directory]::Move($temporary, [IO.Path]::GetFullPath($OutputDirectory))
    } catch {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Recurse -Force
        }
        throw
    }
    [pscustomobject]@{
        Result = if ($DiscoveryOnly) {
            'UNSIGNED_DISCOVERY_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE'
        } else {
            'UNSIGNED_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE'
        }
        ResourceCount = $resourceEvidence.Count
        CaptureCount = $captures.Count
        EvidenceSha256 = if ($DiscoveryOnly) { Get-Pr60Sha256 $discoveryBytes } else { $null }
        BaselineSha256 = if (-not $DiscoveryOnly) { Get-Pr60Sha256 $baselineBytes } else { $null }
        ProfileSha256 = $profileHash
        StageInventorySha256 = [string]$stage.InventorySha256
        OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
        DeploymentEligible = $false
        ApplyAuthorized = $false
    }
}

function Invoke-CandidateConsolePr60ObservationCollection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Profile,
        [Parameter(Mandatory)][string]$ProfilePath,
        [Parameter(Mandatory)][string]$StagePath,
        [Parameter(Mandatory)][object]$Target,
        [Parameter(Mandatory)][string]$TargetIdentitySha256,
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][string]$OutputDirectory,
        [Parameter(Mandatory)][scriptblock]$ReadRequest,
        [Parameter(Mandatory)][object]$OperatorIdentity
    )
    Import-Module (Join-Path $PSScriptRoot 'CandidateConsoleReleaseManifest.psm1') -Force
    Assert-CandidateConsolePr60SourcePins -Manifest $Profile
    if ($Profile.deploymentEligible -ne $false -or
        [string]$Profile.status -cne 'SOURCE_PINNED_BLOCKED' -or
        [string]$TargetIdentitySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$OperatorIdentity.pacUserId -cnotmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$OperatorIdentity.azTenantId -cnotmatch '^[0-9a-fA-F-]{36}$' -or
        [string]$OperatorIdentity.delegatedAccountSha256 -cnotmatch '^[0-9a-f]{64}$') {
        throw 'PR60_OBSERVATION_PROFILE_OR_IDENTITY_INVALID'
    }
    $stage = Test-CandidateConsolePr60Stage -StagePath $StagePath -StageManifest $Profile.stage
    $profileHash = (Get-FileHash -LiteralPath $ProfilePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $targetFields = @(
        'environmentName', 'environmentId', 'organizationUrl',
        'organizationId', 'appUniqueName', 'appId', 'solutionUniqueName'
    )
    if ([string]::Join('|', @($Target.PSObject.Properties.Name | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', @($targetFields | Sort-Object -CaseSensitive)) -or
        [string]$Target.environmentName -cne [string]$Profile.environmentName -or
        [string]$Target.appUniqueName -cne [string]$Profile.appUniqueName -or
        [string]$Target.solutionUniqueName -cne [string]$Profile.solutionUniqueName) {
        throw 'PR60_OBSERVATION_SCOPE_PROFILE_MISMATCH'
    }
    foreach ($field in @('environmentId', 'organizationId', 'appId')) {
        $parsed = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$Target.$field, [ref]$parsed) -or
            $parsed -eq [Guid]::Empty) {
            throw 'PR60_OBSERVATION_SCOPE_ID_INVALID'
        }
    }
    $origin = $null
    if (-not [Uri]::TryCreate([string]$Target.organizationUrl, [UriKind]::Absolute, [ref]$origin) -or
        $origin.Scheme -cne 'https' -or $origin.AbsolutePath -cne '/' -or
        $origin.Query -or $origin.Fragment -or $origin.UserInfo) {
        throw 'PR60_OBSERVATION_ORIGIN_INVALID'
    }
    $organizationUrl = $origin.AbsoluteUri.TrimEnd('/')
    $apiRoot = "$organizationUrl/api/data/v9.2/"
    Assert-Pr60SafeExternalDirectory -Path $OutputDirectory -RepositoryRoot $RepositoryRoot

    $requestAudit = [System.Collections.Generic.List[object]]::new()
    $who = (Invoke-Pr60Read $ReadRequest 'whoami' "${apiRoot}WhoAmI" $requestAudit).Json
    if ([string]$who.OrganizationId -ine [string]$Target.organizationId) {
        throw 'PR60_COLLECTION_ORGANIZATION_MISMATCH'
    }
    if ([string]$who.UserId -ine [string]$OperatorIdentity.pacUserId) {
        throw 'PR60_DISCOVERY_WHOAMI_USER_MISMATCH'
    }
    $solutionFilter = [Uri]::EscapeDataString("uniquename eq '$($Target.solutionUniqueName)'")
    $solutions = (Invoke-Pr60Read $ReadRequest 'solution' (
        "${apiRoot}solutions?%24select=solutionid,uniquename&%24filter=$solutionFilter"
    ) $requestAudit).Json
    $solutionRows = @($solutions.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.solutionUniqueName
    })
    if ($solutionRows.Count -ne 1) { throw 'PR60_COLLECTION_SOLUTION_MISSING_OR_AMBIGUOUS' }
    $solutionId = [Guid]::Empty
    if (-not [Guid]::TryParse([string]$solutionRows[0].solutionid, [ref]$solutionId) -or
        $solutionId -eq [Guid]::Empty) {
        throw 'PR60_COLLECTION_SOLUTION_ID_INVALID'
    }
    $appFilter = [Uri]::EscapeDataString("uniquename eq '$($Target.appUniqueName)'")
    $apps = (Invoke-Pr60Read $ReadRequest 'app' (
        "${apiRoot}appmodules?%24select=appmoduleid,uniquename,statecode&%24filter=$appFilter"
    ) $requestAudit).Json
    $appRows = @($apps.value | Where-Object {
        [string]$_.uniquename -ceq [string]$Target.appUniqueName -and
        [string]$_.appmoduleid -ieq [string]$Target.appId
    })
    if ($appRows.Count -ne 1 -or [int]$appRows[0].statecode -ne 0) {
        throw 'PR60_COLLECTION_APP_MISSING_OR_AMBIGUOUS'
    }
    $appMembership = (Invoke-Pr60Read $ReadRequest 'app-membership' (
        "${apiRoot}solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value%20eq%20$solutionId%20and%20objectid%20eq%20$($Target.appId)"
    ) $requestAudit).Json
    $appMembers = @($appMembership.value | Where-Object {
        [int]$_.componenttype -eq 80 -and [string]$_.objectid -ieq [string]$Target.appId
    })
    if ($appMembers.Count -ne 1) {
        throw 'PR60_DISCOVERY_APP_SOLUTION_MEMBERSHIP_MISMATCH'
    }

    $resourceIds = @{}
    $uniqueResourceIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    $uniqueResourceUniqueIds = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    foreach ($name in $script:Pr60ResourceNames) {
        $nameFilter = [Uri]::EscapeDataString("name eq '$name'")
        $rows = (Invoke-Pr60Read $ReadRequest "identity:$name" (
            "${apiRoot}webresourceset?%24select=webresourceid,webresourceidunique,name&%24filter=$nameFilter"
        ) $requestAudit).Json
        $matches = @($rows.value | Where-Object { [string]$_.name -ceq $name })
        if ($matches.Count -ne 1) { throw "PR60_RESOURCE_MISSING_OR_AMBIGUOUS:$name" }
        $resourceId = [Guid]::Empty
        $uniqueId = [Guid]::Empty
        if (-not [Guid]::TryParse([string]$matches[0].webresourceid, [ref]$resourceId) -or
            -not [Guid]::TryParse([string]$matches[0].webresourceidunique, [ref]$uniqueId) -or
            $resourceId -eq [Guid]::Empty -or $uniqueId -eq [Guid]::Empty -or
            -not $uniqueResourceIds.Add($resourceId.ToString()) -or
            -not $uniqueResourceUniqueIds.Add($uniqueId.ToString())) {
            throw "PR60_RESOURCE_IDENTITY_AMBIGUOUS:$name"
        }
        $resourceIds[$name] = [pscustomobject]@{
            Id = $resourceId.ToString()
            UniqueId = $uniqueId.ToString()
        }
    }
    foreach ($name in $script:Pr60ResourceNames) {
        $identity = $resourceIds[$name]
        $membershipFilter = [Uri]::EscapeDataString(
            "_solutionid_value eq $solutionId and objectid eq $($identity.Id)"
        )
        $membership = (Invoke-Pr60Read $ReadRequest "membership:$name" (
            "${apiRoot}solutioncomponents?%24select=objectid,componenttype&%24filter=$membershipFilter"
        ) $requestAudit).Json
        $members = @($membership.value | Where-Object {
            [int]$_.componenttype -eq 61 -and [string]$_.objectid -ieq [string]$identity.Id
        })
        if ($members.Count -ne 1) { throw "PR60_SOLUTION_MEMBERSHIP_MISMATCH:$name" }
    }

    $snapshotRecords = @{}
    foreach ($name in $script:Pr60ResourceNames) {
        $snapshotRecords[$name] = [System.Collections.Generic.List[object]]::new()
    }
    $overallObservations = @(
        [pscustomobject]@{ Number = 1; Label = 'initial' },
        [pscustomobject]@{ Number = 2; Label = 'readback' }
    )
    foreach ($observation in $overallObservations) {
        $states = @{}
        foreach ($name in $script:Pr60ResourceNames) {
            $states[$name] = Get-Pr60WebResourceRows $ReadRequest $apiRoot $name `
                ([string]$resourceIds[$name].Id) $requestAudit
            foreach ($stateRow in @(
                    $states[$name].Current,
                    $states[$name].Published
                )) {
                if ([string]$stateRow.webresourceidunique -ine
                    [string]$resourceIds[$name].UniqueId) {
                    throw "PR60_RESOURCE_IDENTITY_MISMATCH:$name"
                }
            }
        }
        $cacheBindings = @{}
        foreach ($name in $script:Pr60ResourceNames) {
            $state = $states[$name]
            $cacheBindingSource = 'CURRENT_HASH_FALLBACK'
            $cacheKey = $state.CurrentHash.Substring(0, 12)
            if ($cacheBindings.ContainsKey($name)) {
                $cacheKey = [string]$cacheBindings[$name]
                $cacheBindingSource = 'SERVED_HTML_REFERENCE'
            }
            $servedUri = [Uri]::new($origin, "/WebResources/${name}?v=$cacheKey")
            if ($servedUri.Scheme -cne 'https' -or
                $servedUri.Authority -ine $origin.Authority -or
                $servedUri.UserInfo -or $servedUri.Fragment) {
                throw 'PR60_OBSERVATION_SERVED_ORIGIN_INVALID'
            }
            $served = Invoke-Pr60Read $ReadRequest `
                "served-observation:$($observation.Number):$name" `
                $servedUri.AbsoluteUri $requestAudit
            $servedBytes = [byte[]]$served.Bytes
            $servedHash = Get-Pr60Sha256 $servedBytes
            $servedEtag = Get-Pr60HeaderValue -Headers $served.Headers -Name 'ETag'
            if ([string]::IsNullOrWhiteSpace($servedEtag)) { $servedEtag = $null }
            $findings = [System.Collections.Generic.List[string]]::new()
            if ($state.CurrentHash -cne $state.PublishedHash) {
                $findings.Add('CURRENT_PUBLISHED_BYTES_MISMATCH')
            }
            if ($servedHash -cne $state.PublishedHash) {
                $findings.Add('SERVED_PUBLISHED_BYTES_MISMATCH')
            }
            if ([string]::IsNullOrWhiteSpace($state.CurrentETag)) {
                $findings.Add('CURRENT_ROW_ETAG_MISSING')
            }
            if ([string]::IsNullOrWhiteSpace($state.PublishedETag)) {
                $findings.Add('PUBLISHED_ROW_ETAG_MISSING')
            }
            if ($servedBytes.Length -eq 0) {
                $findings.Add('SERVED_RESPONSE_EMPTY')
            }
            $headersClassified = Get-Pr60HeaderClassification -Headers $served.Headers
            $record = [pscustomobject]@{
                Number = [int]$observation.Number
                Label = [string]$observation.Label
                ObservedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
                Current = [pscustomobject]@{
                    StatusCode = [int]$state.CurrentStatusCode
                    ByteLength = [long]$state.CurrentBytes.Length
                    Sha256 = [string]$state.CurrentHash
                    Version = [string]$state.Current.versionnumber
                    RowETagPresent = -not [string]::IsNullOrWhiteSpace([string]$state.CurrentETag)
                }
                Published = [pscustomobject]@{
                    StatusCode = [int]$state.PublishedStatusCode
                    ByteLength = [long]$state.PublishedBytes.Length
                    Sha256 = [string]$state.PublishedHash
                    Version = [string]$state.Published.versionnumber
                    RowETagPresent = -not [string]::IsNullOrWhiteSpace([string]$state.PublishedETag)
                }
                Served = [pscustomobject]@{
                    StatusCode = [int]$served.StatusCode
                    ByteLength = [long]$servedBytes.Length
                    Sha256 = $servedHash
                    HttpETagPresent = $null -ne $servedEtag
                    HttpETagStatus = if ($null -eq $servedEtag) { 'UNAVAILABLE' } else { 'AVAILABLE' }
                    Headers = $headersClassified
                    CacheBindingSource = $cacheBindingSource
                }
                Findings = @($findings)
                Internal = [pscustomobject]@{
                    CurrentETag = [string]$state.CurrentETag
                    PublishedETag = [string]$state.PublishedETag
                    ServedETag = $servedEtag
                    CurrentBytes = [string]$state.CurrentHash
                    PublishedBytes = [string]$state.PublishedHash
                    ServedBytes = [string]$servedHash
                    CacheKey = $cacheKey
                }
            }
            $snapshotRecords[$name].Add($record)

            if ($name -ceq 'os_/bso/candidate-console.html') {
                try {
                    $html = [Text.UTF8Encoding]::new($false, $true).GetString($servedBytes)
                    foreach ($assetName in @(
                            'os_/bso/candidate-console-environment.js',
                            'os_/bso/candidate-console-policy.js',
                            'os_/bso/candidate-console.css',
                            'os_/bso/candidate-console.js'
                        )) {
                        $asset = [regex]::Escape($assetName.Split('/')[-1])
                        $reference = [regex]::Matches(
                            $html,
                            "(?i)(?:src|href)=`"$asset\?v=([0-9a-f]{12})`""
                        )
                        if ($reference.Count -ne 1) {
                            $findings.Add("HTML_CACHE_BINDING_UNAVAILABLE:$assetName")
                            continue
                        }
                        $cacheBindings[$assetName] = $reference[0].Groups[1].Value
                    }
                } catch {
                    $findings.Add('HTML_CACHE_BINDINGS_UNREADABLE')
                }
                $record.Findings = @($findings)
            }
        }
    }
    if ($requestAudit.Count -ne 52 -or
        @($requestAudit | Where-Object { $_.method -cne 'GET' }).Count -ne 0 -or
        @($requestAudit | Where-Object { $_.kind -like 'served-observation:1:*' }).Count -ne 6 -or
        @($requestAudit | Where-Object { $_.kind -like 'served-observation:2:*' }).Count -ne 6) {
        throw 'PR60_OBSERVATION_TRANSPORT_AUDIT_INVALID'
    }

    $resourceResults = [System.Collections.Generic.List[object]]::new()
    $consistentCount = 0
    $changedCount = 0
    foreach ($name in $script:Pr60ResourceNames) {
        $observations = @($snapshotRecords[$name])
        if ($observations.Count -ne 2) { throw 'PR60_OBSERVATION_INCOMPLETE' }
        $first = $observations[0]
        $second = $observations[1]
        $changes = [ordered]@{
            currentBytesChanged = $first.Internal.CurrentBytes -cne $second.Internal.CurrentBytes
            currentRowETagChanged = $first.Internal.CurrentETag -cne $second.Internal.CurrentETag
            currentVersionChanged = [string]$first.Current.Version -cne [string]$second.Current.Version
            publishedBytesChanged = $first.Internal.PublishedBytes -cne $second.Internal.PublishedBytes
            publishedRowETagChanged = $first.Internal.PublishedETag -cne $second.Internal.PublishedETag
            publishedVersionChanged = [string]$first.Published.Version -cne [string]$second.Published.Version
            servedBytesChanged = $first.Internal.ServedBytes -cne $second.Internal.ServedBytes
            servedHttpETagChanged = $first.Internal.ServedETag -cne $second.Internal.ServedETag
            cacheBindingChanged = $first.Internal.CacheKey -cne $second.Internal.CacheKey
        }
        $changed = @($changes.Values | Where-Object { $_ }).Count -gt 0
        if ($changed) { $changedCount++ }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($item in $observations) {
            foreach ($finding in $item.Findings) {
                $findings.Add("OBSERVATION_$($item.Number):$finding")
            }
        }
        if ($changed) { $findings.Add('CHANGED_BETWEEN_OBSERVATIONS') }
        $consistent = $findings.Count -eq 0
        if ($consistent) { $consistentCount++ }
        $resourceResults.Add([ordered]@{
            name = $name
            complete = $true
            consistency = if ($consistent) { 'CONSISTENT' } else { 'INCONSISTENT' }
            changedBetweenObservations = $changed
            changes = $changes
            observations = @($observations | ForEach-Object {
                [ordered]@{
                    number = $_.Number
                    label = $_.Label
                    observedAtUtc = $_.ObservedAtUtc
                    current = $_.Current
                    published = $_.Published
                    served = $_.Served
                    findings = @($_.Findings)
                }
            })
            findings = @($findings)
        })
    }
    if ($resourceResults.Count -ne $script:Pr60ResourceNames.Count) {
        throw 'PR60_OBSERVATION_INCOMPLETE'
    }
    $evidence = [ordered]@{
        schemaVersion = 1
        purpose = 'CANDIDATE_CONSOLE_PR60_READ_ONLY_OBSERVATION'
        classification = 'UNSIGNED_DIAGNOSTIC_ONLY_NOT_EVIDENCE'
        deploymentEligible = $false
        applyAuthorized = $false
        promotionAllowed = $false
        collectedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        scopeFileSha256 = $TargetIdentitySha256
        sourceProfileSha256 = $profileHash
        stageInventorySha256 = [string]$stage.InventorySha256
        completeness = [ordered]@{
            complete = $true
            resourceCountExpected = 6
            resourceCountObserved = $resourceResults.Count
            observationsPerResource = 2
        }
        consistency = [ordered]@{
            resourceCountConsistent = $consistentCount
            resourceCountInconsistent = $resourceResults.Count - $consistentCount
            changedDuringCollectionCount = $changedCount
        }
        identityChecks = [ordered]@{
            pacAndAzScopeVerifiedByEntrypoint = $true
            whoAmIOrganizationMatchedScope = $true
            whoAmIUserMatchedPac = $true
            appAndSolutionMembershipVerified = $true
            allSixResourceIdentitiesAndMembershipsVerified = $true
        }
        transport = [ordered]@{
            allowedMethod = 'GET'
            requestCount = $requestAudit.Count
            nonGetRequestCount = 0
            redirectsAllowed = $false
            retriesAllowed = $false
            observationReadCount = 12
            requests = @($requestAudit)
        }
        findings = @($resourceResults | ForEach-Object {
            [pscustomobject]@{ resource = $_.name; codes = @($_.findings) }
        })
        resources = @($resourceResults)
    }
    $evidenceBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $evidence -Depth 20) + "`n"
    )
    if ($evidenceBytes.Length -gt 65536) {
        throw 'PR60_OBSERVATION_SIZE_LIMIT_EXCEEDED'
    }
    $parent = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($OutputDirectory))
    $temporary = Join-Path $parent ('.pr60-observation-' + [guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temporary)
    try {
        [IO.File]::WriteAllBytes((Join-Path $temporary 'observation-diagnostic.json'), $evidenceBytes)
        [IO.Directory]::Move($temporary, [IO.Path]::GetFullPath($OutputDirectory))
    } catch {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Recurse -Force
        }
        throw
    }
    [pscustomobject]@{
        Result = 'UNSIGNED_OBSERVATION_DIAGNOSTIC_COMPLETE_NOT_DEPLOYMENT_ELIGIBLE'
        ResourceCount = $resourceResults.Count
        ObservationCount = [int]($resourceResults.Count * 2)
        Complete = $true
        ConsistentResourceCount = $consistentCount
        ChangedResourceCount = $changedCount
        EvidenceSha256 = Get-Pr60Sha256 $evidenceBytes
        ProfileSha256 = $profileHash
        StageInventorySha256 = [string]$stage.InventorySha256
        OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
        DeploymentEligible = $false
        ApplyAuthorized = $false
    }
}

Export-ModuleMember -Function @(
    'ConvertTo-CandidateConsolePr60ReadResponse',
    'Invoke-CandidateConsolePr60BaselineCollection',
    'Invoke-CandidateConsolePr60ObservationCollection'
)
