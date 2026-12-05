#requires -Version 7.4
[CmdletBinding()]
param([Parameter(Mandatory)][string]$StagePath)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Import-Module (Join-Path $root 'scripts\CandidateConsolePr60BaselineCollector.psm1') -Force
Import-Module (Join-Path $root 'scripts\CandidateConsolePr60Discovery.psm1') -Force
Import-Module (Join-Path $root 'scripts\CandidateConsolePr60OfflineCompatibility.psm1') -Force
Import-Module (Join-Path $root 'scripts\CandidateConsoleReleaseManifest.psm1') -Force
$profilePath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
$passed = 0
$resourceNames = @(
    'os_/bso/candidate-console-availability.js',
    'os_/bso/candidate-console-environment.js',
    'os_/bso/candidate-console-policy.js',
    'os_/bso/candidate-console.css',
    'os_/bso/candidate-console.html',
    'os_/bso/candidate-console.js'
)

function Assert-Test {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

function Assert-Throws {
    param([scriptblock]$Action, [string]$Expected)
    try { & $Action | Out-Null; return $false }
    catch { return $_.Exception.Message -ceq $Expected }
}

function Get-TestHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

$diagnosticHttpResponse = [pscustomobject]@{
    StatusCode = 403
    Headers = @{ 'x-ms-service-request-id' = '50000000-0000-0000-0000-000000000101' }
    Content = '{"error":{"code":"0x8004F001","message":"synthetic private detail"}}'
}
$diagnosticResponse = ConvertTo-CandidateConsolePr60ReadResponse `
    -HttpResponse $diagnosticHttpResponse -RequestKind 'identity:synthetic'
Assert-Test ($diagnosticResponse.StatusCode -eq 403 -and
    $diagnosticResponse.ErrorCode -ceq '0x8004F001' -and
    $diagnosticResponse.CorrelationId -ceq '50000000-0000-0000-0000-000000000101' -and
    $null -eq $diagnosticResponse.Json -and
    $diagnosticResponse.PSObject.Properties.Name -notcontains 'Body') `
    'Extract only status, validated-code input, and GUID correlation from a realistic error response'
$unsafeDiagnosticResponse = [pscustomobject]@{
    StatusCode = 500
    Headers = @{ 'x-ms-service-request-id' = 'operator@synthetic.invalid' }
    Content = '{"error":{"code":"not-a-dataverse-code","message":"synthetic private detail"}}'
}
$unsafeDiagnostic = ConvertTo-CandidateConsolePr60ReadResponse `
    -HttpResponse $unsafeDiagnosticResponse -RequestKind 'identity:synthetic'
Assert-Test ($unsafeDiagnostic.StatusCode -eq 500 -and
    [string]::IsNullOrEmpty([string]$unsafeDiagnostic.ErrorCode) -and
    [string]::IsNullOrEmpty([string]$unsafeDiagnostic.CorrelationId)) `
    'Discard malformed error codes and non-GUID correlation data'
Assert-Test (Assert-Throws {
    ConvertTo-CandidateConsolePr60ReadResponse `
        -HttpResponse ([pscustomobject]@{
            StatusCode = 200
            Headers = @{}
            Content = '{"malformed":'
        }) -RequestKind 'identity:synthetic'
} 'PR60_READ_JSON_INVALID:identity:synthetic') `
    'Reject malformed successful API JSON without exposing its body'

function Get-ExpectedSyntheticRequestUri {
    param(
        [Parameter(Mandatory)][pscustomobject]$Request,
        [Parameter(Mandatory)][object]$Fixture,
        [Parameter(Mandatory)][object]$TransportState
    )
    $apiRoot = 'https://synthetic.invalid/api/data/v9.2/'
    $solutionId = '30000000-0000-0000-0000-000000000001'
    $kind = [string]$Request.Kind
    if ($kind -ceq 'whoami') { return "${apiRoot}WhoAmI" }
    if ($kind -ceq 'solution') {
        $filter = [Uri]::EscapeDataString("uniquename eq '$($Fixture.Target.solutionUniqueName)'")
        return "${apiRoot}solutions?%24select=solutionid,uniquename&%24filter=$filter"
    }
    if ($kind -ceq 'app') {
        $filter = [Uri]::EscapeDataString("uniquename eq '$($Fixture.Target.appUniqueName)'")
        return "${apiRoot}appmodules?%24select=appmoduleid,uniquename,statecode&%24filter=$filter"
    }
    if ($kind -ceq 'app-membership') {
        return "${apiRoot}solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value%20eq%20$solutionId%20and%20objectid%20eq%20$($Fixture.Target.appId)"
    }
    if ($kind -match '^(identity|current|published|membership|served|served-recheck):(.+)$') {
        $operation = $Matches[1]
        $name = $Matches[2]
        $resourceId = [string]$Fixture.State[$name].Identity.webResourceId
        switch ($operation) {
            'identity' {
                $filter = [Uri]::EscapeDataString("name eq '$name'")
                return "${apiRoot}webresourceset?%24select=webresourceid,webresourceidunique,name&%24filter=$filter"
            }
            'current' {
                return "${apiRoot}webresourceset/Microsoft.Dynamics.CRM.RetrieveUnpublishedMultiple()?%24select=webresourceid,webresourceidunique,name,content,componentstate,versionnumber&%24filter=webresourceid%20eq%20$resourceId"
            }
            'published' {
                return "${apiRoot}webresourceset($resourceId)?%24select=webresourceid,webresourceidunique,name,content,componentstate,versionnumber"
            }
            'membership' {
                return "${apiRoot}solutioncomponents?%24select=objectid,componenttype&%24filter=_solutionid_value%20eq%20$solutionId%20and%20objectid%20eq%20$resourceId"
            }
            'served-recheck' {
                return [string]$TransportState.ServedUris[$name]
            }
            'served' {
                $cacheKey = (Get-TestHash $Fixture.State[$name].Bytes).Substring(0, 12)
                $uri = [Uri]::new(
                    [Uri]'https://synthetic.invalid',
                    "/WebResources/${name}?v=$cacheKey"
                )
                return $uri.AbsoluteUri
            }
        }
    }
    if ($kind -match '^served-observation:(\d):(.+)$') {
        $name = $Matches[2]
        $cacheKey = (Get-TestHash $Fixture.State[$name].Bytes).Substring(0, 12)
        if ($name -cne 'os_/bso/candidate-console.html') {
            $html = [Text.UTF8Encoding]::new($false, $true).GetString(
                $Fixture.State['os_/bso/candidate-console.html'].Bytes
            )
            $asset = [regex]::Escape($name.Split('/')[-1])
            $reference = [regex]::Match(
                $html,
                "(?i)(?:src|href)=`"$asset\?v=([0-9a-f]{12})`""
            )
            if ($reference.Success) { $cacheKey = $reference.Groups[1].Value }
        }
        $uri = [Uri]::new(
            [Uri]'https://synthetic.invalid',
            "/WebResources/${name}?v=$cacheKey"
        )
        return $uri.AbsoluteUri
    }
    throw "SYNTHETIC_REQUEST_KIND_UNEXPECTED:$kind"
}

function New-SyntheticSource {
    param([string]$Mode)
    $temp = Join-Path ([IO.Path]::GetTempPath()) "pr60-baseline-collector-$([guid]::NewGuid().ToString('N'))"
    $null = [IO.Directory]::CreateDirectory($temp)
    $stage = Join-Path $temp 'ux-c05-staging-synthetic'
    $null = [IO.Directory]::CreateDirectory($stage)
    foreach ($file in Get-ChildItem -LiteralPath $StagePath -File) {
        Copy-Item -LiteralPath $file.FullName -Destination $stage
    }
    $target = [ordered]@{
        environmentName = [string]$profile.environmentName
        environmentId = '00000000-0000-0000-0000-000000000101'
        organizationUrl = 'https://synthetic.invalid'
        organizationId = '00000000-0000-0000-0000-000000000102'
        appUniqueName = [string]$profile.appUniqueName
        appId = '00000000-0000-0000-0000-000000000103'
        solutionUniqueName = [string]$profile.solutionUniqueName
    }
    $resources = @()
    $index = 1
    foreach ($name in $resourceNames) {
        $resources += [pscustomobject]@{
            name = $name
            webResourceId = "10000000-0000-0000-0000-$('{0:D12}' -f $index)"
            webResourceIdUnique = "20000000-0000-0000-0000-$('{0:D12}' -f $index)"
        }
        $index++
    }
    $target.resources = $resources
    $operator = [pscustomobject]@{
        PacUserId = '30000000-0000-0000-0000-000000000104'
        AzTenantId = '40000000-0000-0000-0000-000000000101'
        DelegatedAccountSha256 = 'b' * 64
        DelegatedAudience = 'synthetic.invalid'
        DelegatedScopes = @('user_impersonation')
        TokenExpiresAtUtc = [DateTimeOffset]::UtcNow.AddHours(1).ToString('o')
    }
    $otherBytes = @{}
    foreach ($name in $resourceNames) {
        if ($name -ceq 'os_/bso/candidate-console-environment.js' -or
            $name -ceq 'os_/bso/candidate-console.html') { continue }
        $otherBytes[$name] = [Text.UTF8Encoding]::new($false).GetBytes("synthetic:$name")
    }
    $resourceHash = @{}
    foreach ($name in $otherBytes.Keys) { $resourceHash[$name] = Get-TestHash $otherBytes[$name] }
    $assetReferences = @(
        'os_/bso/candidate-console-environment.js',
        'os_/bso/candidate-console-policy.js',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    ) | ForEach-Object {
        $asset = $_.Split('/')[-1]
        $hash = if ($_ -ceq 'os_/bso/candidate-console-environment.js') {
            $configuration = @'
(function (global) {
  "use strict";
  Object.defineProperty(global, "BsoRsCandidateConsoleConfiguration", {
    configurable: false,
    enumerable: false,
    writable: false,
    value: Object.freeze({
      mode: "TEST",
      environmentId: "00000000-0000-0000-0000-000000000101",
      organizationId: "00000000-0000-0000-0000-000000000102",
      organizationUrl: "https://synthetic.invalid",
      candidateCoreEnabled: true,
      syntheticDataOnly: true,
      candidateOperationMode: "BsoSynthetic",
      normalModeEnabled: false,
      devDirectWriteFallbackEnabled: false,
      diagnosticsMode: "OFF"
    })
  });
})(window);
'@
            $otherBytes[$_] = [Text.UTF8Encoding]::new($false).GetBytes($configuration)
            Get-TestHash $otherBytes[$_]
        } else { $resourceHash[$_] }
        "${asset}?v=$($hash.Substring(0, 12))"
    }
    $html = [Text.UTF8Encoding]::new($false).GetBytes(
        '<script src="' + [string]::Join('"></script><script src="', $assetReferences) + '"></script>'
    )
    $targetState = @{}
    foreach ($identity in $resources) {
        $name = [string]$identity.name
        $bytes = if ($name -ceq 'os_/bso/candidate-console.html') { $html } else { $otherBytes[$name] }
        $targetState[$name] = [pscustomobject]@{
            Identity = $identity
            Bytes = $bytes
            Version = '500'
            ETag = 'W/"500"'
        }
    }
    $syntheticProfile = $profile | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    foreach ($pin in $syntheticProfile.baseline.resources) {
        $state = $targetState[[string]$pin.name]
        $hash = Get-TestHash $state.Bytes
        $pin.sha256 = $hash
        $pin.currentSha256 = $hash
        $pin.publishedSha256 = $hash
        $pin.servedSha256 = $hash
        $pin.publishedVersion = '500'
    }
    if ($Mode -ceq 'PinnedBaselineMismatch') {
        $syntheticProfile.baseline.resources[0].sha256 = 'a' * 64
        $syntheticProfile.baseline.resources[0].currentSha256 = 'a' * 64
        $syntheticProfile.baseline.resources[0].publishedSha256 = 'a' * 64
        $syntheticProfile.baseline.resources[0].servedSha256 = 'a' * 64
    }
    $syntheticProfilePath = Join-Path $temp 'synthetic-profile.json'
    [IO.File]::WriteAllText(
        $syntheticProfilePath,
        (ConvertTo-Json -InputObject $syntheticProfile -Depth 20) + "`n",
        [Text.UTF8Encoding]::new($false)
    )
    [pscustomobject]@{
        Root = $temp
        Stage = $stage
        Target = [pscustomobject]$target
        State = $targetState
        Operator = $operator
        Mode = $Mode
        Profile = $syntheticProfile
        ProfilePath = $syntheticProfilePath
    }
}

function New-Transport {
    param([Parameter(Mandatory)][object]$Fixture)
    $buildExpectedUri = ${function:Get-ExpectedSyntheticRequestUri}
    $resourceNamesForTransport = @($resourceNames)
    $transportState = [pscustomobject]@{
        RequestCount = @{}
        WriteCount = 0
        ServedUris = @{}
        ServedUriMismatchCount = 0
        InvalidUriCount = 0
    }
    $handler = {
        param([pscustomobject]$Request)
        if ($Request.Method -cne 'GET') { $transportState.WriteCount++; throw 'PR60_NON_GET_REQUEST_REJECTED' }
        $kind = [string]$Request.Kind
        if (-not $transportState.RequestCount.ContainsKey($kind)) { $transportState.RequestCount[$kind] = 0 }
        $transportState.RequestCount[$kind]++
        $expectedUri = & $buildExpectedUri `
            -Request $Request -Fixture $Fixture -TransportState $transportState
        if ([string]$Request.Uri -cne $expectedUri) {
            $transportState.InvalidUriCount++
            return [pscustomobject]@{
                StatusCode = 404
                Headers = @{}
                Json = [pscustomobject]@{ error = [pscustomobject]@{ code = '0x80040217'; message = 'synthetic route not found' } }
                ErrorCode = '0x80040217'
                CorrelationId = $null
                Bytes = @()
            }
        }
        $httpStatus = switch -Exact ($Fixture.Mode) {
            'Denied' { if ($kind -ceq 'published:os_/bso/candidate-console.css') { 403 } else { 0 } }
            'ObservationHttp403' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 403 } else { 0 } }
            'Http400' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 400 } else { 0 } }
            'Http401' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 401 } else { 0 } }
            'Http403' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 403 } else { 0 } }
            'Http404' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 404 } else { 0 } }
            'Http429' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 429 } else { 0 } }
            'Http500' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 500 } else { 0 } }
            'Http502' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 502 } else { 0 } }
            'Http503' { if ($kind -ceq "identity:$($resourceNamesForTransport[0])") { 503 } else { 0 } }
            default { 0 }
        }
        if ($httpStatus -gt 0) {
            $errorDocument = [pscustomobject]@{ error = [pscustomobject]@{
                code = '0x8004F001'
                message = 'SYNTHETIC PRIVATE MESSAGE; MUST NOT BE RETURNED'
            } }
            return [pscustomobject]@{
                StatusCode = $httpStatus
                Headers = @{ 'x-ms-service-request-id' = '50000000-0000-0000-0000-000000000101' }
                Json = $errorDocument
                ErrorCode = $errorDocument.error.code
                CorrelationId = '50000000-0000-0000-0000-000000000101'
                Bytes = @()
            }
        }
        if ($Fixture.Mode -in @('WrongTarget', 'WrongWhoAmIUser') -and $Request.Kind -ceq 'whoami') {
            return [pscustomobject]@{
                StatusCode = 200
                Headers = @{}
                Json = [pscustomobject]@{
                    OrganizationId = if ($Fixture.Mode -ceq 'WrongTarget') {
                        '00000000-0000-0000-0000-000000000999'
                    } else { $Fixture.Target.organizationId }
                    UserId = '30000000-0000-0000-0000-000000000999'
                }
                Bytes = @()
            }
        }
        $json = $null
        $bytes = [byte[]]@()
        $etag = 'W/"500"'
        $headers = $null
        if ($kind -ceq 'whoami') {
            $json = [pscustomobject]@{
                OrganizationId = $Fixture.Target.organizationId
                UserId = $Fixture.Operator.PacUserId
            }
        } elseif ($kind -ceq 'solution') {
            $json = [pscustomobject]@{ value = @([pscustomobject]@{
                solutionid = '30000000-0000-0000-0000-000000000001'
                uniquename = $Fixture.Target.solutionUniqueName
            }) }
        } elseif ($kind -ceq 'app') {
            $json = [pscustomobject]@{ value = @([pscustomobject]@{
                appmoduleid = $Fixture.Target.appId
                uniquename = $Fixture.Target.appUniqueName
                statecode = 0
            }) }
        } elseif ($kind -ceq 'app-membership') {
            $members = @([pscustomobject]@{
                objectid = if ($Fixture.Mode -ceq 'WrongAppMembership') {
                    '90000000-0000-0000-0000-000000000001'
                } else { $Fixture.Target.appId }
                componenttype = 80
            })
            if ($Fixture.Mode -ceq 'MissingAppMembership') { $members = @() }
            if ($Fixture.Mode -ceq 'AmbiguousAppMembership') { $members += $members[0] }
            $json = [pscustomobject]@{ value = $members }
        } elseif ($kind.StartsWith('identity:', [StringComparison]::Ordinal)) {
            $name = $kind.Substring('identity:'.Length)
            $row = $Fixture.State[$name].Identity
            $value = @([pscustomobject]@{
                name = $name
                webresourceid = $row.webResourceId
                webresourceidunique = $row.webResourceIdUnique
            })
            if ($Fixture.Mode -ceq 'MissingResource' -and $name -ceq $resourceNamesForTransport[0]) { $value = @() }
            if ($Fixture.Mode -ceq 'AmbiguousResource' -and $name -ceq $resourceNamesForTransport[0]) { $value += $value[0] }
            $json = [pscustomobject]@{ value = $value }
        } elseif ($kind.StartsWith('current:', [StringComparison]::Ordinal) -or
            $kind.StartsWith('published:', [StringComparison]::Ordinal)) {
            $name = $kind.Substring($kind.IndexOf(':') + 1)
            $state = $Fixture.State[$name]
            $version = $state.Version
            $rowBytes = $state.Bytes
            if ($Fixture.Mode -ceq 'DraftDrift' -and $kind.StartsWith('current:', [StringComparison]::Ordinal) -and
                $name -ceq $resourceNamesForTransport[0]) {
                $rowBytes = [Text.Encoding]::UTF8.GetBytes('changed draft')
            }
            if ($Fixture.Mode -ceq 'EtagVersionChange' -and
                $kind.StartsWith('current:', [StringComparison]::Ordinal) -and
                $transportState.RequestCount[$kind] -gt 1) {
                $version = '501'
                $etag = 'W/"501"'
            }
            if (($Fixture.Mode -ceq 'MissingCurrentRowETag' -and
                    $kind.StartsWith('current:', [StringComparison]::Ordinal) -and
                    $name -ceq $resourceNamesForTransport[0]) -or
                ($Fixture.Mode -ceq 'MissingPublishedRowETag' -and
                    $kind.StartsWith('published:', [StringComparison]::Ordinal) -and
                    $name -ceq $resourceNamesForTransport[0])) {
                $etag = $null
            }
            $row = [pscustomobject]@{
                webresourceid = $state.Identity.webResourceId
                webresourceidunique = $state.Identity.webResourceIdUnique
                name = $name
                content = [Convert]::ToBase64String($rowBytes)
                componentstate = 0
                versionnumber = $version
                '@odata.etag' = $etag
            }
            if ($kind.StartsWith('current:', [StringComparison]::Ordinal)) {
                $json = [pscustomobject]@{ value = @($row) }
            } else { $json = $row }
        } elseif ($kind.StartsWith('membership:', [StringComparison]::Ordinal)) {
            $name = $kind.Substring('membership:'.Length)
            $members = @([pscustomobject]@{
                objectid = if ($Fixture.Mode -ceq 'WrongMembership') {
                    '90000000-0000-0000-0000-000000000001'
                } else { $Fixture.State[$name].Identity.webResourceId }
                componenttype = 61
            })
            if ($Fixture.Mode -ceq 'MissingMembership') { $members = @() }
            if ($Fixture.Mode -ceq 'AmbiguousMembership') { $members += $members[0] }
            $json = [pscustomobject]@{ value = $members }
        } elseif ($kind.StartsWith('served-observation:', [StringComparison]::Ordinal)) {
            if ($Fixture.Mode -ceq 'ObservationTransportFailure' -and
                $kind -ceq "served-observation:2:$($resourceNamesForTransport[2])") {
                throw 'PR60_OBSERVATION_READ_TRANSPORT_FAILED'
            }
            $parts = $kind -split ':', 3
            $number = [int]$parts[1]
            $name = $parts[2]
            $bytes = [byte[]]$Fixture.State[$name].Bytes
            $servedEtag = 'W/"synthetic-served-etag"'
            if ($Fixture.Mode -ceq 'ObservationChanging' -and
                $number -eq 2 -and $name -ceq $resourceNamesForTransport[1]) {
                $bytes = $bytes + [Text.Encoding]::UTF8.GetBytes('changed between observations')
                $servedEtag = 'W/"changed-served-etag"'
            }
            if ($Fixture.Mode -ceq 'ObservationNoETags') { $servedEtag = '' }
            if ($Fixture.Mode -ceq 'ObservationMixed') {
                if ($number -eq 1 -and $name -ceq $resourceNamesForTransport[0]) {
                    $bytes = [Text.Encoding]::UTF8.GetBytes('changed availability')
                } elseif ($number -eq 1 -and $name -ceq $resourceNamesForTransport[1]) {
                    $servedEtag = ''
                } elseif ($number -eq 1 -and $name -ceq $resourceNamesForTransport[2]) {
                    $bytes = [byte[]]@()
                } elseif ($number -eq 1 -and $name -ceq $resourceNamesForTransport[3]) {
                    $bytes = $bytes + [Text.Encoding]::UTF8.GetBytes('changed css')
                } elseif ($number -eq 1 -and $name -ceq $resourceNamesForTransport[4]) {
                    $bytes = $bytes + [Text.Encoding]::UTF8.GetBytes(' ')
                } elseif ($number -eq 2 -and $name -ceq $resourceNamesForTransport[5]) {
                    $bytes = $bytes + [Text.Encoding]::UTF8.GetBytes('changed javascript')
                }
            }
            $headers = @{
                ETag = $servedEtag
                'Content-Type' = 'application/octet-stream'
                'Content-Encoding' = 'identity'
                'Content-Length' = [string]$bytes.Length
            }
        } elseif ($kind.StartsWith('served:', [StringComparison]::Ordinal) -or
            $kind.StartsWith('served-recheck:', [StringComparison]::Ordinal)) {
            if ($Fixture.Mode -ceq 'Redirect' -and $kind.StartsWith('served:', [StringComparison]::Ordinal)) {
                return [pscustomobject]@{
                    StatusCode = 302
                    Headers = @{
                        ETag = 'W/"synthetic-served-etag"'
                        'Content-Type' = 'text/html; charset=utf-8'
                        'Content-Encoding' = 'identity'
                        'Content-Length' = '0'
                    }
                    Json = $null
                    Bytes = @()
                }
            }
            $name = $kind.Substring($kind.IndexOf(':') + 1)
            if ($Fixture.Mode -ceq 'ServedTransportFailure' -and
                $kind -ceq 'served:os_/bso/candidate-console.html') {
                throw 'PR60_DISCOVERY_READ_TRANSPORT_FAILED:served:os_/bso/candidate-console.html'
            }
            if ($kind.StartsWith('served:', [StringComparison]::Ordinal)) {
                $transportState.ServedUris[$name] = [string]$Request.Uri
            } elseif ($transportState.ServedUris[$name] -cne [string]$Request.Uri) {
                $transportState.ServedUriMismatchCount++
            }
            $bytes = $Fixture.State[$name].Bytes
            if ($Fixture.Mode -ceq 'ServedDrift' -and $kind -ceq "served:$($resourceNamesForTransport[0])") {
                $bytes = [Text.Encoding]::UTF8.GetBytes('changed served')
            }
            if ($Fixture.Mode -ceq 'ServedRecheckDrift' -and
                $kind -ceq 'served-recheck:os_/bso/candidate-console.html') {
                $bytes = [Text.Encoding]::UTF8.GetBytes('changed during served recheck')
            }
            if ($name -ceq 'os_/bso/candidate-console.html' -and
                ($kind.StartsWith('served:', [StringComparison]::Ordinal) -or
                    ($Fixture.Mode -in @('ServedRecheckDrift', 'ServedRecheckEtagDrift') -and
                        $kind -ceq 'served-recheck:os_/bso/candidate-console.html'))) {
                if ($Fixture.Mode -in @(
                        'ServedBytesMismatchEtagPresent',
                        'ServedBothMismatchMissingEtag'
                    )) {
                    $bytes = [Text.Encoding]::UTF8.GetBytes('changed served html')
                }
                if ($Fixture.Mode -ceq 'ServedEmpty') { $bytes = [byte[]]@() }
                $servedEtag = if ($Fixture.Mode -in @(
                        'ServedEtagMissingBytesMatch',
                        'ServedBothMismatchMissingEtag',
                        'ServedRecheckDrift'
                    )) { '' } else { 'W/"synthetic-served-etag"' }
                $contentEncoding = if ($Fixture.Mode -ceq 'ServedBytesMismatchEtagPresent') {
                    'gzip'
                } else { 'identity' }
                if ($Fixture.Mode -ceq 'ServedRecheckEtagDrift' -and
                    $kind -ceq 'served-recheck:os_/bso/candidate-console.html') {
                    $servedEtag = 'W/"changed-served-etag"'
                }
            } else {
                $servedEtag = 'W/"synthetic-served-etag"'
                $contentEncoding = 'identity'
            }
            if ($Fixture.Mode -ceq 'NoServedETags') { $servedEtag = '' }
        } else {
            $servedEtag = $null
            $contentEncoding = $null
        }
        if ($null -eq $headers) { $headers = @{ ETag = $etag; 'Cache-Control' = 'no-cache' } }
        if ($kind.StartsWith('served:', [StringComparison]::Ordinal) -or
            $kind.StartsWith('served-recheck:', [StringComparison]::Ordinal)) {
            $headers.ETag = $servedEtag
            $headers['Content-Type'] = 'text/html; charset=utf-8'
            $headers['Content-Encoding'] = $contentEncoding
            $headers['Content-Length'] = [string]$bytes.Length
        }
        [pscustomobject]@{
            StatusCode = 200
            Headers = $headers
            Json = $json
            Bytes = $bytes
            ErrorCode = $null
            CorrelationId = $null
        }
    }.GetNewClosure()
    [pscustomobject]@{ Handler = $handler; State = $transportState }
}

function Invoke-TestCollection {
    param(
        [Parameter(Mandatory)][object]$Fixture,
        [Parameter(Mandatory)][scriptblock]$Transport,
        [switch]$DiscoveryOnly,
        [string]$OutputPath
    )
    $target = $Fixture.Target
    $arguments = @{}
    if ($DiscoveryOnly) {
        $target = [pscustomobject]@{
            environmentName = $Fixture.Target.environmentName
            environmentId = $Fixture.Target.environmentId
            organizationUrl = $Fixture.Target.organizationUrl
            organizationId = $Fixture.Target.organizationId
            appUniqueName = $Fixture.Target.appUniqueName
            appId = $Fixture.Target.appId
            solutionUniqueName = $Fixture.Target.solutionUniqueName
        }
        $arguments.DiscoveryOnly = $true
        $arguments.OperatorIdentity = $Fixture.Operator
    }
    Invoke-CandidateConsolePr60BaselineCollection @arguments `
        -Profile $Fixture.Profile `
        -ProfilePath $Fixture.ProfilePath `
        -StagePath $Fixture.Stage `
        -Target $target `
        -TargetIdentitySha256 ('a' * 64) `
        -RepositoryRoot $root `
        -OutputDirectory $(if ($OutputPath) { $OutputPath } else {
            Join-Path $Fixture.Root 'collection'
        }) `
        -ReadRequest $Transport
}

function Invoke-TestObservationCollection {
    param(
        [Parameter(Mandatory)][object]$Fixture,
        [Parameter(Mandatory)][scriptblock]$Transport,
        [string]$OutputPath
    )
    $target = [pscustomobject]@{
        environmentName = $Fixture.Target.environmentName
        environmentId = $Fixture.Target.environmentId
        organizationUrl = $Fixture.Target.organizationUrl
        organizationId = $Fixture.Target.organizationId
        appUniqueName = $Fixture.Target.appUniqueName
        appId = $Fixture.Target.appId
        solutionUniqueName = $Fixture.Target.solutionUniqueName
    }
    Invoke-CandidateConsolePr60ObservationCollection `
        -Profile $Fixture.Profile `
        -ProfilePath $Fixture.ProfilePath `
        -StagePath $Fixture.Stage `
        -Target $target `
        -TargetIdentitySha256 ('a' * 64) `
        -RepositoryRoot $root `
        -OutputDirectory $(if ($OutputPath) { $OutputPath } else {
            Join-Path $Fixture.Root 'observation'
        }) `
        -ReadRequest $Transport `
        -OperatorIdentity $Fixture.Operator
}

$modes = @(
    @{ Mode = 'Success'; Error = $null },
    @{ Mode = 'NoServedETags'; Error = $null },
    @{ Mode = 'WrongTarget'; Error = 'PR60_COLLECTION_ORGANIZATION_MISMATCH' },
    @{ Mode = 'MissingResource'; Error = 'PR60_RESOURCE_IDENTITY_MISMATCH:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'AmbiguousResource'; Error = 'PR60_RESOURCE_IDENTITY_MISMATCH:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'DraftDrift'; Error = 'PR60_DRAFT_OR_VERSION_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'ServedDrift'; Error = 'PR60_SERVED_OR_ETAG_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'EtagVersionChange'; Error = 'PR60_RESOURCE_CHANGED_DURING_COLLECTION:os_/bso/candidate-console.html' },
    @{ Mode = 'MissingCurrentRowETag'; Error = 'PR60_DRAFT_OR_VERSION_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'MissingPublishedRowETag'; Error = 'PR60_DRAFT_OR_VERSION_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'PinnedBaselineMismatch'; Error = 'PR60_PROFILE_BASELINE_MISMATCH:os_/bso/candidate-console.html' },
    @{ Mode = 'Denied'; Error = 'PR60_READ_FAILED:published:os_/bso/candidate-console.css:HTTP_403:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' }
)
foreach ($testCase in $modes) {
    $fixture = New-SyntheticSource -Mode $testCase.Mode
    try {
        $transport = New-Transport -Fixture $fixture
        if ($null -eq $testCase.Error) {
            $result = Invoke-TestCollection -Fixture $fixture -Transport $transport.Handler
            Assert-Test ($result.ResourceCount -eq 6 -and $result.CaptureCount -eq 18 -and
                $result.DeploymentEligible -eq $false) 'Write only unsigned non-eligible six-resource evidence'
            $baselinePath = Join-Path $fixture.Root 'collection\installed-baseline-review-required.json'
            $recordPath = Join-Path $fixture.Root 'collection\collection-record.json'
            $baseline = Get-Content -LiteralPath $baselinePath -Raw | ConvertFrom-Json
            $record = Get-Content -LiteralPath $recordPath -Raw | ConvertFrom-Json
            Assert-Test ($baseline.resources.Count -eq 6 -and
                $record.resources.Count -eq 18 -and $record.deploymentEligible -eq $false) `
                'Emit exact verifier baseline plus ETag/version/capture custody record'
            if ($testCase.Mode -ceq 'NoServedETags') {
                Assert-Test (@($baseline.resources | Where-Object {
                        $_.servedHttpETagPresent -or
                        $_.servedHttpETagStatus -cne 'UNAVAILABLE' -or
                        $null -ne $_.servedHttpETag
                    }).Count -eq 0 -and
                    @($record.resources | Where-Object {
                        $_.layer -ceq 'served' -and
                        ($_.etagStatus -cne 'UNAVAILABLE' -or $null -ne $_.etag)
                    }).Count -eq 0) `
                    'Represent absent served validators as explicitly unavailable and null'
            }
            Assert-Test ($transport.State.WriteCount -eq 0 -and
                $transport.State.ServedUriMismatchCount -eq 0 -and
                @($transport.State.RequestCount.Keys | Where-Object { $_ -notmatch '^(whoami|solution|app|identity:|current:|published:|membership:|served:|served-recheck:)' }).Count -eq 0) `
                'Use GET-only transport and repeat exact served URL reads'
        } else {
            $thrown = $null
            try { Invoke-TestCollection -Fixture $fixture -Transport $transport.Handler | Out-Null }
            catch { $thrown = $_.Exception.Message; $stack = $_.ScriptStackTrace }
            if ($thrown -cne $testCase.Error) {
                throw "Expected $($testCase.Error); received $thrown`n$stack"
            }
            Assert-Test ($thrown -ceq $testCase.Error) "Fail closed for $($testCase.Mode)"
            Assert-Test (-not (Test-Path -LiteralPath (Join-Path $fixture.Root 'collection'))) `
                "Do not leave partial evidence for $($testCase.Mode)"
            Assert-Test ($transport.State.WriteCount -eq 0) "No writes for $($testCase.Mode)"
        }
    } finally {
        if (Test-Path -LiteralPath $fixture.Root) {
            Remove-Item -LiteralPath $fixture.Root -Recurse -Force
        }
    }
}

$fixture = New-SyntheticSource -Mode 'Success'
try {
    $target = [pscustomobject]@{
        environmentName = $fixture.Target.environmentName
        environmentId = $fixture.Target.environmentId
        organizationUrl = $fixture.Target.organizationUrl
        organizationId = $fixture.Target.organizationId
        appUniqueName = $fixture.Target.appUniqueName
        appId = $fixture.Target.appId
        solutionUniqueName = $fixture.Target.solutionUniqueName
    }
    $scopeFile = Join-Path $fixture.Root 'confirmed-scope.json'
    [IO.File]::WriteAllText(
        $scopeFile,
        (ConvertTo-Json -InputObject $target -Depth 4),
        [Text.UTF8Encoding]::new($false)
    )
    $scope = Read-CandidateConsolePr60DiscoveryScope `
        -ScopePath $scopeFile -RepositoryRoot $root -Profile $fixture.Profile
    Assert-Test ($scope.Target.organizationUrl -ceq 'https://synthetic.invalid' -and
        $scope.ScopeSha256 -ceq (Get-TestHash ([IO.File]::ReadAllBytes($scopeFile)))) `
        'Load exact externally confirmed scope and bind its raw-file hash'
    Assert-Test (Assert-Throws {
        Read-CandidateConsolePr60DiscoveryScope `
            -ScopePath $profilePath -RepositoryRoot $root -Profile $fixture.Profile
    } 'PR60_DISCOVERY_SCOPE_MUST_BE_OUTSIDE_REPOSITORY') `
        'Reject checked-in files as discovery scope'
    $scopeWithExtraField = $target | ConvertTo-Json -Depth 4 | ConvertFrom-Json
    $scopeWithExtraField | Add-Member -NotePropertyName resources -NotePropertyValue @()
    $extraScopePath = Join-Path $fixture.Root 'scope-with-extra-field.json'
    [IO.File]::WriteAllText(
        $extraScopePath,
        (ConvertTo-Json -InputObject $scopeWithExtraField -Depth 4),
        [Text.UTF8Encoding]::new($false)
    )
    Assert-Test (Assert-Throws {
        Read-CandidateConsolePr60DiscoveryScope `
            -ScopePath $extraScopePath -RepositoryRoot $root -Profile $fixture.Profile
    } 'PR60_DISCOVERY_SCOPE_FIELDS_INVALID') `
        'Reject additional IDs or resource bindings in discovery scope'
    $scopeWithWrongProfile = $target | ConvertTo-Json -Depth 4 | ConvertFrom-Json
    $scopeWithWrongProfile.appUniqueName = 'unlisted-app'
    $wrongProfilePath = Join-Path $fixture.Root 'scope-wrong-app.json'
    [IO.File]::WriteAllText(
        $wrongProfilePath,
        (ConvertTo-Json -InputObject $scopeWithWrongProfile -Depth 4),
        [Text.UTF8Encoding]::new($false)
    )
    Assert-Test (Assert-Throws {
        Read-CandidateConsolePr60DiscoveryScope `
            -ScopePath $wrongProfilePath -RepositoryRoot $root -Profile $fixture.Profile
    } 'PR60_DISCOVERY_SCOPE_PROFILE_MISMATCH') `
        'Reject app or solution scope outside the pinned profile'

    $pac = [pscustomobject]@{
        OrgUrl = 'https://synthetic.invalid/'
        EnvironmentId = $target.environmentId
        EnvironmentName = $target.environmentName
        OrgId = $target.organizationId
        TenantId = '40000000-0000-0000-0000-000000000101'
        UserId = $fixture.Operator.PacUserId
        UserEmail = 'operator@synthetic.invalid'
    }
    $az = [pscustomobject]@{
        Account = [pscustomobject]@{ Type = 'User'; Id = 'operator@synthetic.invalid' }
        Tenant = [pscustomobject]@{ Id = '40000000-0000-0000-0000-000000000101' }
    }
    $now = [DateTimeOffset]::UtcNow
    $claims = [pscustomobject]@{
        tid = $az.Tenant.Id
        aud = 'https://synthetic.invalid'
        scp = 'user_impersonation'
        preferred_username = 'operator@synthetic.invalid'
        nbf = $now.AddMinutes(-2).ToUnixTimeSeconds()
        exp = $now.AddMinutes(20).ToUnixTimeSeconds()
    }
    $contextEvidence = Assert-CandidateConsolePr60DiscoveryOperatorContext `
        -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $claims -Now $now
    Assert-Test ($contextEvidence.PacUserId -ceq $fixture.Operator.PacUserId -and
        $contextEvidence.DelegatedScopes -contains 'user_impersonation') `
        'Accept matching PAC, delegated Az user, tenant, audience, scope, and valid token'

    $badPac = $pac | ConvertTo-Json | ConvertFrom-Json
    $badPac.TenantId = '40000000-0000-0000-0000-000000000999'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $badPac -AzContext $az -TokenClaims $claims -Now $now
    } 'PR60_DISCOVERY_PAC_AZ_SCOPE_MISMATCH') 'Reject a different PAC tenant'
    $badPac = $pac | ConvertTo-Json | ConvertFrom-Json
    $badPac.EnvironmentName = 'Other synthetic environment'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $badPac -AzContext $az -TokenClaims $claims -Now $now
    } 'PR60_DISCOVERY_PAC_AZ_SCOPE_MISMATCH') 'Reject a different PAC environment name'

    $badPac = $pac | ConvertTo-Json | ConvertFrom-Json
    $badPac.OrgId = '00000000-0000-0000-0000-000000000999'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $badPac -AzContext $az -TokenClaims $claims -Now $now
    } 'PR60_DISCOVERY_PAC_IDENTITY_MISMATCH') 'Reject a different PAC organization'
    $badPac = $pac | ConvertTo-Json | ConvertFrom-Json
    $badPac.EnvironmentId = '00000000-0000-0000-0000-000000000999'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $badPac -AzContext $az -TokenClaims $claims -Now $now
    } 'PR60_DISCOVERY_PAC_IDENTITY_MISMATCH') 'Reject a different PAC environment'
    $badAz = $az | ConvertTo-Json -Depth 5 | ConvertFrom-Json
    $badAz.Account.Id = 'other@synthetic.invalid'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $badAz -TokenClaims $claims -Now $now
    } 'PR60_DISCOVERY_AZ_IDENTITY_MISMATCH') 'Reject a different delegated Az user'
    $badAz = $az | ConvertTo-Json -Depth 5 | ConvertFrom-Json
    $badAz.Tenant.Id = '40000000-0000-0000-0000-000000000999'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $badAz -TokenClaims $claims -Now $now
    } 'PR60_DISCOVERY_AZ_IDENTITY_MISMATCH') 'Reject a different delegated Az tenant'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.tid = '40000000-0000-0000-0000-000000000999'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_AZ_IDENTITY_MISMATCH') 'Reject a token for another tenant'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.aud = 'https://other.synthetic.invalid'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID') 'Reject an audience mismatch'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.preferred_username = 'other@synthetic.invalid'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID') 'Reject a token for another user'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.scp = 'openid profile'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID') 'Reject a token without user_impersonation'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.scp = 'user_impersonation additional_scope'
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID') 'Reject broader delegated scopes'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.exp = $now.AddMinutes(-1).ToUnixTimeSeconds()
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID') 'Reject an expired token'
    $badClaims = $claims | ConvertTo-Json | ConvertFrom-Json
    $badClaims.nbf = $now.AddMinutes(1).ToUnixTimeSeconds()
    Assert-Test (Assert-Throws {
        Assert-CandidateConsolePr60DiscoveryOperatorContext `
            -Scope $target -PacIdentity $pac -AzContext $az -TokenClaims $badClaims -Now $now
    } 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID') 'Reject a token not yet valid'
} finally {
    if (Test-Path -LiteralPath $fixture.Root) {
        Remove-Item -LiteralPath $fixture.Root -Recurse -Force
    }
}

