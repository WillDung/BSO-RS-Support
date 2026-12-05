#requires -Version 7.4
[CmdletBinding()]
param([Parameter(Mandatory)][string]$StagePath)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Import-Module (Join-Path $root 'scripts\CandidateConsolePr60BaselineCollector.psm1') -Force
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

function Get-TestHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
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
    value: Object.freeze({
      mode: "TEST",
      environmentId: "00000000-0000-0000-0000-000000000101",
      organizationId: "00000000-0000-0000-0000-000000000102",
      organizationUrl: "https://synthetic.invalid",
      candidateCoreEnabled: true,
      syntheticDataOnly: true,
      candidateOperationMode: "SingleUserDev",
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
        Mode = $Mode
        Profile = $syntheticProfile
        ProfilePath = $syntheticProfilePath
    }
}

function New-Transport {
    param([Parameter(Mandatory)][object]$Fixture)
    $transportState = [pscustomobject]@{
        RequestCount = @{}
        WriteCount = 0
        ServedUris = @{}
        ServedUriMismatchCount = 0
    }
    $handler = {
        param([pscustomobject]$Request)
        if ($Request.Method -cne 'GET') { $transportState.WriteCount++; throw 'PR60_NON_GET_REQUEST_REJECTED' }
        if ($Fixture.Mode -ceq 'Denied' -and $Request.Kind -ceq 'published:os_/bso/candidate-console.css') {
            return [pscustomobject]@{ StatusCode = 403; Headers = @{}; Json = $null; Bytes = @() }
        }
        if ($Fixture.Mode -ceq 'WrongTarget' -and $Request.Kind -ceq 'whoami') {
            return [pscustomobject]@{
                StatusCode = 200
                Headers = @{}
                Json = [pscustomobject]@{ OrganizationId = '00000000-0000-0000-0000-000000000999' }
                Bytes = @()
            }
        }
        $kind = [string]$Request.Kind
        if (-not $transportState.RequestCount.ContainsKey($kind)) { $transportState.RequestCount[$kind] = 0 }
        $transportState.RequestCount[$kind]++
        $json = $null
        $bytes = [byte[]]@()
        $etag = 'W/"500"'
        if ($kind -ceq 'whoami') {
            $json = [pscustomobject]@{ OrganizationId = $Fixture.Target.organizationId }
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
        } elseif ($kind.StartsWith('identity:', [StringComparison]::Ordinal)) {
            $name = $kind.Substring('identity:'.Length)
            $row = $Fixture.State[$name].Identity
            $value = @([pscustomobject]@{
                name = $name
                webresourceid = $row.webResourceId
                webresourceidunique = $row.webResourceIdUnique
            })
            if ($Fixture.Mode -ceq 'MissingResource' -and $name -ceq $resourceNames[0]) { $value = @() }
            if ($Fixture.Mode -ceq 'AmbiguousResource' -and $name -ceq $resourceNames[0]) { $value += $value[0] }
            $json = [pscustomobject]@{ value = $value }
        } elseif ($kind.StartsWith('current:', [StringComparison]::Ordinal) -or
            $kind.StartsWith('published:', [StringComparison]::Ordinal)) {
            $name = $kind.Substring($kind.IndexOf(':') + 1)
            $state = $Fixture.State[$name]
            $version = $state.Version
            $rowBytes = $state.Bytes
            if ($Fixture.Mode -ceq 'DraftDrift' -and $kind.StartsWith('current:', [StringComparison]::Ordinal) -and
                $name -ceq $resourceNames[0]) {
                $rowBytes = [Text.Encoding]::UTF8.GetBytes('changed draft')
            }
            if ($Fixture.Mode -ceq 'EtagVersionChange' -and
                $kind.StartsWith('current:', [StringComparison]::Ordinal) -and
                $transportState.RequestCount[$kind] -gt 1) {
                $version = '501'
                $etag = 'W/"501"'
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
            $json = [pscustomobject]@{ value = @([pscustomobject]@{
                objectid = $Fixture.State[$name].Identity.webResourceId
                componenttype = 61
            }) }
        } elseif ($kind.StartsWith('served:', [StringComparison]::Ordinal) -or
            $kind.StartsWith('served-recheck:', [StringComparison]::Ordinal)) {
            $name = $kind.Substring($kind.IndexOf(':') + 1)
            if ($kind.StartsWith('served:', [StringComparison]::Ordinal)) {
                $transportState.ServedUris[$name] = [string]$Request.Uri
            } elseif ($transportState.ServedUris[$name] -cne [string]$Request.Uri) {
                $transportState.ServedUriMismatchCount++
            }
            $bytes = $Fixture.State[$name].Bytes
            if ($Fixture.Mode -ceq 'ServedDrift' -and $kind -ceq "served:$($resourceNames[0])") {
                $bytes = [Text.Encoding]::UTF8.GetBytes('changed served')
            }
        }
        [pscustomobject]@{
            StatusCode = 200
            Headers = @{ ETag = $etag; 'Cache-Control' = 'no-cache' }
            Json = $json
            Bytes = $bytes
        }
    }.GetNewClosure()
    [pscustomobject]@{ Handler = $handler; State = $transportState }
}

function Invoke-TestCollection {
    param([Parameter(Mandatory)][object]$Fixture, [Parameter(Mandatory)][scriptblock]$Transport)
    Invoke-CandidateConsolePr60BaselineCollection `
        -Profile $Fixture.Profile `
        -ProfilePath $Fixture.ProfilePath `
        -StagePath $Fixture.Stage `
        -Target $Fixture.Target `
        -TargetIdentitySha256 ('a' * 64) `
        -RepositoryRoot $root `
        -OutputDirectory (Join-Path $Fixture.Root 'collection') `
        -ReadRequest $Transport
}

$modes = @(
    @{ Mode = 'Success'; Error = $null },
    @{ Mode = 'WrongTarget'; Error = 'PR60_COLLECTION_ORGANIZATION_MISMATCH' },
    @{ Mode = 'MissingResource'; Error = 'PR60_RESOURCE_IDENTITY_MISMATCH:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'AmbiguousResource'; Error = 'PR60_RESOURCE_IDENTITY_MISMATCH:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'DraftDrift'; Error = 'PR60_DRAFT_OR_VERSION_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'ServedDrift'; Error = 'PR60_SERVED_OR_ETAG_DRIFT:os_/bso/candidate-console-availability.js' },
    @{ Mode = 'EtagVersionChange'; Error = 'PR60_RESOURCE_CHANGED_DURING_COLLECTION:os_/bso/candidate-console.html' },
    @{ Mode = 'PinnedBaselineMismatch'; Error = 'PR60_PROFILE_BASELINE_MISMATCH:os_/bso/candidate-console.html' },
    @{ Mode = 'Denied'; Error = 'PR60_READ_FAILED:published:os_/bso/candidate-console.css' }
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
Write-Output "PR60 baseline collector synthetic checks passed: $passed"
Write-Output 'Transport requests were GET-only; no target or PAC connection was used.'
