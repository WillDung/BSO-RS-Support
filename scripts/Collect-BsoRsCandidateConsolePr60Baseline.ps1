#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RepositoryRoot,
    [Parameter(Mandatory)][string]$StagePath,
    [Parameter(Mandatory)][string]$TargetIdentityPath,
    [Parameter(Mandatory)][string]$TargetIdentitySignaturePath,
    [Parameter(Mandatory)][string]$TrustedIdentitySignerThumbprint,
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repository = [IO.Path]::GetFullPath($RepositoryRoot)
$profilePath = Join-Path $repository 'docs\CANDIDATE_CONSOLE_PR60_CANCEL_FIX_RELEASE_PROFILE.json'
$manifestModule = Join-Path $repository 'scripts\CandidateConsoleReleaseManifest.psm1'
$collectorModule = Join-Path $repository 'scripts\CandidateConsolePr60BaselineCollector.psm1'
Import-Module $manifestModule -Force
Import-Module $collectorModule -Force

$targetEvidence = Read-CandidateConsolePr60SignedEvidence `
    -EvidencePath $TargetIdentityPath `
    -SignaturePath $TargetIdentitySignaturePath `
    -TrustedSignerThumbprint $TrustedIdentitySignerThumbprint `
    -RepositoryRoot $repository `
    -Purpose 'CANDIDATE_CONSOLE_PR60_APPROVED_TARGET_IDENTITY'
$identity = $targetEvidence.Document
if ($identity.schemaVersion -ne 1 -or
    @($identity.PSObject.Properties.Name | Sort-Object -CaseSensitive) -cnotcontains 'target') {
    throw 'PR60_APPROVED_TARGET_IDENTITY_INVALID'
}
$target = $identity.target
$profile = Get-Content -LiteralPath $profilePath -Raw | ConvertFrom-Json

$pacOutput = @(& pac org who --environment ([string]$target.organizationUrl) --json 2>&1)
if ($LASTEXITCODE -ne 0) { throw 'PR60_PAC_TARGET_IDENTITY_FAILED' }
$pacIdentity = ($pacOutput -join "`n") | ConvertFrom-Json
if ([string]$pacIdentity.OrgUrl.TrimEnd('/') -cne
        [string]$target.organizationUrl.TrimEnd('/') -or
    [string]$pacIdentity.EnvironmentId -ine [string]$target.environmentId -or
    [string]$pacIdentity.OrgId -ine [string]$target.organizationId) {
    throw 'PR60_PAC_TARGET_IDENTITY_MISMATCH'
}
if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
    throw 'PR60_EXISTING_AZ_ACCOUNTS_MODULE_REQUIRED'
}
Import-Module Az.Accounts -ErrorAction Stop
$context = Get-AzContext -ErrorAction Stop
if ($null -eq $context -or $context.Account.Type -ne 'User' -or
    $context.Account.Id -ine [string]$pacIdentity.UserEmail) {
    throw 'PR60_EXISTING_PAC_AZ_IDENTITY_MISMATCH'
}
$tokenResult = Get-AzAccessToken -ResourceUrl ([string]$target.organizationUrl) `
    -AsSecureString -ErrorAction Stop
if ($tokenResult.Token -isnot [Security.SecureString]) {
    throw 'PR60_SECURE_DELEGATED_TOKEN_REQUIRED'
}
$accessToken = ConvertFrom-SecureString -SecureString $tokenResult.Token -AsPlainText
$jwtParts = $accessToken.Split('.')
if ($jwtParts.Count -ne 3) { throw 'PR60_DELEGATED_TOKEN_INVALID' }
$payload = $jwtParts[1].Replace('-', '+').Replace('_', '/')
switch ($payload.Length % 4) { 2 { $payload += '==' } 3 { $payload += '=' } }
$claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) |
    ConvertFrom-Json
$audience = [Uri]([string]$claims.aud)
if ([string]$claims.tid -ine [string]$context.Tenant.Id -or
    $audience.Authority -ine ([Uri]$target.organizationUrl).Authority -or
    'user_impersonation' -notin @(([string]$claims.scp) -split '\s+') -or
    [DateTimeOffset]::FromUnixTimeSeconds([long]$claims.exp) -le [DateTimeOffset]::UtcNow) {
    throw 'PR60_DELEGATED_TOKEN_SCOPE_OR_AUDIENCE_INVALID'
}

$origin = [Uri]([string]$target.organizationUrl)
$apiRoot = "$($origin.AbsoluteUri.TrimEnd('/'))/api/data/v9.2/"
$readRequest = {
    param([Parameter(Mandatory)][pscustomobject]$Request)
    if ($Request.Method -cne 'GET') { throw 'PR60_NON_GET_REQUEST_REJECTED' }
    $uri = [Uri]$Request.Uri
    if ($uri.Scheme -cne 'https' -or $uri.Authority -ine $origin.Authority -or
        $uri.UserInfo -or $uri.Fragment -or
        ($uri.AbsolutePath -notmatch '^/api/data/v9\.2/' -and
            $uri.AbsolutePath -notmatch '^/WebResources/')) {
        throw 'PR60_READ_URI_OUTSIDE_APPROVED_TARGET'
    }
    $headers = @{ Authorization = ('Bearer ' + $accessToken); 'Cache-Control' = 'no-cache' }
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
        throw "PR60_READ_TRANSPORT_FAILED:$($Request.Kind)"
    }
    $result = [ordered]@{
        StatusCode = [int]$response.StatusCode
        Headers = $response.Headers
        Bytes = [byte[]]@()
        Json = $null
    }
    if ($uri.AbsolutePath.StartsWith('/WebResources/', [StringComparison]::Ordinal)) {
        $result.Bytes = [byte[]]$response.RawContentStream.ToArray()
    } elseif ([string]::IsNullOrWhiteSpace([string]$response.Content)) {
        $result.Json = $null
    } else {
        $result.Json = $response.Content | ConvertFrom-Json
        if ($Request.Kind -ceq 'whoami' -and
            [string]$result.Json.UserId -ine [string]$pacIdentity.UserId) {
            throw 'PR60_WHOAMI_USER_ID_MISMATCH'
        }
        if ($null -ne $result.Json.PSObject.Properties['@odata.nextLink']) {
            throw 'PR60_PAGINATED_READ_NOT_SUPPORTED'
        }
    }
    [pscustomobject]$result
}.GetNewClosure()

$result = Invoke-CandidateConsolePr60BaselineCollection `
    -Profile $profile `
    -ProfilePath $profilePath `
    -StagePath $StagePath `
    -Target $target `
    -TargetIdentitySha256 $targetEvidence.Sha256 `
    -RepositoryRoot $repository `
    -OutputDirectory $OutputDirectory `
    -ReadRequest $readRequest
Write-Output $result
Write-Output 'Unsigned review-only evidence was written. It is not deployment authorization.'