$discoveryCases = @(
    @{ Mode = 'Success'; Error = $null },
    @{ Mode = 'WrongTarget'; Error = 'PR60_COLLECTION_ORGANIZATION_MISMATCH' },
    @{ Mode = 'WrongWhoAmIUser'; Error = 'PR60_DISCOVERY_WHOAMI_USER_MISMATCH' },
    @{ Mode = 'Http400'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_400:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http401'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_401:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http403'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_403:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http404'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_404:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http429'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_429:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http500'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_500:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http502'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_502:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'Http503'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_503:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
    @{ Mode = 'WrongAppMembership'; Error = 'PR60_DISCOVERY_APP_SOLUTION_MEMBERSHIP_MISMATCH' },
    @{ Mode = 'MissingAppMembership'; Error = 'PR60_DISCOVERY_APP_SOLUTION_MEMBERSHIP_MISMATCH' },
    @{ Mode = 'AmbiguousAppMembership'; Error = 'PR60_DISCOVERY_APP_SOLUTION_MEMBERSHIP_MISMATCH' },
    @{ Mode = 'MissingResource'; Error = 'PR60_RESOURCE_MISSING_OR_AMBIGUOUS:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'AmbiguousResource'; Error = 'PR60_RESOURCE_MISSING_OR_AMBIGUOUS:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'WrongMembership'; Error = 'PR60_SOLUTION_MEMBERSHIP_MISMATCH:os_/bso/candidate-console.html' },
    @{ Mode = 'MissingMembership'; Error = 'PR60_SOLUTION_MEMBERSHIP_MISMATCH:os_/bso/candidate-console.html' },
    @{ Mode = 'AmbiguousMembership'; Error = 'PR60_SOLUTION_MEMBERSHIP_MISMATCH:os_/bso/candidate-console.html' },
    @{ Mode = 'PinnedBaselineMismatch'; Error = $null },
    @{ Mode = 'DraftDrift'; Error = 'PR60_DRAFT_OR_VERSION_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'ServedDrift'; Error = 'PR60_SERVED_OR_ETAG_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'ServedBytesMismatchEtagPresent'; Error = 'PR60_SERVED_OR_ETAG_DRIFT:os_/bso/candidate-console.html' },
    @{ Mode = 'ServedEtagMissingBytesMatch'; Error = 'PR60_SERVED_RESOURCE_CHANGED_DURING_COLLECTION:os_/bso/candidate-console.html' },
    @{ Mode = 'NoServedETags'; Error = $null },
    @{ Mode = 'ServedBothMismatchMissingEtag'; Error = 'PR60_SERVED_OR_ETAG_DRIFT:os_/bso/candidate-console.html' },
    @{ Mode = 'ServedEmpty'; Error = 'PR60_SERVED_RESOURCE_EMPTY:os_/bso/candidate-console.html' },
    @{ Mode = 'ServedTransportFailure'; Error = 'PR60_DISCOVERY_READ_TRANSPORT_FAILED:served:os_/bso/candidate-console.html' },
    @{ Mode = 'ServedRecheckDrift'; Error = 'PR60_SERVED_RESOURCE_CHANGED_DURING_COLLECTION:os_/bso/candidate-console.html' },
    @{ Mode = 'ServedRecheckEtagDrift'; Error = 'PR60_SERVED_RESOURCE_CHANGED_DURING_COLLECTION:os_/bso/candidate-console.html' },
    @{ Mode = 'EtagVersionChange'; Error = 'PR60_RESOURCE_CHANGED_DURING_COLLECTION:os_/bso/candidate-console.html' },
    @{ Mode = 'Redirect'; Error = 'PR60_READ_FAILED:served:os_/bso/candidate-console.html:HTTP_302' },
    @{ Mode = 'Denied'; Error = 'PR60_READ_FAILED:published:os_/bso/candidate-console.css:HTTP_403:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' }
)
foreach ($testCase in $discoveryCases) {
    $fixture = New-SyntheticSource -Mode $testCase.Mode
    try {
        $transport = New-Transport -Fixture $fixture
        if ($null -eq $testCase.Error) {
            $result = Invoke-TestCollection -Fixture $fixture `
                -Transport $transport.Handler -DiscoveryOnly
            $evidenceDirectory = Join-Path $fixture.Root 'collection'
            $evidencePath = Join-Path $evidenceDirectory 'discovery-evidence.json'
            $evidence = Get-Content -LiteralPath $evidencePath -Raw | ConvertFrom-Json
            Assert-Test ($result.Result -ceq 'UNSIGNED_DISCOVERY_REVIEW_REQUIRED_NOT_DEPLOYMENT_ELIGIBLE' -and
                $result.ResourceCount -eq 6 -and $result.CaptureCount -eq 18 -and
                $result.DeploymentEligible -eq $false -and $result.ApplyAuthorized -eq $false) `
                'Produce only an unsigned, six-resource, deployment-ineligible discovery result'
            Assert-Test (-not (Test-Path -LiteralPath (
                    Join-Path $evidenceDirectory 'installed-baseline-review-required.json'
                )) -and
                (Get-ChildItem -LiteralPath $evidenceDirectory -File).Count -eq 19 -and
                $evidence.purpose -ceq 'CANDIDATE_CONSOLE_PR60_READ_ONLY_DISCOVERY' -and
                $evidence.appSolutionMembershipCount -eq 1 -and
                $evidence.transport.nonGetRequestCount -eq 0 -and
                $evidence.transport.resourceRecheckCount -eq 6) `
                'Keep discovery schema separate from signed baseline and include GET/readback evidence'
            Assert-Test ($transport.State.WriteCount -eq 0 -and
                $transport.State.ServedUriMismatchCount -eq 0 -and
                $transport.State.InvalidUriCount -eq 0) `
                'Use exact synthetic GET URIs and repeat exact served URL reads'
            if ($testCase.Mode -in @('ServedEtagMissingBytesMatch', 'NoServedETags')) {
                Assert-Test ($evidence.schemaVersion -eq 2 -and
                    @($evidence.resources | Where-Object {
                        -not $_.servedHttpETagPresent -and
                        $_.servedHttpETagStatus -ceq 'UNAVAILABLE' -and
                        $null -eq $_.servedETag
                    }).Count -eq $(if ($testCase.Mode -ceq 'NoServedETags') { 6 } else { 1 })) `
                    "Accept exact stable bytes with optional served HTTP ETag for $($testCase.Mode)"
            }
            $verified = Test-CandidateConsolePr60DiscoveryEvidence `
                -EvidenceDirectory $evidenceDirectory -RepositoryRoot $root `
                -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
            Assert-Test ($verified.ResourceCount -eq 6 -and $verified.CaptureCount -eq 18 -and
                $verified.DeploymentEligible -eq $false) 'Verify complete discovery evidence and capture hashes'
            $approvedPolicyManifestPath = Join-Path $fixture.Root 'approved-policy.json'
            $syntheticPolicy = @($evidence.resources | Where-Object {
                [string]$_.name -ceq 'os_/bso/candidate-console-policy.js'
            })
            [IO.File]::WriteAllText(
                $approvedPolicyManifestPath,
                (ConvertTo-Json -InputObject ([pscustomobject]@{
                    resources = @([pscustomobject]@{
                        name = 'os_/bso/candidate-console-policy.js'
                        sha256 = [string]$syntheticPolicy[0].servedSha256
                    })
                }) -Depth 4),
                [Text.UTF8Encoding]::new($false)
            )
            if ($testCase.Mode -ceq 'Success') {
                $compatibility = Test-CandidateConsolePr60OfflineCompatibility `
                    -EvidenceDirectory $evidenceDirectory `
                    -RepositoryRoot $root `
                    -Profile $fixture.Profile `
                    -ProfilePath $fixture.ProfilePath `
                    -StagePath $fixture.Stage `
                    -ApprovedPolicyManifestPath $approvedPolicyManifestPath
                Assert-Test ($compatibility.Result -ceq
                    'PR60_OFFLINE_COMPATIBILITY_REVIEW_PASSED_NOT_DEPLOYMENT_ELIGIBLE' -and
                    $compatibility.ResourceCount -eq 6 -and
                    $compatibility.CaptureCount -eq 18 -and
                    $compatibility.WriteResourceCount -eq 3 -and
                    $compatibility.ReadOnlyDependencyCount -eq 3 -and
                    $compatibility.InstalledWriteBaselineMatched -and
                    $compatibility.InstalledPolicyPinMatched -and
                    $compatibility.InstalledAndSourceCacheBindingsMatched -and
                    $compatibility.CandidateCoreApiContractMatched -and
                    $compatibility.ConfigurationAndPolicyGatesRemainFailClosed -and
                    -not $compatibility.BaselinePrepared -and
                    -not $compatibility.DeploymentEligible -and
                    -not $compatibility.ApplyAuthorized -and
                    (Get-ChildItem -LiteralPath $evidenceDirectory -File).Count -eq 19) `
                    'Review all 18 captures against pinned source and disabled gates without baseline output'
                $legacyEvidenceDirectory = Join-Path $fixture.Root 'legacy-evidence'
                $null = New-Item -ItemType Directory -Path $legacyEvidenceDirectory
                Copy-Item -Path (Join-Path $evidenceDirectory '*') `
                    -Destination $legacyEvidenceDirectory
                $legacyEvidencePath = Join-Path $legacyEvidenceDirectory 'discovery-evidence.json'
                $legacyEvidence = Get-Content -LiteralPath $legacyEvidencePath -Raw | ConvertFrom-Json
                $environmentName = 'os_/bso/candidate-console-environment.js'
                $environmentResource = @($legacyEvidence.resources | Where-Object {
                    [string]$_.name -ceq $environmentName
                })[0]
                $environmentCaptures = @($legacyEvidence.captures | Where-Object {
                    [string]$_.resource -ceq $environmentName
                })
                foreach ($capture in $environmentCaptures) {
                    $capturePath = Join-Path $legacyEvidenceDirectory ([string]$capture.file)
                    $captureBytes = [IO.File]::ReadAllBytes($capturePath) + [byte[]](10)
                    [IO.File]::WriteAllBytes($capturePath, $captureBytes)
                    $capture.sha256 = Get-TestHash $captureBytes
                }
                $updatedEnvironmentHash = [string]$environmentCaptures[0].sha256
                $environmentResource.currentSha256 = $updatedEnvironmentHash
                $environmentResource.publishedSha256 = $updatedEnvironmentHash
                $environmentResource.servedSha256 = $updatedEnvironmentHash
                [IO.File]::WriteAllText(
                    $legacyEvidencePath,
                    (ConvertTo-Json -InputObject $legacyEvidence -Depth 20) + "`n",
                    [Text.UTF8Encoding]::new($false)
                )
                $legacyReview = Test-CandidateConsolePr60OfflineCompatibility `
                    -EvidenceDirectory $legacyEvidenceDirectory `
                    -RepositoryRoot $root `
                    -Profile $fixture.Profile `
                    -ProfilePath $fixture.ProfilePath `
                    -StagePath $fixture.Stage `
                    -ApprovedPolicyManifestPath $approvedPolicyManifestPath
                Assert-Test ($legacyReview.Result -ceq
                    'PR60_OFFLINE_COMPATIBILITY_REVIEW_PASSED_NOT_DEPLOYMENT_ELIGIBLE' -and
                    -not $legacyReview.InstalledAndSourceCacheBindingsMatched -and
                    @($legacyReview.InstalledLegacyCacheFindings | Where-Object {
                        [string]$_.resource -ceq $environmentName -and
                        [string]$_.finding -ceq
                            'LEGACY_HTML_CACHE_LABEL_DIFFERS_FROM_RETAINED_DEPENDENCY_HASH'
                    }).Count -eq 1) `
                    'Report a legacy environment cache-label mismatch without treating stable exact bytes as drift'

                $artifactDirectory = Join-Path $fixture.Root 'target-bound-html'
                $artifact = New-CandidateConsolePr60TargetBoundHtmlArtifact `
                    -EvidenceDirectory $legacyEvidenceDirectory `
                    -RepositoryRoot $root `
                    -Profile $fixture.Profile `
                    -ProfilePath $fixture.ProfilePath `
                    -StagePath $fixture.Stage `
                    -ApprovedPolicyManifestPath $approvedPolicyManifestPath `
                    -OutputDirectory $artifactDirectory
                $artifactHtmlBytes = [IO.File]::ReadAllBytes($artifact.HtmlPath)
                $artifactHtml = [Text.UTF8Encoding]::new($false, $true).GetString($artifactHtmlBytes)
                $artifactManifestBytes = [IO.File]::ReadAllBytes($artifact.ManifestPath)
                $artifactManifest = [Text.UTF8Encoding]::new($false, $true).GetString(
                    $artifactManifestBytes
                ) | ConvertFrom-Json
                $artifactEnvironment = @($artifactManifest.dependencyCacheBindings | Where-Object {
                    [string]$_.name -ceq $environmentName
                })[0]
                $artifactPolicy = @($artifactManifest.dependencyCacheBindings | Where-Object {
                    [string]$_.name -ceq 'os_/bso/candidate-console-policy.js'
                })[0]
                $artifactCssPin = @($fixture.Profile.stage.resources | Where-Object {
                    [string]$_.path -ceq 'candidate-console.css'
                })[0]
                $artifactJsPin = @($fixture.Profile.stage.resources | Where-Object {
                    [string]$_.path -ceq 'candidate-console.js'
                })[0]
                Assert-Test ($artifact.Result -ceq
                    'PR60_TARGET_BOUND_HTML_ARTIFACT_CREATED_REVIEW_ONLY' -and
                    $artifactManifest.schemaVersion -eq 1 -and
                    -not ($artifactManifest.PSObject.Properties.Name -contains 'evidence') -and
                    $artifactManifest.source.stageInventorySha256 -ceq $legacyReview.StageInventorySha256 -and
                    $artifactManifest.target.environmentId -ceq $legacyEvidence.target.environmentId -and
                    $artifactManifest.html.sha256 -ceq (Get-TestHash $artifactHtmlBytes) -and
                    $artifactEnvironment.targetCacheToken -ceq $updatedEnvironmentHash.Substring(0, 12) -and
                    $artifactPolicy.targetCacheToken -ceq
                        $artifactPolicy.servedSha256.Substring(0, 12) -and
                    $artifactHtml.Contains(
                        "candidate-console-environment.js?v=$($updatedEnvironmentHash.Substring(0, 12))"
                    ) -and
                    $artifactHtml.Contains(
                        "candidate-console-policy.js?v=$($artifactPolicy.servedSha256.Substring(0, 12))"
                    ) -and
                    $artifactHtml.Contains("candidate-console.css?v=$($artifactCssPin.sha256.Substring(0, 12))") -and
                    $artifactHtml.Contains("candidate-console.js?v=$($artifactJsPin.sha256.Substring(0, 12))") -and
                    -not $artifactManifest.deploymentEligible -and
                    -not $artifactManifest.applyAuthorized -and
                    (Get-ChildItem -LiteralPath $artifactDirectory -File).Count -eq 2) `
                    'Create a target-bound artifact with only env/policy token changes and preserved staged CSS/JS tokens'

                $artifactResourcePins = @{}
                foreach ($pin in $fixture.Profile.resources) {
                    $artifactResourcePins[[string]$pin.name] = [pscustomobject]@{
                        Sha256 = [string]$pin.sha256
                    }
                }
                $syntheticInstalledBaseline = [pscustomobject]@{
                    target = $legacyEvidence.target
                    resources = @($legacyEvidence.resources)
                }
                $artifactValidation = @{
                    ManifestPath = $artifact.ManifestPath
                    RepositoryRoot = $root
                    SourceHtmlPath = Join-Path $fixture.Stage 'candidate-console.html'
                    ProfileSha256 = Get-TestHash ([IO.File]::ReadAllBytes($fixture.ProfilePath))
                    StageInventorySha256 = [string]$legacyReview.StageInventorySha256
                    InstalledBaseline = $syntheticInstalledBaseline
                    ResourcePins = $artifactResourcePins
                    TargetEnvironmentName = [string]$legacyEvidence.target.environmentName
                    TargetEnvironmentId = [string]$legacyEvidence.target.environmentId
                    TargetOrganizationUrl = [string]$legacyEvidence.target.organizationUrl
                    TargetOrganizationId = [string]$legacyEvidence.target.organizationId
                    TargetAppUniqueName = [string]$legacyEvidence.target.appUniqueName
                    TargetAppId = [string]$legacyEvidence.target.appId
                    TargetSolutionUniqueName = [string]$legacyEvidence.target.solutionUniqueName
                }
                Assert-Test ($null -ne (
                    Test-CandidateConsolePr60TargetBoundHtmlArtifact @artifactValidation
                )) `
                    'Accept only the versioned artifact matching the synthetic signed-baseline target and source pins'
                Assert-Test (Assert-Throws {
                    New-CandidateConsolePr60TargetBoundHtmlArtifact `
                        -EvidenceDirectory $legacyEvidenceDirectory `
                        -RepositoryRoot $root `
                        -Profile $fixture.Profile `
                        -ProfilePath $fixture.ProfilePath `
                        -StagePath $fixture.Stage `
                        -ApprovedPolicyManifestPath $approvedPolicyManifestPath `
                        -OutputDirectory $root
                } 'PR60_HTML_ARTIFACT_OUTPUT_DIRECTORY_INVALID') `
                    'Refuse an artifact output directory inside the repository'
                Assert-Test ($transport.State.WriteCount -eq 0 -and
                    [int](@($transport.State.RequestCount.Values | Measure-Object -Sum).Sum) -eq 52) `
                    'Generate and validate the artifact without target requests or mutations'
                [IO.File]::WriteAllBytes($artifact.HtmlPath, $artifactHtmlBytes + [byte[]](32))
                Assert-Test (Assert-Throws {
                    Test-CandidateConsolePr60TargetBoundHtmlArtifact @artifactValidation
                } 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_INVALID') `
                    'Reject tampered generated HTML before it reaches the PR60 deployer'
                [IO.File]::WriteAllBytes($artifact.HtmlPath, $artifactHtmlBytes)
                $originalArtifactManifest = $artifactManifestBytes
                $artifactManifest.target.environmentId = '00000000-0000-0000-0000-000000000999'
                [IO.File]::WriteAllText(
                    $artifact.ManifestPath,
                    (ConvertTo-Json -InputObject $artifactManifest -Depth 10) + "`n",
                    [Text.UTF8Encoding]::new($false)
                )
                Assert-Test (Assert-Throws {
                    Test-CandidateConsolePr60TargetBoundHtmlArtifact @artifactValidation
                } 'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_TARGET_MISMATCH') `
                    'Reject an artifact manifest bound to a different target'
                [IO.File]::WriteAllBytes($artifact.ManifestPath, $originalArtifactManifest)
                $artifactManifest = [Text.UTF8Encoding]::new($false, $true).GetString(
                    $originalArtifactManifest
                ) | ConvertFrom-Json
                $artifactManifest.writeAllowlist += 'os_/bso/candidate-console-policy.js'
                [IO.File]::WriteAllText(
                    $artifact.ManifestPath,
                    (ConvertTo-Json -InputObject $artifactManifest -Depth 10) + "`n",
                    [Text.UTF8Encoding]::new($false)
                )
                $expandedAllowlistFailure = 'NO_THROW'
                try {
                    Test-CandidateConsolePr60TargetBoundHtmlArtifact @artifactValidation
                } catch { $expandedAllowlistFailure = $_.Exception.Message }
                Assert-Test ($expandedAllowlistFailure -ceq
                    'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_INVALID') `
                    "Reject an expanded artifact write allowlist (observed: $expandedAllowlistFailure)"
                [IO.File]::WriteAllBytes($artifact.ManifestPath, $originalArtifactManifest)
                $artifactManifest = [Text.UTF8Encoding]::new($false, $true).GetString(
                    $originalArtifactManifest
                ) | ConvertFrom-Json
                $artifactManifest.dependencyCacheBindings[0].servedSha256 = 'f' * 64
                [IO.File]::WriteAllText(
                    $artifact.ManifestPath,
                    (ConvertTo-Json -InputObject $artifactManifest -Depth 10) + "`n",
                    [Text.UTF8Encoding]::new($false)
                )
                $dependencyMismatch = $null
                try {
                    Test-CandidateConsolePr60TargetBoundHtmlArtifact @artifactValidation
                } catch { $dependencyMismatch = $_.Exception.Message }
                Assert-Test ($dependencyMismatch -ceq
                    'CANDIDATE_CONSOLE_PR60_HTML_ARTIFACT_DEPENDENCY_MISMATCH') `
                    'Reject dependency pins that differ from the signed installed baseline'
                [IO.File]::WriteAllBytes($artifact.ManifestPath, $originalArtifactManifest)

                $wrongPolicyManifestPath = Join-Path $fixture.Root 'wrong-policy.json'
                [IO.File]::WriteAllText(
                    $wrongPolicyManifestPath,
                    (ConvertTo-Json -InputObject ([pscustomobject]@{
                        resources = @([pscustomobject]@{
                            name = 'os_/bso/candidate-console-policy.js'
                            sha256 = '0' * 64
                        })
                    }) -Depth 4),
                    [Text.UTF8Encoding]::new($false)
                )
                Assert-Test (Assert-Throws {
                    Test-CandidateConsolePr60OfflineCompatibility `
                        -EvidenceDirectory $evidenceDirectory `
                        -RepositoryRoot $root `
                        -Profile $fixture.Profile `
                        -ProfilePath $fixture.ProfilePath `
                        -StagePath $fixture.Stage `
                        -ApprovedPolicyManifestPath $wrongPolicyManifestPath
                } 'PR60_COMPAT_INSTALLED_POLICY_PIN_MISMATCH') `
                    'Reject installed policy bytes outside the approved historical policy pin'
            } elseif ($testCase.Mode -ceq 'PinnedBaselineMismatch') {
                Assert-Test (Assert-Throws {
                    Test-CandidateConsolePr60OfflineCompatibility `
                        -EvidenceDirectory $evidenceDirectory `
                        -RepositoryRoot $root `
                        -Profile $fixture.Profile `
                        -ProfilePath $fixture.ProfilePath `
                        -StagePath $fixture.Stage `
                        -ApprovedPolicyManifestPath $approvedPolicyManifestPath
                } 'PR60_COMPAT_INSTALLED_WRITE_BASELINE_MISMATCH') `
                    'Reject a discovery capture set that differs from the three-resource installed baseline'
            }
            if (-not [OperatingSystem]::IsWindows()) {
                $linkedEvidenceDirectory = Join-Path $fixture.Root 'linked-collection'
                $null = New-Item -ItemType SymbolicLink -Path $linkedEvidenceDirectory `
                    -Target $evidenceDirectory
                Assert-Test (Assert-Throws {
                    Test-CandidateConsolePr60DiscoveryEvidence `
                        -EvidenceDirectory $linkedEvidenceDirectory -RepositoryRoot $root `
                        -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
                } 'PR60_DISCOVERY_EVIDENCE_LINKED_PATH_REJECTED') `
                    'Reject evidence reached through a linked external directory'
                Remove-Item -LiteralPath $linkedEvidenceDirectory -Force
            }

            $originalEvidence = [IO.File]::ReadAllBytes($evidencePath)
            $tampered = $evidence | ConvertTo-Json -Depth 20 | ConvertFrom-Json
            $tampered.deploymentEligible = $true
            [IO.File]::WriteAllText(
                $evidencePath,
                (ConvertTo-Json -InputObject $tampered -Depth 20) + "`n",
                [Text.UTF8Encoding]::new($false)
            )
            Assert-Test (Assert-Throws {
                Test-CandidateConsolePr60DiscoveryEvidence `
                    -EvidenceDirectory $evidenceDirectory -RepositoryRoot $root `
                    -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
            } 'PR60_DISCOVERY_EVIDENCE_INVALID') 'Reject an accidentally enabled discovery document'
            [IO.File]::WriteAllBytes($evidencePath, $originalEvidence)

            $missingETagEvidence = $evidence | ConvertTo-Json -Depth 20 | ConvertFrom-Json
            if ($missingETagEvidence.resources[0].servedHttpETagPresent) {
                $missingETagEvidence.resources[0].servedHttpETagStatus = 'UNAVAILABLE'
            } else {
                $missingETagEvidence.resources[0].servedHttpETagPresent = $true
            }
            [IO.File]::WriteAllText(
                $evidencePath,
                (ConvertTo-Json -InputObject $missingETagEvidence -Depth 20) + "`n",
                [Text.UTF8Encoding]::new($false)
            )
            Assert-Test (Assert-Throws {
                Test-CandidateConsolePr60DiscoveryEvidence `
                    -EvidenceDirectory $evidenceDirectory -RepositoryRoot $root `
                    -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
            } 'PR60_DISCOVERY_EVIDENCE_RESOURCE_INVALID') `
                'Reject inconsistent optional served-ETag presence metadata'
            [IO.File]::WriteAllBytes($evidencePath, $originalEvidence)

            $capture = Get-ChildItem -LiteralPath $evidenceDirectory -Filter '*.bin' |
                Select-Object -First 1
            $originalCapture = [IO.File]::ReadAllBytes($capture.FullName)
            [IO.File]::WriteAllBytes($capture.FullName, [byte[]]@(1, 2, 3))
            Assert-Test (Assert-Throws {
                Test-CandidateConsolePr60DiscoveryEvidence `
                    -EvidenceDirectory $evidenceDirectory -RepositoryRoot $root `
                    -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
            } 'PR60_DISCOVERY_EVIDENCE_CAPTURE_HASH_MISMATCH') 'Reject tampered resource bytes'
            [IO.File]::WriteAllBytes($capture.FullName, $originalCapture)

            $extraFile = Join-Path $evidenceDirectory 'extra.bin'
            [IO.File]::WriteAllBytes($extraFile, [byte[]]@(1))
            Assert-Test (Assert-Throws {
                Test-CandidateConsolePr60DiscoveryEvidence `
                    -EvidenceDirectory $evidenceDirectory -RepositoryRoot $root `
                    -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
            } 'PR60_DISCOVERY_EVIDENCE_FILE_SET_INVALID') 'Reject unexpected evidence files'
            Remove-Item -LiteralPath $extraFile

            $captureToRemove = Get-ChildItem -LiteralPath $evidenceDirectory -Filter '*.bin' |
                Select-Object -First 1
            Remove-Item -LiteralPath $captureToRemove.FullName
            Assert-Test (Assert-Throws {
                Test-CandidateConsolePr60DiscoveryEvidence `
                    -EvidenceDirectory $evidenceDirectory -RepositoryRoot $root `
                    -Profile $fixture.Profile -ProfilePath $fixture.ProfilePath -StagePath $fixture.Stage
            } 'PR60_DISCOVERY_EVIDENCE_CAPTURE_MISSING') 'Reject missing resource bytes'

            $cmsRequest = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
                'CN=synthetic discovery-only test signer',
                [Security.Cryptography.RSA]::Create(2048),
                [Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.RSASignaturePadding]::Pkcs1
            )
            $certificate = $cmsRequest.CreateSelfSigned(
                [DateTimeOffset]::UtcNow.AddMinutes(-1),
                [DateTimeOffset]::UtcNow.AddHours(1)
            )
            $cms = [Security.Cryptography.Pkcs.SignedCms]::new(
                [Security.Cryptography.Pkcs.ContentInfo]::new($originalEvidence),
                $true
            )
            $cms.ComputeSignature([Security.Cryptography.Pkcs.CmsSigner]::new($certificate))
            $signaturePath = "$evidencePath.p7s"
            [IO.File]::WriteAllBytes($signaturePath, $cms.Encode())
            Import-Module (Join-Path $root 'scripts\CandidateConsoleReleaseManifest.psm1') -Force
            $baselineSignatureRejection = $null
            try {
                Read-CandidateConsolePr60SignedEvidence `
                    -EvidencePath $evidencePath -SignaturePath $signaturePath `
                    -TrustedSignerThumbprint $certificate.Thumbprint -RepositoryRoot $root `
                    -Purpose 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
            } catch {
                $baselineSignatureRejection = $_.Exception.Message
            }
            Assert-Test ($baselineSignatureRejection -ceq
                'CANDIDATE_CONSOLE_PR60_SIGNED_EVIDENCE_INVALID') `
                "Reject discovery evidence as a baseline (observed: $baselineSignatureRejection)"
            Remove-Item -LiteralPath $signaturePath -Force

            $unsafeOutput = Join-Path $root 'ux-c05-discovery-output-test'
            Assert-Test (Assert-Throws {
                Invoke-TestCollection -Fixture $fixture -Transport $transport.Handler `
                    -DiscoveryOnly -OutputPath $unsafeOutput
            } 'PR60_COLLECTION_OUTPUT_MUST_BE_OUTSIDE_REPOSITORY') `
                'Refuse discovery output inside the repository'
            Assert-Test (-not (Test-Path -LiteralPath $unsafeOutput) -and
                $transport.State.WriteCount -eq 0) `
                'Do not leave output or issue mutations for an unsafe destination'
        } else {
            $thrown = $null
            try {
                Invoke-TestCollection -Fixture $fixture `
                    -Transport $transport.Handler -DiscoveryOnly | Out-Null
            } catch {
                $thrown = $_.Exception.Message
            }
            if ($thrown -cne $testCase.Error) {
                throw "Expected $($testCase.Error); received $thrown"
            }
            Assert-Test ($thrown -ceq $testCase.Error) "Discovery refuses $($testCase.Mode)"
            Assert-Test ($thrown -notmatch 'SYNTHETIC PRIVATE MESSAGE|synthetic\.invalid|Bearer') `
                "Sanitize HTTP diagnostics for $($testCase.Mode)"
            Assert-Test (-not (Test-Path -LiteralPath (Join-Path $fixture.Root 'collection'))) `
                "No partial discovery evidence for $($testCase.Mode)"
            if ($testCase.Mode -in @(
                    'ServedBytesMismatchEtagPresent',
                    'ServedEtagMissingBytesMatch',
                    'ServedBothMismatchMissingEtag',
                    'ServedEmpty',
                    'ServedTransportFailure',
                    'ServedRecheckDrift',
                    'ServedRecheckEtagDrift',
                    'Redirect'
                )) {
                $diagnosticPath = Join-Path $fixture.Root 'collection.served-diagnostic.json'
                Assert-Test (Test-Path -LiteralPath $diagnosticPath) `
                    "Write failure-only diagnostic for $($testCase.Mode)"
                $diagnosticText = Get-Content -LiteralPath $diagnosticPath -Raw
                $diagnostic = $diagnosticText | ConvertFrom-Json
                $expectedEtagPresent = $testCase.Mode -notin @(
                    'ServedEtagMissingBytesMatch',
                    'ServedBothMismatchMissingEtag'
                )
                $expectedBytesMatch = $testCase.Mode -in @(
                    'ServedEtagMissingBytesMatch'
                )
                if ($testCase.Mode -ceq 'ServedTransportFailure') {
                    $expectedEtagPresent = $null
                    $expectedBytesMatch = $null
                } elseif ($testCase.Mode -ceq 'Redirect') {
                    $expectedEtagPresent = $true
                    $expectedBytesMatch = $null
                }
                $expectedContentType = switch -Exact ($testCase.Mode) {
                    'ServedTransportFailure' { 'UNAVAILABLE' }
                    default { 'HTML' }
                }
                $expectedEncodingHeaderPresent = switch -Exact ($testCase.Mode) {
                    'ServedTransportFailure' { $null }
                    default { $true }
                }
                $expectedEncodingClass = switch -Exact ($testCase.Mode) {
                    'ServedBytesMismatchEtagPresent' { 'GZIP' }
                    'ServedTransportFailure' { $null }
                    default { 'IDENTITY' }
                }
                $expectedFailure = switch -Exact ($testCase.Mode) {
                    'ServedBytesMismatchEtagPresent' { 'SERVED_BYTES_MISMATCH' }
                    'ServedBothMismatchMissingEtag' { 'SERVED_BYTES_MISMATCH' }
                    'ServedEmpty' { 'SERVED_RESPONSE_EMPTY' }
                    'ServedTransportFailure' { 'SERVED_TRANSPORT_FAILURE' }
                    'ServedEtagMissingBytesMatch' { 'SERVED_READBACK_DRIFT' }
                    'ServedRecheckDrift' { 'SERVED_READBACK_DRIFT' }
                    'ServedRecheckEtagDrift' { 'SERVED_READBACK_DRIFT' }
                    'Redirect' { 'SERVED_HTTP_FAILURE' }
                }
                if ($testCase.Mode -ceq 'ServedRecheckDrift') {
                    $expectedEtagPresent = $false
                    $expectedBytesMatch = $false
                } elseif ($testCase.Mode -ceq 'ServedRecheckEtagDrift') {
                    $expectedEtagPresent = $true
                    $expectedBytesMatch = $true
                } elseif ($testCase.Mode -ceq 'ServedEtagMissingBytesMatch') {
                    $expectedEtagPresent = $true
                    $expectedBytesMatch = $true
                }
                Assert-Test ($diagnostic.purpose -ceq
                    'CANDIDATE_CONSOLE_PR60_SERVED_FAILURE_DIAGNOSTIC' -and
                    $diagnostic.classification -ceq 'LOCAL_DIAGNOSTIC_ONLY_NOT_EVIDENCE' -and
                    $diagnostic.deploymentEligible -eq $false -and
                    $diagnostic.applyAuthorized -eq $false -and
                    $diagnostic.resource -ceq 'os_/bso/candidate-console.html' -and
                    $diagnostic.failureCategory -ceq $expectedFailure -and
                    $diagnostic.request.method -ceq 'GET' -and
                    $diagnostic.request.responseStatusCode -eq $(switch -Exact ($testCase.Mode) {
                        'ServedTransportFailure' { $null }
                        'Redirect' { 302 }
                        default { 200 }
                    }) -and
                    $diagnostic.layers.current.sha256 -ceq
                        (Get-TestHash $fixture.State['os_/bso/candidate-console.html'].Bytes) -and
                    $diagnostic.layers.published.sha256 -ceq
                        (Get-TestHash $fixture.State['os_/bso/candidate-console.html'].Bytes) -and
                    $diagnostic.layers.current.rowETagPresent -and
                    $diagnostic.layers.published.rowETagPresent -and
                    $diagnostic.layers.served.httpETagPresent -eq $expectedEtagPresent -and
                    $diagnostic.comparisons.servedBytesMatchPublished -eq $expectedBytesMatch) `
                    "Distinguish safe served failure dimensions for $($testCase.Mode)"
                $encodingClassMatches = if ($null -eq $expectedEncodingClass) {
                    $diagnostic.layers.served.headers.contentEncodingClasses.Count -eq 0
                } else {
                    $diagnostic.layers.served.headers.contentEncodingClasses -contains
                        $expectedEncodingClass
                }
                Assert-Test ($diagnostic.layers.served.headers.contentTypeClass -ceq
                        $expectedContentType -and
                    $diagnostic.layers.served.headers.contentEncodingHeaderPresent -eq
                    $expectedEncodingHeaderPresent -and
                    $encodingClassMatches) `
                    "Classify response headers without retaining their raw values for $($testCase.Mode)"
                Assert-Test ($diagnosticText -notmatch
                    'synthetic\.invalid|synthetic-served-etag|changed served html|Bearer|00000000-0000-0000-0000-00000000010[123]') `
                    "Exclude URLs, raw ETags, response bodies, credentials, and target IDs for $($testCase.Mode)"
                Assert-Test ((Get-Item -LiteralPath $diagnosticPath).Length -le 16384) `
                    "Keep diagnostic size bounded for $($testCase.Mode)"
                $expectedRequestCount = if ($testCase.Mode -in @(
                        'ServedEtagMissingBytesMatch', 'ServedRecheckDrift', 'ServedRecheckEtagDrift'
                    )) { 35 } else { 9 }
                $expectedRepeatedKinds = if ($testCase.Mode -in @(
                        'ServedEtagMissingBytesMatch', 'ServedRecheckDrift', 'ServedRecheckEtagDrift'
                    )) {
                    @(
                        'current:os_/bso/candidate-console.html',
                        'published:os_/bso/candidate-console.html'
                    )
                } else { @() }
                $actualRepeatedKinds = @($transport.State.RequestCount.Keys | Where-Object {
                    $transport.State.RequestCount[$_] -ne 1
                })
                $repeatCountsValid = [string]::Join('|', @($actualRepeatedKinds | Sort-Object)) -ceq
                    [string]::Join('|', @($expectedRepeatedKinds | Sort-Object))
                if ($testCase.Mode -in @(
                        'ServedEtagMissingBytesMatch', 'ServedRecheckDrift', 'ServedRecheckEtagDrift'
                    )) {
                    $repeatCountsValid = $repeatCountsValid -and
                        $transport.State.RequestCount['current:os_/bso/candidate-console.html'] -eq 2 -and
                        $transport.State.RequestCount['published:os_/bso/candidate-console.html'] -eq 2
                }
                Assert-Test ($transport.State.RequestCount["served:os_/bso/candidate-console.html"] -eq 1 -and
                    $transport.State.RequestCount.Keys.Count -eq $expectedRequestCount -and
                    $repeatCountsValid -and $transport.State.WriteCount -eq 0) `
                    "Use only protocol-required GETs and no mutation for $($testCase.Mode)"
                if ($testCase.Mode -in @(
                        'ServedEtagMissingBytesMatch', 'ServedRecheckDrift', 'ServedRecheckEtagDrift'
                    )) {
                    Assert-Test ($transport.State.RequestCount[
                            'served-recheck:os_/bso/candidate-console.html'
                        ] -eq 1 -and
                        $diagnostic.comparisons.servedBytesMatchPreviousObservation -eq
                            ($testCase.Mode -cne 'ServedRecheckDrift') -and
                        $diagnostic.comparisons.servedHttpETagMatchesPreviousObservation -eq
                            ($testCase.Mode -ceq 'ServedRecheckDrift')) `
                        'Diagnose the existing single served readback without another request'
                }
                if ($testCase.Mode -ceq 'ServedEmpty') {
                    Assert-Test ($diagnostic.layers.served.byteLength -eq 0 -and
                        $diagnostic.layers.served.sha256 -ceq
                            (Get-TestHash ([byte[]]@()))) `
                        'Record exact empty-body length and SHA-256 without normalizing content'
                }
            }

            $observationCases = @(
                @{ Mode = 'Success'; Error = $null },
                @{ Mode = 'ObservationNoETags'; Error = $null },
                @{ Mode = 'ObservationMixed'; Error = $null },
                @{ Mode = 'ObservationChanging'; Error = $null },
                @{ Mode = 'WrongWhoAmIUser'; Error = 'PR60_DISCOVERY_WHOAMI_USER_MISMATCH' },
                @{ Mode = 'ObservationHttp403'; Error = 'PR60_READ_FAILED:identity:os_/bso/candidate-console-availability.js:HTTP_403:CODE_0x8004f001:CORRELATION_50000000-0000-0000-0000-000000000101' },
                @{ Mode = 'ObservationTransportFailure'; Error = 'PR60_OBSERVATION_READ_TRANSPORT_FAILED' }
            )
            foreach ($testCase in $observationCases) {
                $fixture = New-SyntheticSource -Mode $testCase.Mode
                try {
                    $transport = New-Transport -Fixture $fixture
                    if ($null -eq $testCase.Error) {
                        $result = Invoke-TestObservationCollection -Fixture $fixture `
                            -Transport $transport.Handler
                        $evidencePath = Join-Path $fixture.Root 'observation\observation-diagnostic.json'
                        $evidenceText = Get-Content -LiteralPath $evidencePath -Raw
                        $evidence = $evidenceText | ConvertFrom-Json
                        Assert-Test ($result.Result -ceq
                            'UNSIGNED_OBSERVATION_DIAGNOSTIC_COMPLETE_NOT_DEPLOYMENT_ELIGIBLE' -and
                            $result.ResourceCount -eq 6 -and $result.ObservationCount -eq 12 -and
                            $result.Complete -and -not $result.DeploymentEligible -and
                            -not $result.ApplyAuthorized) `
                            "Complete read-only observations for $($testCase.Mode)"
                        Assert-Test ($evidence.purpose -ceq 'CANDIDATE_CONSOLE_PR60_READ_ONLY_OBSERVATION' -and
                            $evidence.classification -ceq 'UNSIGNED_DIAGNOSTIC_ONLY_NOT_EVIDENCE' -and
                            -not $evidence.deploymentEligible -and -not $evidence.applyAuthorized -and
                            -not $evidence.promotionAllowed -and $evidence.completeness.complete -and
                            $evidence.completeness.resourceCountObserved -eq 6 -and
                            @($evidence.resources | Where-Object {
                                @($_.observations).Count -ne 2
                            }).Count -eq 0 -and
                            @(Get-ChildItem -LiteralPath (Split-Path -Parent $evidencePath) -File).Count -eq 1) `
                            "Keep complete observations distinct from release evidence for $($testCase.Mode)"
                        if ($testCase.Mode -ceq 'ObservationNoETags') {
                            Assert-Test (@($evidence.resources | Where-Object {
                                    $_.consistency -cne 'CONSISTENT' -or
                                    $_.changedBetweenObservations -or
                                    @($_.observations | Where-Object {
                                        $_.served.httpETagPresent -or
                                        $_.served.httpETagStatus -cne 'UNAVAILABLE'
                                    }).Count -gt 0
                                }).Count -eq 0) `
                                'Treat stable exact observations without served HTTP ETags as consistent'
                        }
                        Assert-Test (([int](@($transport.State.RequestCount.Values |
                                Measure-Object -Sum).Sum)) -eq 52 -and
                            $transport.State.WriteCount -eq 0 -and
                            $transport.State.InvalidUriCount -eq 0 -and
                            $evidence.transport.requestCount -eq 52 -and
                            $evidence.transport.nonGetRequestCount -eq 0 -and
                            $evidence.transport.observationReadCount -eq 12 -and
                            @($evidence.transport.requests | Where-Object { $_.method -cne 'GET' }).Count -eq 0 -and
                            @($evidence.transport.requests | Where-Object {
                                $_.kind -like 'served-observation:1:*'
                            }).Count -eq 6 -and
                            @($evidence.transport.requests | Where-Object {
                                $_.kind -like 'served-observation:2:*'
                            }).Count -eq 6) `
                            "Use the exact 52-request GET-only allowlist for $($testCase.Mode)"
                        Assert-Test ($evidenceText -notmatch
                            'SYNTHETIC PRIVATE MESSAGE|Bearer|synthetic-served-etag|changed availability|changed between observations') `
                            "Exclude response bodies, raw ETags, and credentials from $($testCase.Mode)"

                        $resources = @{}
                        foreach ($resource in $evidence.resources) { $resources[$resource.name] = $resource }
                        if ($testCase.Mode -ceq 'Success') {
                            Assert-Test ($evidence.consistency.resourceCountConsistent -eq 6 -and
                                $evidence.consistency.resourceCountInconsistent -eq 0 -and
                                @($evidence.findings | Where-Object { $_.codes.Count -gt 0 }).Count -eq 0) `
                                'Classify complete matching observations as consistent'

                            $unsafeObservationPath = Join-Path $root 'ux-c05-observation-output-test'
                            Assert-Test (Assert-Throws {
                                Invoke-TestObservationCollection -Fixture $fixture `
                                    -Transport $transport.Handler -OutputPath $unsafeObservationPath
                            } 'PR60_COLLECTION_OUTPUT_MUST_BE_OUTSIDE_REPOSITORY') `
                                'Refuse observation output inside the repository'
                            $existingObservationPath = Join-Path $fixture.Root 'existing-observation'
                            $null = [IO.Directory]::CreateDirectory($existingObservationPath)
                            Assert-Test (Assert-Throws {
                                Invoke-TestObservationCollection -Fixture $fixture `
                                    -Transport $transport.Handler -OutputPath $existingObservationPath
                            } 'PR60_COLLECTION_OUTPUT_ALREADY_EXISTS') `
                                'Refuse to overwrite existing observation output'
                            if (-not [OperatingSystem]::IsWindows()) {
                                $linkedObservationParent = Join-Path $fixture.Root 'linked-observation-parent'
                                $null = New-Item -ItemType SymbolicLink -Path $linkedObservationParent `
                                    -Target $fixture.Root
                                Assert-Test (Assert-Throws {
                                    Invoke-TestObservationCollection -Fixture $fixture `
                                        -Transport $transport.Handler `
                                        -OutputPath (Join-Path $linkedObservationParent 'new-output')
                                } 'PR60_COLLECTION_LINKED_PATH_REJECTED') `
                                    'Reject observation output through a linked parent'
                                Remove-Item -LiteralPath $linkedObservationParent -Force
                            }

                            $certificateRequest = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
                                'CN=synthetic observation-only test signer',
                                [Security.Cryptography.RSA]::Create(2048),
                                [Security.Cryptography.HashAlgorithmName]::SHA256,
                                [Security.Cryptography.RSASignaturePadding]::Pkcs1
                            )
                            $certificate = $certificateRequest.CreateSelfSigned(
                                [DateTimeOffset]::UtcNow.AddMinutes(-1),
                                [DateTimeOffset]::UtcNow.AddHours(1)
                            )
                            $content = [IO.File]::ReadAllBytes($evidencePath)
                            $cms = [Security.Cryptography.Pkcs.SignedCms]::new(
                                [Security.Cryptography.Pkcs.ContentInfo]::new($content),
                                $true
                            )
                            $cms.ComputeSignature([Security.Cryptography.Pkcs.CmsSigner]::new($certificate))
                            $signaturePath = "$evidencePath.p7s"
                            [IO.File]::WriteAllBytes($signaturePath, $cms.Encode())
                            $baselineRejection = $null
                            try {
                                Read-CandidateConsolePr60SignedEvidence `
                                    -EvidencePath $evidencePath -SignaturePath $signaturePath `
                                    -TrustedSignerThumbprint $certificate.Thumbprint `
                                    -RepositoryRoot $root `
                                    -Purpose 'CANDIDATE_CONSOLE_PR60_INSTALLED_BASELINE'
                            } catch {
                                $baselineRejection = $_.Exception.Message
                            }
                            Assert-Test ($baselineRejection -ceq
                                'CANDIDATE_CONSOLE_PR60_SIGNED_EVIDENCE_INVALID') `
                                'Reject even signed observation diagnostics as baseline evidence'
                        } elseif ($testCase.Mode -ceq 'ObservationMixed') {
                            Assert-Test ($evidence.completeness.complete -and
                                $evidence.consistency.resourceCountInconsistent -eq 6 -and
                                $resources[$resourceNames[0]].findings -contains
                                    'OBSERVATION_1:SERVED_PUBLISHED_BYTES_MISMATCH' -and
                                $resources[$resourceNames[1]].changedBetweenObservations -and
                                $resources[$resourceNames[1]].findings -notcontains
                                    'OBSERVATION_1:SERVED_HTTP_ETAG_MISSING' -and
                                $resources[$resourceNames[2]].findings -contains
                                    'OBSERVATION_1:SERVED_RESPONSE_EMPTY' -and
                                $resources[$resourceNames[3]].findings -contains
                                    'OBSERVATION_1:SERVED_PUBLISHED_BYTES_MISMATCH' -and
                                $resources[$resourceNames[4]].findings -contains
                                    'OBSERVATION_1:SERVED_PUBLISHED_BYTES_MISMATCH' -and
                                $resources[$resourceNames[5]].findings -contains
                                    'OBSERVATION_2:SERVED_PUBLISHED_BYTES_MISMATCH') `
                                'Report per-resource bytes, ETag, and empty-body inconsistencies without blocking observations'
                        } elseif ($testCase.Mode -ceq 'ObservationChanging') {
                            Assert-Test ($evidence.completeness.complete -and
                                $evidence.consistency.changedDuringCollectionCount -eq 1 -and
                                $resources[$resourceNames[1]].changedBetweenObservations -and
                                $resources[$resourceNames[1]].findings -contains
                                    'CHANGED_BETWEEN_OBSERVATIONS' -and
                                $evidence.consistency.resourceCountInconsistent -eq 1) `
                                'Distinguish a complete but changing observation from an incomplete collection'
                        }
                    } else {
                        $thrown = $null
                        try { Invoke-TestObservationCollection -Fixture $fixture -Transport $transport.Handler | Out-Null }
                        catch { $thrown = $_.Exception.Message }
                        if ($thrown -cne $testCase.Error) {
                            throw "Expected $($testCase.Error); received $thrown"
                        }
                        Assert-Test ($thrown -ceq $testCase.Error) `
                            "Stop collection on $($testCase.Mode)"
                        Assert-Test (-not (Test-Path -LiteralPath (Join-Path $fixture.Root 'observation'))) `
                            "Do not emit incomplete observations for $($testCase.Mode)"
                        Assert-Test ($transport.State.WriteCount -eq 0) `
                            "Do not mutate target during $($testCase.Mode)"
                    }
                } finally {
                    if (Test-Path -LiteralPath $fixture.Root) {
                        Remove-Item -LiteralPath $fixture.Root -Recurse -Force
                    }
                }
            }

            Assert-Test ((Get-Content -LiteralPath (Join-Path $root 'scripts\Deploy-BsoRsCandidateConsole.ps1') -Raw) `
                -match 'Get-CandidateConsolePr60ReleasePlan') `
                'Keep observation diagnostics outside the deployer release-plan path'
            $discoveryEntrypoint = Get-Content -LiteralPath (
                Join-Path $root 'scripts\Discover-BsoRsCandidateConsolePr60Baseline.ps1'
            ) -Raw
            Assert-Test ($discoveryEntrypoint.Contains('if ($ObservationOnly)') -and
                $discoveryEntrypoint.Contains('Invoke-CandidateConsolePr60ObservationCollection') -and
                $discoveryEntrypoint.Contains('Invoke-CandidateConsolePr60BaselineCollection') -and
                $discoveryEntrypoint.Contains('-DiscoveryOnly')) `
                'Route explicit observation mode separately and retain strict default discovery'
            Write-Output "PASS: $passed PR60 baseline collector, discovery, and observation checks"
            Assert-Test ($transport.State.WriteCount -eq 0) `
                "No mutation requests for $($testCase.Mode)"
        }
    } finally {
        if (Test-Path -LiteralPath $fixture.Root) {
            Remove-Item -LiteralPath $fixture.Root -Recurse -Force
        }
    }
}
Write-Output "PR60 baseline collector synthetic checks passed: $passed"
Write-Output 'Transport requests were GET-only; no target or PAC connection was used.'
