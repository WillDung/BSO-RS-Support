#requires -Version 7.4
[CmdletBinding()]
param(
    [ValidateSet('Plan', 'Preflight', 'Apply', 'Reconcile')][string]$Mode = 'Plan',
    [string]$ReleaseManifestPath,
    [string]$ArtifactPath,
    [string]$RollbackArtifactPath,
    [string]$OrganizationUrl,
    [string]$ExpectedEnvironmentId,
    [string]$ExpectedOrganizationId,
    [string]$JournalPath,
    [string]$ApprovalEvidencePath,
    [string]$PacPath = 'pac',
    [switch]$FunctionsOnly
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:Root = Split-Path $PSScriptRoot -Parent
$script:ManifestPath = if ([string]::IsNullOrWhiteSpace($ReleaseManifestPath)) {
    Join-Path $script:Root 'docs\AVQ_1.0.4_RELEASE_MANIFEST.json'
} else {
    [IO.Path]::GetFullPath($ReleaseManifestPath)
}
$script:Manifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
$script:ApiRoot = $null
$script:AccessToken = $null
$script:ReadRequestCount = 0
$script:PacIdentityCheckCount = 0
$script:DispatchCount = 0
$script:JournalWritten = $false

function Stop-AvqUpdater {
    param([Parameter(Mandatory)][string]$Code)
    throw [InvalidOperationException]::new($Code)
}

function Test-DateTimeEqual {
    param(
        [Parameter(Mandatory)][string]$Left,
        [Parameter(Mandatory)][string]$Right
    )
    $styles = [Globalization.DateTimeStyles]::AssumeUniversal -bor
        [Globalization.DateTimeStyles]::AdjustToUniversal
    $leftValue = [DateTimeOffset]::Parse($Left, [Globalization.CultureInfo]::InvariantCulture, $styles)
    $rightValue = [DateTimeOffset]::Parse($Right, [Globalization.CultureInfo]::InvariantCulture, $styles)
    $leftValue.UtcDateTime -eq $rightValue.UtcDateTime
}

function Get-Sha256 {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Get-TextSha256 {
    param([Parameter(Mandatory)][string]$Value)
    Get-Sha256 -Bytes ([Text.Encoding]::UTF8.GetBytes($Value))
}

function ConvertTo-CanonicalGuid {
    param([Parameter(Mandatory)][string]$Value)
    $parsed = [Guid]::Empty
    if (-not [Guid]::TryParse($Value, [ref]$parsed) -or $parsed -eq [Guid]::Empty) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    $parsed.ToString('D').ToLowerInvariant()
}

function Get-IdentityFingerprint {
    param([Parameter(Mandatory)][string]$Identifier)
    Get-TextSha256 -Value (ConvertTo-CanonicalGuid -Value $Identifier)
}

function ConvertTo-NormalizedOrganizationUrl {
    param([Parameter(Mandatory)][string]$Value)
    $uri = $null
    if (-not [Uri]::TryCreate($Value, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -cne 'https' -or
        -not [string]::IsNullOrEmpty($uri.UserInfo) -or
        $uri.AbsolutePath -notin @('', '/') -or
        -not [string]::IsNullOrEmpty($uri.Query) -or
        -not [string]::IsNullOrEmpty($uri.Fragment)) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    $uri.GetLeftPart([UriPartial]::Authority).TrimEnd('/')
}

function Test-ExactPluginTypeSet {
    param(
        [Parameter(Mandatory)][string[]]$Expected,
        [Parameter(Mandatory)][string[]]$Actual
    )
    $expectedSorted = @($Expected | Sort-Object -CaseSensitive)
    $actualSorted = @($Actual | Sort-Object -CaseSensitive)
    [string]::Join('|', $expectedSorted) -ceq [string]::Join('|', $actualSorted)
}

function Read-ZipEntryBytes {
    param(
        [Parameter(Mandatory)][IO.Compression.ZipArchive]$Archive,
        [Parameter(Mandatory)][string]$Name
    )
    $entry = $Archive.GetEntry($Name)
    if ($null -eq $entry) { Stop-AvqUpdater 'AVQ_PACKAGE_ARTIFACT_INVALID' }
    $input = $entry.Open()
    $memory = [IO.MemoryStream]::new()
    try {
        $input.CopyTo($memory)
        return ,$memory.ToArray()
    } finally {
        $memory.Dispose()
        $input.Dispose()
    }
}

function Get-PluginTypeNamesFromAssembly {
    param([Parameter(Mandatory)][byte[]]$AssemblyBytes)
    Add-Type -AssemblyName System.Reflection.Metadata -ErrorAction Stop
    $stream = [IO.MemoryStream]::new($AssemblyBytes)
    $pe = [System.Reflection.PortableExecutable.PEReader]::new($stream)
    try {
        $metadata = [System.Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
        $pluginTypes = [Collections.Generic.List[string]]::new()
        foreach ($handle in $metadata.TypeDefinitions) {
            $definition = $metadata.GetTypeDefinition($handle)
            foreach ($interfaceHandle in $definition.GetInterfaceImplementations()) {
                $implementation = $metadata.GetInterfaceImplementation($interfaceHandle)
                $interface = $implementation.Interface
                if ($interface.Kind -ne [System.Reflection.Metadata.HandleKind]::TypeReference) {
                    continue
                }
                $reference = $metadata.GetTypeReference($interface)
                $interfaceName = '{0}.{1}' -f $metadata.GetString($reference.Namespace),
                    $metadata.GetString($reference.Name)
                if ($interfaceName -ceq 'Microsoft.Xrm.Sdk.IPlugin') {
                    $pluginTypes.Add(('{0}.{1}' -f $metadata.GetString($definition.Namespace),
                            $metadata.GetString($definition.Name)))
                }
            }
        }
        @($pluginTypes | Sort-Object -CaseSensitive)
    } finally {
        $pe.Dispose()
        $stream.Dispose()
    }
}

function Get-PackageArtifactEvidence {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ExpectedPackageSha256,
        [Parameter(Mandatory)][string]$ExpectedPackageVersion,
        [Parameter(Mandatory)][string]$ExpectedAssemblySha256,
        [Parameter(Mandatory)][string]$ExpectedAssemblyVersion,
        [Parameter(Mandatory)][string]$ExpectedFileVersion,
        [Parameter(Mandatory)][string]$ExpectedProductVersion,
        [Parameter(Mandatory)][string[]]$ExpectedPluginTypes
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or
        [IO.Path]::GetExtension($Path) -cne '.nupkg') {
        Stop-AvqUpdater 'AVQ_PACKAGE_ARTIFACT_INVALID'
    }
    $fullPath = [IO.Path]::GetFullPath($Path)
    if ((Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne
        $ExpectedPackageSha256) {
        Stop-AvqUpdater 'AVQ_PACKAGE_ARTIFACT_HASH_MISMATCH'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
    $archive = [IO.Compression.ZipFile]::OpenRead($fullPath)
    try {
        $nuspecEntries = @($archive.Entries | Where-Object FullName -Match '\.nuspec$')
        if ($nuspecEntries.Count -ne 1) { Stop-AvqUpdater 'AVQ_PACKAGE_ARTIFACT_INVALID' }
        $nuspecReader = [IO.StreamReader]::new($nuspecEntries[0].Open())
        try { [xml]$nuspec = $nuspecReader.ReadToEnd() }
        finally { $nuspecReader.Dispose() }
        $packageId = [string]$nuspec.package.metadata.id
        $packageVersion = [string]$nuspec.package.metadata.version
        $dependencies = @($nuspec.SelectNodes('//*[local-name()="dependency"]'))
        if ($packageId -cne [string]$script:Manifest.candidate.packageUniqueName -or
            $packageVersion -cne $ExpectedPackageVersion -or $dependencies.Count -ne 0) {
            Stop-AvqUpdater 'AVQ_PACKAGE_ARTIFACT_INVALID'
        }
        $dllName = 'lib/net462/os_sr_avqg.dll'
        $dllBytes = Read-ZipEntryBytes -Archive $archive -Name $dllName
        $dllHash = Get-Sha256 -Bytes $dllBytes
        if ($dllHash -cne $ExpectedAssemblySha256) {
            Stop-AvqUpdater 'AVQ_PACKAGE_ASSEMBLY_HASH_MISMATCH'
        }
        $temporaryPath = Join-Path ([IO.Path]::GetTempPath()) (
            'bso-avq-package-{0}.dll' -f [Guid]::NewGuid().ToString('N')
        )
        try {
            [IO.File]::WriteAllBytes($temporaryPath, $dllBytes)
            $fileInfo = [Diagnostics.FileVersionInfo]::GetVersionInfo($temporaryPath)
            $fileVersion = [string]$fileInfo.FileVersion
            $productVersion = [string]$fileInfo.ProductVersion
        } finally {
            if (Test-Path -LiteralPath $temporaryPath) {
                Remove-Item -LiteralPath $temporaryPath -Force
            }
        }
        $dllStream = [IO.MemoryStream]::new($dllBytes)
        $pe = [System.Reflection.PortableExecutable.PEReader]::new($dllStream)
        try {
            $metadata = [System.Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
            $definition = $metadata.GetAssemblyDefinition()
            $assemblyName = $metadata.GetString($definition.Name)
            $assemblyVersion = $definition.Version.ToString()
            $publicKey = $metadata.GetBlobBytes($definition.PublicKey)
        } finally {
            $pe.Dispose()
            $dllStream.Dispose()
        }
        if ($assemblyName -cne 'os_sr_avqg' -or
            $assemblyVersion -cne $ExpectedAssemblyVersion -or
            $fileVersion -cne $ExpectedFileVersion -or
            $productVersion -cne $ExpectedProductVersion -or
            $publicKey.Length -ne 0) {
            Stop-AvqUpdater 'AVQ_PACKAGE_ARTIFACT_INVALID'
        }
        $pluginTypes = @(Get-PluginTypeNamesFromAssembly -AssemblyBytes $dllBytes)
        [pscustomobject]@{
            FullPath = $fullPath
            FileName = [IO.Path]::GetFileName($fullPath)
            PackageId = $packageId
            PackageVersion = $packageVersion
            PackageSha256 = $ExpectedPackageSha256
            AssemblyName = $assemblyName
            AssemblyVersion = $assemblyVersion
            FileVersion = $fileVersion
            ProductVersion = $productVersion
            AssemblySha256 = $dllHash
            Unsigned = $publicKey.Length -eq 0
            DependencyCount = $dependencies.Count
            PluginTypes = $pluginTypes
            PluginTypeSetMatches = Test-ExactPluginTypeSet -Expected $ExpectedPluginTypes -Actual $pluginTypes
            ExtraPluginTypes = @($pluginTypes | Where-Object { $_ -notin $ExpectedPluginTypes })
            MissingPluginTypes = @($ExpectedPluginTypes | Where-Object { $_ -notin $pluginTypes })
        }
    } finally {
        $archive.Dispose()
    }
}

function Get-PacExecutablePath {
    $resolved = Get-Command -Name $PacPath -ErrorAction SilentlyContinue
    if ($null -eq $resolved -or $resolved.CommandType -ne 'Application') {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    $path = [IO.Path]::GetFullPath([string]$resolved.Source)
    if ([IO.Path]::GetFileNameWithoutExtension($path) -ine 'pac') {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    $path
}

function Get-PacTargetIdentity {
    param([Parameter(Mandatory)][string]$ExecutablePath)
    $versionOutput = @(& $ExecutablePath help 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0 -or
        ($versionOutput -join "`n") -notmatch [regex]::Escape([string]$script:Manifest.releaseTooling.pacCliVersion)) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    $script:PacIdentityCheckCount++
    $output = @(& $ExecutablePath env who 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0) { Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH' }
    $text = $output -join "`n"
    $url = [regex]::Match($text, '(?m)^\s*Org URL:\s*(\S+)')
    $orgId = [regex]::Match($text, '(?m)^\s*Org ID:\s*([0-9a-fA-F-]{36})')
    $environmentId = [regex]::Match($text, '(?m)^\s*Environment ID:\s*([0-9a-fA-F-]{36})')
    $userId = [regex]::Match($text, '(?m)^\s*User ID:\s*([0-9a-fA-F-]{36})')
    $email = [regex]::Match($text, '(?m)^\s*User Email:\s*(\S+)')
    $name = [regex]::Match($text, '(?m)^\s*Friendly Name:\s*(.+?)\s*$')
    if (-not ($url.Success -and $orgId.Success -and $environmentId.Success -and
        $userId.Success -and $email.Success -and $name.Success)) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    [pscustomobject]@{
        OrganizationUrl = ConvertTo-NormalizedOrganizationUrl -Value $url.Groups[1].Value
        OrganizationId = ConvertTo-CanonicalGuid -Value $orgId.Groups[1].Value
        EnvironmentId = ConvertTo-CanonicalGuid -Value $environmentId.Groups[1].Value
        UserId = ConvertTo-CanonicalGuid -Value $userId.Groups[1].Value
        UserEmail = $email.Groups[1].Value
        EnvironmentName = $name.Groups[1].Value
    }
}

function Assert-PacTargetMatchesExpected {
    param([Parameter(Mandatory)][object]$PacIdentity)
    if ((ConvertTo-CanonicalGuid -Value ([string]$PacIdentity.EnvironmentId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$PacIdentity.OrganizationId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId)) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
}

function Set-DataverseConnection {
    param([Parameter(Mandatory)][object]$PacIdentity)
    Assert-PacTargetMatchesExpected -PacIdentity $PacIdentity
    if ($PacIdentity.OrganizationUrl -cne (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        (Get-IdentityFingerprint -Identifier $PacIdentity.EnvironmentId) -cne
            [string]$script:Manifest.target.environmentIdentitySha256 -or
        (Get-IdentityFingerprint -Identifier $PacIdentity.OrganizationId) -cne
            [string]$script:Manifest.target.organizationIdentitySha256) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    try {
        Import-Module Az.Accounts -ErrorAction Stop
        $context = Get-AzContext -ErrorAction Stop
        if ($null -eq $context -or $context.Account.Type -ne 'User' -or
            $context.Account.Id -ine $PacIdentity.UserEmail) {
            Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
        }
        $secureToken = Get-AzAccessToken -ResourceUrl $PacIdentity.OrganizationUrl `
            -AsSecureString -ErrorAction Stop
        if ($secureToken.Token -isnot [Security.SecureString]) {
            Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
        }
        $token = ConvertFrom-SecureString -SecureString $secureToken.Token -AsPlainText
        $parts = $token.Split('.')
        if ($parts.Count -ne 3) { Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH' }
        $payload = $parts[1].Replace('-', '+').Replace('_', '/')
        switch ($payload.Length % 4) { 2 { $payload += '==' } 3 { $payload += '=' } }
        $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) |
            ConvertFrom-Json
        $audience = [Uri]([string]$claims.aud)
        if ($claims.tid -ine $context.Tenant.Id -or
            $audience.Authority -ine ([Uri]$PacIdentity.OrganizationUrl).Authority -or
            'user_impersonation' -notin @(([string]$claims.scp) -split '\s+') -or
            [DateTimeOffset]::FromUnixTimeSeconds([long]$claims.exp) -le [DateTimeOffset]::UtcNow) {
            Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
        }
        $script:AccessToken = $token
        $script:ApiRoot = $PacIdentity.OrganizationUrl.TrimEnd('/') + '/api/data/v9.2/'
    } catch {
        if ($_.Exception.Message -match '^AVQ_[A-Z0-9_]+$') { throw }
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    $who = Invoke-DataverseGet -Path 'WhoAmI'
    if ((ConvertTo-CanonicalGuid -Value ([string]$who.OrganizationId)) -cne $PacIdentity.OrganizationId -or
        (ConvertTo-CanonicalGuid -Value ([string]$who.UserId)) -cne $PacIdentity.UserId) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    if ($PacIdentity.EnvironmentName -cne [string]$script:Manifest.target.environmentName) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
}

function Invoke-DataverseUriGet {
    param([Parameter(Mandatory)][Uri]$Uri)
    if ($Uri.Scheme -cne 'https' -or
        $Uri.Authority -ine ([Uri]$OrganizationUrl).Authority -or
        $Uri.AbsolutePath -notmatch '^/api/data/v9\.2/' -or
        -not [string]::IsNullOrEmpty($Uri.UserInfo) -or
        -not [string]::IsNullOrEmpty($Uri.Fragment)) {
        Stop-AvqUpdater 'AVQ_TARGET_IDENTITY_MISMATCH'
    }
    try {
        $script:ReadRequestCount++
        Invoke-RestMethod -Uri $Uri -Method Get -Headers @{
            Authorization = "Bearer $script:AccessToken"
            Accept = 'application/json'
            'OData-Version' = '4.0'
            'OData-MaxVersion' = '4.0'
            Consistency = 'Strong'
        } -MaximumRetryCount 0 -MaximumRedirection 0 -TimeoutSec 120 -ErrorAction Stop
    } catch {
        Stop-AvqUpdater 'AVQ_READ_ONLY_PREFLIGHT_FAILED'
    }
}

function Invoke-DataverseGet {
    param([Parameter(Mandatory)][string]$Path)
    Invoke-DataverseUriGet -Uri ([Uri]($script:ApiRoot + $Path))
}

function Get-PagedRows {
    param([Parameter(Mandatory)][string]$Path)
    $next = [Uri]($script:ApiRoot + $Path)
    $rows = [Collections.Generic.List[object]]::new()
    while ($null -ne $next) {
        $page = Invoke-DataverseUriGet -Uri $next
        if ($null -eq $page -or $null -eq $page.PSObject.Properties['value']) {
            Stop-AvqUpdater 'AVQ_READ_ONLY_PREFLIGHT_FAILED'
        }
        foreach ($row in @($page.value)) { $rows.Add($row) }
        $nextLink = $page.PSObject.Properties['@odata.nextLink']
        $next = if ($null -eq $nextLink -or [string]::IsNullOrWhiteSpace([string]$nextLink.Value)) {
            $null
        } else { [Uri]$nextLink.Value }
    }
    $rows.ToArray()
}

function Get-RolePrivilegeMap {
    param([Parameter(Mandatory)][string]$RoleId)
    $response = Invoke-DataverseGet -Path "RetrieveRolePrivilegesRole(RoleId=$RoleId)"
    $depthNames = @('Basic', 'Local', 'Deep', 'Global')
    $privileges = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    foreach ($item in @($response.RolePrivileges)) {
        $name = [string]$item.PrivilegeName
        $depth = [string]$item.Depth
        if ($depth -notin @('Basic', 'Local', 'Deep', 'Global')) {
            $code = -1
            if (-not [int]::TryParse($depth, [ref]$code) -or $code -lt 0 -or $code -ge $depthNames.Count) {
                Stop-AvqUpdater 'AVQ_SECURITY_PREFLIGHT_FAILED'
            }
            $depth = $depthNames[$code]
        }
        if ([string]::IsNullOrWhiteSpace($name) -or $privileges.ContainsKey($name)) {
            Stop-AvqUpdater 'AVQ_SECURITY_PREFLIGHT_FAILED'
        }
        $privileges.Add($name, $depth)
    }
    if ($privileges.Count -eq 0) { Stop-AvqUpdater 'AVQ_SECURITY_PREFLIGHT_FAILED' }
    $privileges
}

function Get-RoleState {
    param([Parameter(Mandatory)][string]$Name)
    $escaped = [Uri]::EscapeDataString($Name)
    $roles = @(Get-PagedRows -Path "roles?%24select=roleid,name&%24filter=name%20eq%20%27$escaped%27&%24expand=systemuserroles_association(%24select=systemuserid),teamroles_association(%24select=teamid)")
    if ($roles.Count -ne 1 -or [string]$roles[0].name -cne $Name) {
        Stop-AvqUpdater 'AVQ_SECURITY_PREFLIGHT_FAILED'
    }
    $role = $roles[0]
    [pscustomobject]@{
        Id = ConvertTo-CanonicalGuid -Value ([string]$role.roleid)
        Privileges = Get-RolePrivilegeMap -RoleId ([string]$role.roleid)
        Users = @($role.systemuserroles_association | ForEach-Object {
            ConvertTo-CanonicalGuid -Value ([string]$_.systemuserid)
        } | Sort-Object -CaseSensitive)
        Teams = @($role.teamroles_association | ForEach-Object {
            ConvertTo-CanonicalGuid -Value ([string]$_.teamid)
        } | Sort-Object -CaseSensitive)
    }
}

function Get-SecurityFingerprint {
    $roles = @(
        foreach ($name in @('BSO-RS Support - BSO', 'BSO-RS Support - Reference Admin')) {
            $state = Get-RoleState -Name $name
            $metadata = Invoke-DataverseGet -Path "roles($($state.Id))?%24select=roleid,name,modifiedon,versionnumber,ismanaged,iscustomizable,_businessunitid_value"
            $users = @(Get-PagedRows -Path "roles($($state.Id))/systemuserroles_association?%24select=systemuserid")
            $teams = @(Get-PagedRows -Path "roles($($state.Id))/teamroles_association?%24select=teamid")
            [pscustomobject]@{
                Name = $name
                State = $state
                Metadata = $metadata
                UserIds = @($users | ForEach-Object {
                    ConvertTo-CanonicalGuid -Value ([string]$_.systemuserid)
                } | Sort-Object -CaseSensitive)
                TeamIds = @($teams | ForEach-Object {
                    ConvertTo-CanonicalGuid -Value ([string]$_.teamid)
                } | Sort-Object -CaseSensitive)
            }
        }
    )
    $principalIds = @($roles | ForEach-Object UserIds | Sort-Object -Unique)
    $principals = @(
        foreach ($id in $principalIds) {
            $direct = @(Get-PagedRows -Path "systemusers($id)/systemuserroles_association?%24select=roleid")
            $teams = @(Get-PagedRows -Path "systemusers($id)/teammembership_association?%24select=teamid")
            [ordered]@{
                userId = $id
                directRoleIds = @($direct | ForEach-Object {
                    ConvertTo-CanonicalGuid -Value ([string]$_.roleid)
                } | Sort-Object -CaseSensitive)
                teams = @(
                    foreach ($team in @($teams | Sort-Object teamid)) {
                        $teamId = ConvertTo-CanonicalGuid -Value ([string]$team.teamid)
                        $teamRoles = @(Get-PagedRows -Path "teams($teamId)/teamroles_association?%24select=roleid")
                        [ordered]@{
                            teamId = $teamId
                            roleIds = @($teamRoles | ForEach-Object {
                                ConvertTo-CanonicalGuid -Value ([string]$_.roleid)
                            } | Sort-Object -CaseSensitive)
                        }
                    }
                )
            }
        }
    )
    $canonical = [ordered]@{
        roles = @(
            foreach ($role in $roles) {
                [ordered]@{
                    roleId = $role.State.Id
                    name = $role.Name
                    etag = [string]$role.Metadata.'@odata.etag'
                    ismanaged = [bool]$role.Metadata.ismanaged
                    iscustomizable = $role.Metadata.iscustomizable
                    businessUnitId = [string]$role.Metadata._businessunitid_value
                    privileges = @($role.State.Privileges.Keys | Sort-Object -CaseSensitive | ForEach-Object {
                        '{0}|{1}' -f $_, $role.State.Privileges[$_]
                    })
                    userIds = $role.UserIds
                    teamIds = $role.TeamIds
                }
            }
        )
        principals = $principals
    }
    [pscustomobject]@{
        Sha256 = Get-TextSha256 -Value (ConvertTo-Json -InputObject $canonical -Depth 20 -Compress)
        Roles = $roles
    }
}

function Get-SolutionMembership {
    param([Parameter(Mandatory)][string]$SolutionId)
    $rows = @(Get-PagedRows -Path "solutioncomponents?%24select=componenttype,objectid,rootcomponentbehavior&%24filter=_solutionid_value%20eq%20$SolutionId")
    $lines = @($rows | ForEach-Object {
        '{0}|{1}|{2}' -f [int]$_.componenttype, ([string]$_.objectid).ToLowerInvariant(),
            [int]$_.rootcomponentbehavior
    } | Sort-Object -CaseSensitive)
    [pscustomobject]@{
        Count = $rows.Count
        Sha256 = Get-TextSha256 -Value ([string]::Join("`n", $lines))
    }
}

function Get-StepRowsForType {
    param([Parameter(Mandatory)][string]$PluginTypeId)
    $id = ConvertTo-CanonicalGuid -Value $PluginTypeId
    @(Get-PagedRows -Path "sdkmessageprocessingsteps?%24select=sdkmessageprocessingstepid,name,stage,mode,rank,statecode,statuscode,_eventhandler_value,_sdkmessageid_value,_sdkmessagefilterid_value&%24filter=_eventhandler_value%20eq%20$id")
}

function Get-MessageName {
    param([Parameter(Mandatory)][string]$MessageId)
    $id = ConvertTo-CanonicalGuid -Value $MessageId
    $row = Invoke-DataverseGet -Path "sdkmessages($id)?%24select=sdkmessageid,name"
    [string]$row.name
}

function Get-FilterEntityName {
    param([Parameter(Mandatory)][string]$FilterId)
    $id = ConvertTo-CanonicalGuid -Value $FilterId
    $row = Invoke-DataverseGet -Path "sdkmessagefilters($id)?%24select=sdkmessagefilterid,primaryobjecttypecode"
    [string]$row.primaryobjecttypecode
}

function Get-AvailabilityIntegrationRole {
    $state = Get-RoleState -Name 'BSO-RS Support - Availability Integration'
    $expected = @($script:Manifest.security.availabilityIntegrationRole.expectedPrivileges |
        ForEach-Object { [string]$_ } | Sort-Object -CaseSensitive)
    $actual = @($state.Privileges.Keys | ForEach-Object {
        '{0}|{1}' -f $_, $state.Privileges[$_]
    } | Sort-Object -CaseSensitive)
    [pscustomobject]@{
        ExactPrivilegeSet = [string]::Join('|', $expected) -ceq [string]::Join('|', $actual)
        AssignedUserCount = $state.Users.Count
        AssignedTeamCount = $state.Teams.Count
        Unassigned = $state.Users.Count -eq 0 -and $state.Teams.Count -eq 0
    }
}

function Get-ProductionSnapshot {
    $solutions = @(Get-PagedRows -Path "solutions?%24select=solutionid,uniquename,version&%24filter=uniquename%20eq%20%27$($script:Manifest.solution.uniqueName)%27")
    if ($solutions.Count -ne 1 -or
        [string]$solutions[0].version -cne [string]$script:Manifest.solution.version) {
        Stop-AvqUpdater 'AVQ_SOLUTION_BASELINE_MISMATCH'
    }
    $membership = Get-SolutionMembership -SolutionId ([string]$solutions[0].solutionid)
    $packages = @(Get-PagedRows -Path "pluginpackages?%24select=pluginpackageid,name,uniquename,version,modifiedon&%24filter=uniquename%20eq%20%27os_sr_avqg_pkg%27")
    if ($packages.Count -ne 1 -or $packages[0].name -cne 'os_sr_avqg_pkg' -or
        $packages[0].version -cne [string]$script:Manifest.installed.package.recordVersion) {
        Stop-AvqUpdater 'AVQ_PACKAGE_IDENTITY_AMBIGUOUS'
    }
    $package = $packages[0]
    $packageId = ConvertTo-CanonicalGuid -Value ([string]$package.pluginpackageid)
    $assemblies = @(Get-PagedRows -Path "pluginassemblies?%24select=pluginassemblyid,name,version,sourcetype,ismanaged,_packageid_value&%24filter=_packageid_value%20eq%20$packageId")
    if ($assemblies.Count -ne 1) { Stop-AvqUpdater 'AVQ_PACKAGE_TOPOLOGY_MISMATCH' }
    $assembly = $assemblies[0]
    $assemblyId = ConvertTo-CanonicalGuid -Value ([string]$assembly.pluginassemblyid)
    $types = @(Get-PagedRows -Path "plugintypes?%24select=plugintypeid,name,typename,version,_pluginassemblyid_value&%24filter=_pluginassemblyid_value%20eq%20$assemblyId")
    $typeNames = @($types | ForEach-Object { [string]$_.typename } | Sort-Object -CaseSensitive)
    $expectedTypes = @($script:Manifest.installed.pluginTypes | ForEach-Object { [string]$_.name } |
        Sort-Object -CaseSensitive)
    if (-not (Test-ExactPluginTypeSet -Expected $expectedTypes -Actual $typeNames)) {
        Stop-AvqUpdater 'AVQ_REGISTERED_PLUGIN_TYPE_SET_MISMATCH'
    }
    $typeByName = @{}
    foreach ($type in $types) { $typeByName[[string]$type.typename] = $type }
    $completeType = $typeByName['os_sr_avqg.CompleteAvailabilityQuery']
    $guardType = $typeByName['os_sr_avqg.ProtectAvailabilityQuery']
    if ($null -eq $completeType -or $null -eq $guardType) {
        Stop-AvqUpdater 'AVQ_PACKAGE_TOPOLOGY_MISMATCH'
    }
    $apiRows = @(Get-PagedRows -Path "customapis?%24select=customapiid,uniquename,name,statecode,componentstate,_sdkmessageid_value&%24filter=uniquename%20eq%20%27os_sr_avq_complete%27")
    if ($apiRows.Count -ne 1 -or [string]$apiRows[0].uniquename -cne 'os_sr_avq_complete' -or
        [int]$apiRows[0].statecode -ne 0 -or [int]$apiRows[0].componentstate -ne 0) {
        Stop-AvqUpdater 'AVQ_API_HANDLER_MISMATCH'
    }
    $api = $apiRows[0]
    $completeSteps = @(Get-StepRowsForType -PluginTypeId ([string]$completeType.plugintypeid))
    $guardSteps = @(Get-StepRowsForType -PluginTypeId ([string]$guardType.plugintypeid))
    if ($completeSteps.Count -ne 1 -or $guardSteps.Count -ne 4) {
        Stop-AvqUpdater 'AVQ_REGISTRATION_SET_MISMATCH'
    }
    $registrationEvidence = [Collections.Generic.List[object]]::new()
    foreach ($step in @($completeSteps + $guardSteps)) {
        $messageName = Get-MessageName -MessageId ([string]$step._sdkmessageid_value)
        $filterEntityName = ''
        if (-not [string]::IsNullOrWhiteSpace([string]$step._sdkmessagefilterid_value)) {
            $filterEntityName = Get-FilterEntityName -FilterId ([string]$step._sdkmessagefilterid_value)
        }
        $registrationEvidence.Add([pscustomobject]@{
            Name = [string]$step.name
            TypeName = if ([string]$step._eventhandler_value -ceq [string]$completeType.plugintypeid) {
                'os_sr_avqg.CompleteAvailabilityQuery'
            } else { 'os_sr_avqg.ProtectAvailabilityQuery' }
            Message = $messageName
            PrimaryEntity = $filterEntityName
            Stage = [int]$step.stage
            Mode = [int]$step.mode
            Rank = [int]$step.rank
            State = [int]$step.statecode
            StepId = ConvertTo-CanonicalGuid -Value ([string]$step.sdkmessageprocessingstepid)
            StepIdentitySha256 = Get-IdentityFingerprint -Identifier ([string]$step.sdkmessageprocessingstepid)
            MessageIdentitySha256 = Get-IdentityFingerprint -Identifier ([string]$step._sdkmessageid_value)
        })
    }
    $registrationMatches = $true
    foreach ($expected in $script:Manifest.installed.registrations) {
        $match = @($registrationEvidence | Where-Object Name -CEQ ([string]$expected.stepName))
        if ($match.Count -ne 1) { $registrationMatches = $false; continue }
        $item = $match[0]
        $stepChecks = $item.Message -ceq [string]$expected.message -and
            $item.TypeName -ceq [string]$expected.pluginType -and
            $item.Stage -eq [int]$expected.stage -and $item.Mode -eq [int]$expected.mode -and
            $item.Rank -eq [int]$expected.rank -and $item.State -eq [int]$expected.state
        if ($expected.PSObject.Properties['primaryEntity']) {
            $stepChecks = $stepChecks -and
                $item.PrimaryEntity -ceq [string]$expected.primaryEntity
        }
        $registrationMatches = $registrationMatches -and $stepChecks
    }
    $integrationRole = Get-AvailabilityIntegrationRole
    $workflowRows = @(Get-PagedRows -Path "workflows?%24select=workflowid,name,statecode,statuscode&%24filter=name%20eq%20%27os_sr_avchk%27")
    $flowOff = $workflowRows.Count -eq 1 -and [int]$workflowRows[0].statecode -eq 0 -and
        [int]$workflowRows[0].statuscode -eq 1
    [pscustomobject]@{
        PackageVersion = [string]$package.version
        PackageModifiedOn = [string]$package.modifiedon
        PackageId = $packageId
        PackageIdentitySha256 = Get-IdentityFingerprint -Identifier $packageId
        AssemblyName = [string]$assembly.name
        AssemblyVersion = [string]$assembly.version
        AssemblyIdentitySha256 = Get-IdentityFingerprint -Identifier $assemblyId
        AssemblyFileStore = [int]$assembly.sourcetype -eq 4
        AssemblyUnmanaged = -not [bool]$assembly.ismanaged
        PluginTypes = @(
            foreach ($type in $types | Sort-Object typename -CaseSensitive) {
                [pscustomobject]@{
                    Name = [string]$type.typename
                    IdentitySha256 = Get-IdentityFingerprint -Identifier ([string]$type.plugintypeid)
                }
            }
        )
        ApiIdentitySha256 = Get-IdentityFingerprint -Identifier ([string]$api.customapiid)
        ApiMessageIdentitySha256 = Get-IdentityFingerprint -Identifier ([string]$api._sdkmessageid_value)
        ApiHandlerIsStepBacked = @($registrationEvidence | Where-Object {
            $_.Name -ceq 'os_sr_avqg_stp_complete' -and
            $_.TypeName -ceq 'os_sr_avqg.CompleteAvailabilityQuery' -and
            $_.Message -ceq 'os_sr_avq_complete'
        }).Count -eq 1
        RegistrationsMatch = $registrationMatches
        RegistrationCount = $registrationEvidence.Count
        Registrations = @($registrationEvidence)
        SolutionMembershipCount = $membership.Count
        SolutionMembershipSha256 = $membership.Sha256
        SecuritySha256 = (Get-SecurityFingerprint).Sha256
        AvailabilityIntegrationRole = $integrationRole
        FlowOff = $flowOff
        FlowState = if ($workflowRows.Count -eq 1) { [int]$workflowRows[0].statecode } else { -1 }
        TargetTopologyMatches = $true
    }
}

function Get-ArtifactPairEvidence {
    $candidate = $script:Manifest.candidate
    $rollback = $script:Manifest.rollbackArtifact
    $candidatePath = if ([string]::IsNullOrWhiteSpace($ArtifactPath)) {
        Join-Path $script:Root ([string]$candidate.packageFile)
    } else { $ArtifactPath }
    if ([string]::IsNullOrWhiteSpace($RollbackArtifactPath)) {
        Stop-AvqUpdater 'AVQ_ROLLBACK_ARTIFACT_REQUIRED'
    }
    $candidateEvidence = Get-PackageArtifactEvidence -Path $candidatePath `
        -ExpectedPackageSha256 ([string]$candidate.packageSha256) `
        -ExpectedPackageVersion ([string]$candidate.packageVersion) `
        -ExpectedAssemblySha256 ([string]$candidate.embeddedDllSha256) `
        -ExpectedAssemblyVersion ([string]$candidate.assemblyVersion) `
        -ExpectedFileVersion ([string]$candidate.fileVersion) `
        -ExpectedProductVersion ([string]$candidate.productVersion) `
        -ExpectedPluginTypes @($candidate.expectedPluginTypes)
    $rollbackEvidence = Get-PackageArtifactEvidence -Path $RollbackArtifactPath `
        -ExpectedPackageSha256 ([string]$rollback.packageSha256) `
        -ExpectedPackageVersion ([string]$rollback.packageVersion) `
        -ExpectedAssemblySha256 ([string]$rollback.embeddedDllSha256) `
        -ExpectedAssemblyVersion ([string]$rollback.assemblyVersion) `
        -ExpectedFileVersion ([string]$rollback.fileVersion) `
        -ExpectedProductVersion ([string]$rollback.productVersion) `
        -ExpectedPluginTypes @($rollback.pluginTypes)
    [pscustomobject]@{ Candidate = $candidateEvidence; Rollback = $rollbackEvidence }
}

function Get-PlanResult {
    param([Parameter(Mandatory)][object]$Artifacts)
    $candidate = $Artifacts.Candidate
    $rollback = $Artifacts.Rollback
    $ready = $candidate.PluginTypeSetMatches -and $rollback.PluginTypeSetMatches
    [pscustomobject]@{
        Result = if ($ready) {
            'AVQ_PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED'
        } else {
            'AVQ_PACKAGE_UPDATE_PLAN_BLOCKED_PLUGIN_TYPE_SET_MISMATCH'
        }
        CandidatePackageSha256 = $candidate.PackageSha256
        CandidateAssemblySha256 = $candidate.AssemblySha256
        CandidatePackageVersion = $candidate.PackageVersion
        CandidateAssemblyVersion = $candidate.AssemblyVersion
        CandidatePluginTypes = $candidate.PluginTypes
        ExpectedPluginTypes = @($script:Manifest.candidate.expectedPluginTypes)
        UnregisteredPluginTypes = $candidate.ExtraPluginTypes
        RollbackPackageSha256 = $rollback.PackageSha256
        RollbackAssemblySha256 = $rollback.AssemblySha256
        RollbackPluginTypes = $rollback.PluginTypes
        RollbackMatchesInstalledPluginTypes = $rollback.PluginTypeSetMatches
        NetworkOperations = 0
        DispatchCount = 0
        AutomaticRetries = 0
        JournalWritten = $script:JournalWritten
    }
}

function Get-PreflightResult {
    param(
        [Parameter(Mandatory)][object]$Artifacts,
        [Parameter(Mandatory)][object]$PacIdentity,
        [Parameter(Mandatory)][object]$Snapshot
    )
    $installed = $script:Manifest.installed
    $identityMatches = $Snapshot.PackageIdentitySha256 -ceq [string]$installed.package.identitySha256 -and
        $Snapshot.AssemblyIdentitySha256 -ceq [string]$installed.assembly.identitySha256 -and
        $Snapshot.ApiIdentitySha256 -ceq [string]$installed.customApi.identitySha256 -and
        $Snapshot.ApiMessageIdentitySha256 -ceq [string]$installed.customApi.messageIdentitySha256
    $typesMatch = Test-ExactPluginTypeSet `
        -Expected @($installed.pluginTypes | ForEach-Object { [string]$_.name }) `
        -Actual @($Snapshot.PluginTypes | ForEach-Object { [string]$_.Name })
    $typeIdentityMatches = $true
    foreach ($expected in $installed.pluginTypes) {
        $actual = @($Snapshot.PluginTypes | Where-Object Name -CEQ ([string]$expected.name))
        if ($actual.Count -ne 1 -or
            $actual[0].IdentitySha256 -cne [string]$expected.identitySha256) {
            $typeIdentityMatches = $false
        }
    }
    $registrationIdentitiesMatch = $true
    foreach ($expected in $installed.registrations) {
        $actual = @($Snapshot.Registrations | Where-Object Name -CEQ ([string]$expected.stepName))
        if ($actual.Count -ne 1 -or
            $actual[0].StepIdentitySha256 -cne [string]$expected.identitySha256 -or
            ($expected.PSObject.Properties['messageIdentitySha256'] -and
                $actual[0].MessageIdentitySha256 -cne [string]$expected.messageIdentitySha256)) {
            $registrationIdentitiesMatch = $false
        }
    }
    $membershipMatches = $Snapshot.SolutionMembershipCount -eq [int]$script:Manifest.solution.membershipCount -and
        $Snapshot.SolutionMembershipSha256 -ceq [string]$script:Manifest.solution.membershipSha256
    $securityMatches = $Snapshot.SecuritySha256 -ceq [string]$script:Manifest.security.baselineSha256
    $integrationRoleMatches = $Snapshot.AvailabilityIntegrationRole.ExactPrivilegeSet -and
        $Snapshot.AvailabilityIntegrationRole.Unassigned
    $packageVersionMatches = $Snapshot.PackageVersion -ceq [string]$installed.package.recordVersion
    $packageModifiedOnMatches = Test-DateTimeEqual -Left $Snapshot.PackageModifiedOn `
        -Right ([string]$installed.package.modifiedOn)
    $assemblyVersionMatches = $Snapshot.AssemblyVersion -ceq [string]$installed.assembly.version
    $assemblyNameMatches = $Snapshot.AssemblyName -ceq [string]$installed.assembly.name
    $installedMatches = $packageVersionMatches -and $packageModifiedOnMatches -and
        $assemblyVersionMatches -and $assemblyNameMatches -and
        $Snapshot.AssemblyFileStore -and $Snapshot.AssemblyUnmanaged
    $allOtherGates = $identityMatches -and $typesMatch -and $typeIdentityMatches -and
        $registrationIdentitiesMatch -and $Snapshot.RegistrationsMatch -and
        $Snapshot.ApiHandlerIsStepBacked -and $membershipMatches -and $securityMatches -and
        $integrationRoleMatches -and $installedMatches -and $Snapshot.FlowOff -and
        $PacIdentity.EnvironmentName -ceq [string]$script:Manifest.target.environmentName
    $candidateTypeMismatch = -not $Artifacts.Candidate.PluginTypeSetMatches
    $ready = $allOtherGates -and -not $candidateTypeMismatch
    [pscustomobject]@{
        Result = if ($ready) {
            'PROD_AVQ_PACKAGE_PREFLIGHT_READY_NOT_DISPATCHED'
        } elseif ($candidateTypeMismatch -and $allOtherGates) {
            'PROD_AVQ_PACKAGE_PREFLIGHT_BLOCKED_CANDIDATE_TYPE_SET_MISMATCH'
        } else {
            'PROD_AVQ_PACKAGE_PREFLIGHT_BLOCKED'
        }
        EnvironmentName = $PacIdentity.EnvironmentName
        InstalledPackageVersion = $Snapshot.PackageVersion
        InstalledAssemblyVersion = $Snapshot.AssemblyVersion
        RegisteredPluginTypes = $Snapshot.PluginTypes
        RegistrationCount = $Snapshot.RegistrationCount
        SolutionMembershipCount = $Snapshot.SolutionMembershipCount
        SolutionMembershipSha256 = $Snapshot.SolutionMembershipSha256
        SecurityBaselineSha256 = $Snapshot.SecuritySha256
        PackageIdentityMatches = $identityMatches
        PackageVersionMatches = $packageVersionMatches
        PackageModifiedOnMatches = $packageModifiedOnMatches
        AssemblyVersionMatches = $assemblyVersionMatches
        AssemblyNameMatches = $assemblyNameMatches
        AssemblyFileStore = $Snapshot.AssemblyFileStore
        AssemblyUnmanaged = $Snapshot.AssemblyUnmanaged
        RegisteredPluginTypeSetMatches = $typesMatch
        RegisteredPluginTypeIdentitiesMatch = $typeIdentityMatches
        RegistrationSetMatches = $Snapshot.RegistrationsMatch
        RegistrationIdentitiesMatch = $registrationIdentitiesMatch
        ApiHandlerVerified = $Snapshot.ApiHandlerIsStepBacked
        SolutionMembershipMatches = $membershipMatches
        SecurityBaselineMatches = $securityMatches
        AvailabilityIntegrationRoleMatches = $integrationRoleMatches
        FlowOff = $Snapshot.FlowOff
        CandidatePluginTypeSetMatches = $Artifacts.Candidate.PluginTypeSetMatches
        CandidatePluginTypes = $Artifacts.Candidate.PluginTypes
        UnregisteredPluginTypes = $Artifacts.Candidate.ExtraPluginTypes
        RollbackArtifactVerified = $Artifacts.Rollback.PluginTypeSetMatches
        ReadOnlyRequestCount = $script:ReadRequestCount
        PacVersionCheckCount = 1
        PacIdentityCheckCount = $script:PacIdentityCheckCount
        DispatchCount = 0
        RetryCount = 0
        JournalWritten = $script:JournalWritten
        CredentialsLogged = $false
        RawErrorTextLogged = $false
    }
}

function Assert-ExternalPath {
    param([Parameter(Mandatory)][string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    $relative = [IO.Path]::GetRelativePath($script:Root, $full)
    if ($relative -eq '.' -or
        (-not [IO.Path]::IsPathRooted($relative) -and $relative -notmatch '^\.\.(\\|$)')) {
        Stop-AvqUpdater 'AVQ_PROTECTED_INPUT_PATH_REQUIRED'
    }
    $full
}

function Read-ApprovalEvidence {
    $path = Assert-ExternalPath -Path $ApprovalEvidencePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Stop-AvqUpdater 'AVQ_PRODUCTION_APPROVAL_REQUIRED'
    }
    try { $approval = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json }
    catch { Stop-AvqUpdater 'AVQ_PRODUCTION_APPROVAL_INVALID' }
    $now = [DateTimeOffset]::UtcNow
    $from = [DateTimeOffset]::MinValue
    $until = [DateTimeOffset]::MinValue
    $styles = [Globalization.DateTimeStyles]::AssumeUniversal
    if ($null -eq $approval -or
        [int]$approval.schemaVersion -ne 1 -or
        [string]$approval.operation -cne 'AVQ_PACKAGE_UPDATE' -or
        [string]$approval.status -cne 'APPROVED' -or
        [string]$approval.scope -cne 'EXISTING_PACKAGE_CONTENT_ONLY' -or
        [string]$approval.targetEnvironmentIdentitySha256 -cne
            [string]$script:Manifest.target.environmentIdentitySha256 -or
        [string]$approval.targetOrganizationIdentitySha256 -cne
            [string]$script:Manifest.target.organizationIdentitySha256 -or
        [string]$approval.candidatePackageSha256 -cne
            [string]$script:Manifest.candidate.packageSha256 -or
        [string]$approval.rollbackPackageSha256 -cne
            [string]$script:Manifest.rollbackArtifact.packageSha256 -or
        [int]$approval.maximumDispatchCount -ne 1 -or
        [int]$approval.automaticRetries -ne 0 -or
        [string]$approval.approvalCommit -cnotmatch '^[0-9a-f]{40,64}$' -or
        -not [DateTimeOffset]::TryParse([string]$approval.validFromUtc,
            [Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$from) -or
        -not [DateTimeOffset]::TryParse([string]$approval.validUntilUtc,
            [Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$until) -or
        $from -ge $until -or $now -lt $from -or $now -gt $until) {
        Stop-AvqUpdater 'AVQ_PRODUCTION_APPROVAL_INVALID'
    }
    [pscustomobject]@{
        ApprovalSha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        ApprovalCommit = [string]$approval.approvalCommit
    }
}

function Write-NewJournal {
    param([Parameter(Mandatory)][object]$Journal)
    $path = Assert-ExternalPath -Path $JournalPath
    $parent = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
        Stop-AvqUpdater 'AVQ_JOURNAL_PATH_INVALID'
    }
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-Json -InputObject $Journal -Depth 20))
    try {
        $stream = [IO.File]::Open($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
    } catch {
        Stop-AvqUpdater 'AVQ_JOURNAL_PATH_INVALID'
    }
    $path
}

function Save-Journal {
    param([Parameter(Mandatory)][object]$Journal)
    $path = Assert-ExternalPath -Path $JournalPath
    $temporaryPath = $path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-Json -InputObject $Journal -Depth 20))
    try {
        $stream = [IO.File]::Open($temporaryPath, [IO.FileMode]::CreateNew,
            [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        [IO.File]::Move($temporaryPath, $path, $true)
    } catch {
        Stop-AvqUpdater 'AVQ_JOURNAL_WRITE_FAILED'
    } finally {
        if (Test-Path -LiteralPath $temporaryPath) {
            Remove-Item -LiteralPath $temporaryPath -Force
        }
    }
}

function Invoke-PacPluginPush {
    param(
        [Parameter(Mandatory)][string]$ExecutablePath,
        [Parameter(Mandatory)][string[]]$Arguments
    )
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $ExecutablePath
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $Arguments) { $null = $start.ArgumentList.Add($argument) }
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        $script:DispatchCount++
        if (-not $process.Start()) {
            $script:DispatchCount--
            return [pscustomobject]@{ Classification = 'NOT_DISPATCHED' }
        }
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $stderr = $stderrTask.GetAwaiter().GetResult()
        $text = "$stdout`n$stderr"
        if ($process.ExitCode -eq 0 -and
            $text -match '(?is)(plugin\s*package|pluginpackage|plug-in\s*package).{0,100}(successfully|succeeded|updated|pushed)|(successfully|succeeded).{0,100}(plugin\s*package|pluginpackage|plug-in\s*package)') {
            return [pscustomobject]@{ Classification = 'PAC_SUCCESS_REPORTED' }
        }
        if ($process.ExitCode -ne 0 -and
            $text -match '(?im)^\s*(?:error|fatal):\s*(?:unknown command|missing required option|invalid value for option|could not find file|file not found)\b') {
            return [pscustomobject]@{ Classification = 'PAC_CLEAR_COMMAND_REJECTION' }
        }
        [pscustomobject]@{ Classification = 'PAC_RESULT_AMBIGUOUS' }
    } catch {
        [pscustomobject]@{ Classification = 'PAC_RESULT_AMBIGUOUS' }
    } finally {
        $process.Dispose()
    }
}

function Invoke-AvqUpdaterMain {
    if ($Mode -in @('Preflight', 'Apply', 'Reconcile') -and
        (@($OrganizationUrl, $ExpectedEnvironmentId, $ExpectedOrganizationId |
            Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0)) {
        Stop-AvqUpdater 'AVQ_REQUIRED_TARGET_INPUT_MISSING'
    }
    if ($Mode -in @('Preflight', 'Apply') -and
        [string]::IsNullOrWhiteSpace($RollbackArtifactPath)) {
        Stop-AvqUpdater 'AVQ_ROLLBACK_ARTIFACT_REQUIRED'
    }
    if ($Mode -ceq 'Reconcile' -and [string]::IsNullOrWhiteSpace($RollbackArtifactPath)) {
        Stop-AvqUpdater 'AVQ_ROLLBACK_ARTIFACT_REQUIRED'
    }
    if (($Mode -ceq 'Apply' -and
            ([string]::IsNullOrWhiteSpace($JournalPath) -or
                (Test-Path -LiteralPath $JournalPath))) -or
        ($Mode -ceq 'Reconcile' -and
            ([string]::IsNullOrWhiteSpace($JournalPath) -or
                -not (Test-Path -LiteralPath $JournalPath -PathType Leaf)))) {
        Stop-AvqUpdater 'AVQ_JOURNAL_PATH_INVALID'
    }
    if ($Mode -ceq 'Apply' -and [string]::IsNullOrWhiteSpace($ApprovalEvidencePath)) {
        Stop-AvqUpdater 'AVQ_PRODUCTION_APPROVAL_REQUIRED'
    }
    if ($Mode -ceq 'Reconcile') {
        $journalPath = Assert-ExternalPath -Path $JournalPath
        try { $journal = Get-Content -LiteralPath $journalPath -Raw | ConvertFrom-Json }
        catch { Stop-AvqUpdater 'AVQ_JOURNAL_NOT_RECONCILABLE' }
        if ([int]$journal.schemaVersion -ne 1 -or
            [int]$journal.dispatchCount -ne 1 -or [int]$journal.retryCount -ne 0 -or
            [string]$journal.targetEnvironmentIdentitySha256 -cne
                [string]$script:Manifest.target.environmentIdentitySha256 -or
            [string]$journal.targetOrganizationIdentitySha256 -cne
                [string]$script:Manifest.target.organizationIdentitySha256 -or
            [string]$journal.artifactSha256 -cne [string]$script:Manifest.candidate.packageSha256 -or
            [string]$journal.dispatchState -cnotin @('DISPATCH_RESERVED', 'OUTCOME_AMBIGUOUS', 'RECONCILED')) {
            Stop-AvqUpdater 'AVQ_JOURNAL_NOT_RECONCILABLE'
        }
    }
    $artifacts = Get-ArtifactPairEvidence
    if ($Mode -ceq 'Plan') { return Get-PlanResult -Artifacts $artifacts }
    if ($Mode -ceq 'Apply' -and -not $artifacts.Candidate.PluginTypeSetMatches) {
        Stop-AvqUpdater 'AVQ_CANDIDATE_NOT_DEPLOYABLE'
    }
    $approval = if ($Mode -ceq 'Apply') { Read-ApprovalEvidence } else { $null }
    $OrganizationUrl = ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl
    $null = ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId
    $null = ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId
    $pacPath = Get-PacExecutablePath
    $pacIdentity = Get-PacTargetIdentity -ExecutablePath $pacPath
    Set-DataverseConnection -PacIdentity $pacIdentity
    $snapshot = Get-ProductionSnapshot
    $preflight = Get-PreflightResult -Artifacts $artifacts -PacIdentity $pacIdentity -Snapshot $snapshot
    if ($Mode -ceq 'Preflight' -or $Mode -ceq 'Reconcile') {
        if ($Mode -ceq 'Reconcile') {
            return [pscustomobject]@{
                Result = if ($preflight.InstalledAssemblyVersion -ceq
                    [string]$script:Manifest.candidate.assemblyVersion) {
                    'AVQ_PACKAGE_DISPATCH_RECONCILED_INSTALLED'
                } elseif ($preflight.InstalledAssemblyVersion -ceq
                    [string]$script:Manifest.installed.assembly.version) {
                    'AVQ_PACKAGE_DISPATCH_RECONCILED_NOT_INSTALLED'
                } else { 'AVQ_PACKAGE_DISPATCH_REQUIRES_OPERATOR_REVIEW' }
                Preflight = $preflight
                DispatchCount = 0
                RetryCount = 0
                JournalReusedWithoutDispatch = $true
            }
        }
        return $preflight
    }
    if ($preflight.Result -cne 'PROD_AVQ_PACKAGE_PREFLIGHT_READY_NOT_DISPATCHED') {
        Stop-AvqUpdater 'AVQ_PREFLIGHT_NOT_READY'
    }
    $arguments = [string[]]@(
        'plugin', 'push',
        '--environment', (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl),
        '--pluginId', [string]$snapshot.PackageId,
        '--pluginFile', [IO.Path]::GetFullPath([string]$artifacts.Candidate.FullPath),
        '--type', 'Nuget',
        '--configuration', 'Release'
    )
    $journal = [ordered]@{
        schemaVersion = 1
        createdAtUtc = [DateTime]::UtcNow.ToString('o')
        targetEnvironmentIdentitySha256 = [string]$script:Manifest.target.environmentIdentitySha256
        targetOrganizationIdentitySha256 = [string]$script:Manifest.target.organizationIdentitySha256
        packageIdentitySha256 = [string]$snapshot.PackageIdentitySha256
        artifactSha256 = [string]$artifacts.Candidate.PackageSha256
        rollbackArtifactSha256 = [string]$artifacts.Rollback.PackageSha256
        approvalEvidenceSha256 = [string]$approval.ApprovalSha256
        approvalCommit = [string]$approval.ApprovalCommit
        dispatchState = 'DISPATCH_RESERVED'
        dispatchCount = 1
        retryCount = 0
        preflightResult = [string]$preflight.Result
    }
    Write-NewJournal -Journal $journal | Out-Null
    $script:JournalWritten = $true
    $pacResult = Invoke-PacPluginPush -ExecutablePath $pacPath -Arguments $arguments
    if ($pacResult.Classification -cne 'PAC_SUCCESS_REPORTED') {
        $journal.dispatchState = if ($pacResult.Classification -ceq 'NOT_DISPATCHED') {
            'NOT_DISPATCHED'
        } else { 'OUTCOME_AMBIGUOUS' }
        Save-Journal -Journal $journal
        return [pscustomobject]@{
            Result = if ($pacResult.Classification -ceq 'NOT_DISPATCHED') {
                'AVQ_PACKAGE_NOT_DISPATCHED'
            } else { 'AVQ_PACKAGE_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION' }
            DispatchCount = $script:DispatchCount
            RetryCount = 0
            JournalWritten = $true
            RawPacOutputLogged = $false
        }
    }
    $script:ReadRequestCount = 0
    $post = Get-ProductionSnapshot
    $postVersionMatches = $post.AssemblyVersion -ceq [string]$script:Manifest.candidate.assemblyVersion
    $postTypesMatch = Test-ExactPluginTypeSet `
        -Expected @($script:Manifest.candidate.expectedPluginTypes) `
        -Actual @($post.PluginTypes | ForEach-Object { [string]$_.Name })
    $postIdentityMatches = $post.PackageIdentitySha256 -ceq $snapshot.PackageIdentitySha256 -and
        $post.AssemblyIdentitySha256 -ceq $snapshot.AssemblyIdentitySha256 -and
        $post.ApiIdentitySha256 -ceq $snapshot.ApiIdentitySha256 -and
        $post.ApiMessageIdentitySha256 -ceq $snapshot.ApiMessageIdentitySha256
    $postMembershipMatches = $post.SolutionMembershipCount -eq $snapshot.SolutionMembershipCount -and
        $post.SolutionMembershipSha256 -ceq $snapshot.SolutionMembershipSha256
    $postSecurityMatches = $post.SecuritySha256 -ceq $snapshot.SecuritySha256
    $postModifiedOnAdvanced = -not (Test-DateTimeEqual `
        -Left $post.PackageModifiedOn -Right $snapshot.PackageModifiedOn)
    if (-not ($postVersionMatches -and $postTypesMatch -and $postIdentityMatches -and
        $post.RegistrationsMatch -and $postMembershipMatches -and $postSecurityMatches -and
        $postModifiedOnAdvanced)) {
        $journal.dispatchState = 'OUTCOME_AMBIGUOUS'
        Save-Journal -Journal $journal
        return [pscustomobject]@{
            Result = 'AVQ_PACKAGE_POST_UPDATE_READBACK_MISMATCH_REQUIRES_REVIEW'
            DispatchCount = $script:DispatchCount
            RetryCount = 0
            JournalWritten = $true
        }
    }
    $journal.dispatchState = 'RECONCILED'
    $journal.finalClassification = 'AVQ_PACKAGE_UPDATE_CONFIRMED'
    Save-Journal -Journal $journal
    [pscustomobject]@{
        Result = 'AVQ_PACKAGE_UPDATE_CONFIRMED'
        PackageVersion = [string]$post.PackageVersion
        AssemblyVersion = [string]$post.AssemblyVersion
        CandidatePackageSha256 = [string]$artifacts.Candidate.PackageSha256
        RollbackPackageSha256 = [string]$artifacts.Rollback.PackageSha256
        DispatchCount = $script:DispatchCount
        RetryCount = 0
        ReadOnlyRequestCount = $script:ReadRequestCount
        JournalWritten = $true
        RawPacOutputLogged = $false
    }
}

if (-not $FunctionsOnly) {
    try {
        Invoke-AvqUpdaterMain
    } catch {
        $code = if ($_.Exception.Message -match '^AVQ_[A-Z0-9_]+$') {
            $_.Exception.Message
        } else {
            'AVQ_UPDATER_FAILED'
        }
        [pscustomobject]@{
            Result = 'AVQ_DEPLOYMENT_NOT_DISPATCHED'
            FailureCode = $code
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount
            DispatchCount = $script:DispatchCount
            AutomaticRetries = 0
            JournalWritten = $script:JournalWritten
            CredentialsLogged = $false
            RawErrorTextLogged = $false
        }
        exit 1
    }
}
