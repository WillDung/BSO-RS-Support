#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RepositoryRoot,
    [Parameter(Mandatory)][string]$StagePath,
    [Parameter(Mandatory)][string]$ScopePath,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [switch]$ObservationOnly
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repository = [IO.Path]::GetFullPath($RepositoryRoot)
$profilePath = Join-Path $repository 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
Import-Module (Join-Path $repository 'scripts\CandidateConsolePr60Discovery.psm1') -Force
Import-Module (Join-Path $repository 'scripts\CandidateConsolePr60BaselineCollector.psm1') -Force
$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json
$scopeEvidence = Read-CandidateConsolePr60DiscoveryScope `
    -ScopePath $ScopePath `
    -RepositoryRoot $repository `
    -Profile $profile
$target = $scopeEvidence.Target

$pacOutput = @(& pac org who --environment ([string]$target.organizationUrl) --json 2>&1)
if ($LASTEXITCODE -ne 0) { throw 'PR60_DISCOVERY_PAC_TARGET_IDENTITY_FAILED' }
try {
    $pacIdentity = ($pacOutput -join "`n") | ConvertFrom-Json
} catch {
    throw 'PR60_DISCOVERY_PAC_IDENTITY_JSON_INVALID'
}
if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
    throw 'PR60_DISCOVERY_EXISTING_AZ_ACCOUNTS_MODULE_REQUIRED'
}
Import-Module Az.Accounts -ErrorAction Stop
$context = Get-AzContext -ErrorAction Stop
if ($null -eq $context) { throw 'PR60_DISCOVERY_AZ_CONTEXT_MISSING' }
$tokenResult = Get-AzAccessToken -ResourceUrl ([string]$target.organizationUrl) `
    -AsSecureString -ErrorAction Stop
if ($tokenResult.Token -isnot [Security.SecureString]) {
    throw 'PR60_DISCOVERY_SECURE_DELEGATED_TOKEN_REQUIRED'
}
$accessToken = ConvertFrom-SecureString -SecureString $tokenResult.Token -AsPlainText
$jwtParts = $accessToken.Split('.')
if ($jwtParts.Count -ne 3) { throw 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID' }
$payload = $jwtParts[1].Replace('-', '+').Replace('_', '/')
switch ($payload.Length % 4) { 2 { $payload += '==' } 3 { $payload += '=' } }
try {
    $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) |
        ConvertFrom-Json
} catch {
    throw 'PR60_DISCOVERY_DELEGATED_TOKEN_INVALID'
}
$operatorIdentity = Assert-CandidateConsolePr60DiscoveryOperatorContext `
    -Scope $target `
    -PacIdentity $pacIdentity `
    -AzContext $context `
    -TokenClaims $claims

$origin = [Uri]([string]$target.organizationUrl)
$apiRoot = "$($origin.AbsoluteUri.TrimEnd('/'))/api/data/v9.2/"
$readRequest = {
    param([Parameter(Mandatory)][pscustomobject]$Request)
    if ($Request.Method -cne 'GET') { throw 'PR60_DISCOVERY_NON_GET_REQUEST_REJECTED' }
    $uri = [Uri]$Request.Uri
    if ($uri.Scheme -cne 'https' -or $uri.Authority -ine $origin.Authority -or
        $uri.UserInfo -or $uri.Fragment -or
        ($uri.AbsolutePath -notmatch '^/api/data/v9\.2/' -and
            $uri.AbsolutePath -notmatch '^/WebResources/')) {
        throw 'PR60_DISCOVERY_READ_URI_OUTSIDE_APPROVED_TARGET'
    }
    $headers = @{
        Authorization = ('Bearer ' + $accessToken)
        'Cache-Control' = 'no-cache'
    }
    if ($uri.AbsolutePath.StartsWith('/api/data/v9.2/', [StringComparison]::Ordinal)) {
        $headers.Accept = 'application/json'
        $headers['OData-Version'] = '4.0'
        $headers['OData-MaxVersion'] = '4.0'
        $headers.Consistency = 'Strong'
    }
    try {
        $response = Invoke-WebRequest -Uri $uri -Method GET -Headers $headers `
            -MaximumRetryCount 0 -MaximumRedirection 0 -TimeoutSec 120 -SkipHttpErrorCheck
    } catch {
        throw "PR60_DISCOVERY_READ_TRANSPORT_FAILED:$($Request.Kind)"
    }
    $isWebResource = $uri.AbsolutePath.StartsWith('/WebResources/', [StringComparison]::Ordinal)
    $result = ConvertTo-CandidateConsolePr60ReadResponse `
        -HttpResponse $response -RequestKind $Request.Kind -WebResource:$isWebResource
    if ($null -ne $result.Json) {
        if ($Request.Kind -ceq 'whoami' -and
            [string]$result.Json.UserId -ine [string]$pacIdentity.UserId) {
            throw 'PR60_DISCOVERY_WHOAMI_USER_MISMATCH'
        }
        if ($null -ne $result.Json.PSObject.Properties['@odata.nextLink']) {
            throw 'PR60_DISCOVERY_PAGINATED_READ_NOT_SUPPORTED'
        }
    }
    [pscustomobject]$result
}.GetNewClosure()

if ($ObservationOnly) {
    $result = Invoke-CandidateConsolePr60ObservationCollection `
        -Profile $profile `
        -ProfilePath $profilePath `
        -StagePath $StagePath `
        -Target $target `
        -TargetIdentitySha256 $scopeEvidence.ScopeSha256 `
        -RepositoryRoot $repository `
        -OutputDirectory $OutputDirectory `
        -ReadRequest $readRequest `
        -OperatorIdentity $operatorIdentity
    Write-Output $result
    Write-Output 'Unsigned read-only observation diagnostics only; not discovery qualification, signed baseline, apply authorization, or deployment eligibility.'
} else {
    $result = Invoke-CandidateConsolePr60BaselineCollection `
        -Profile $profile `
        -ProfilePath $profilePath `
        -StagePath $StagePath `
        -Target $target `
        -TargetIdentitySha256 $scopeEvidence.ScopeSha256 `
        -RepositoryRoot $repository `
        -OutputDirectory $OutputDirectory `
        -ReadRequest $readRequest `
        -DiscoveryOnly `
        -OperatorIdentity $operatorIdentity
    Write-Output $result
    Write-Output 'Unsigned discovery evidence only. No baseline signature, apply authorization, or deployment eligibility was produced.'
}
