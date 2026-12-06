#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputPath,
    [switch]$AvailabilityPhase22D,
    [string]$BaselineSolutionDirectory,
    [string]$AvailabilityQueryPackagePath,
    [string]$CandidateCorePackagePath
)

$ErrorActionPreference = 'Stop'
if ($AvailabilityPhase22D) {
    if (-not [string]::IsNullOrWhiteSpace($CandidateCorePackagePath)) {
        throw 'CandidateCorePackagePath is not valid with -AvailabilityPhase22D.'
    }
    if ([string]::IsNullOrWhiteSpace($BaselineSolutionDirectory) -or
        [string]::IsNullOrWhiteSpace($AvailabilityQueryPackagePath)) {
        throw 'AvailabilityPhase22D requires a fresh baseline solution directory and Availability Query package path.'
    }
    & (Join-Path $PSScriptRoot 'Build-BsoRsAvailabilityPhase22D.ps1') `
        -BaselineSolutionDirectory $BaselineSolutionDirectory `
        -AvailabilityQueryPackagePath $AvailabilityQueryPackagePath `
        -OutputPath $OutputPath
    return
}
if (-not [string]::IsNullOrWhiteSpace($BaselineSolutionDirectory) -or
    -not [string]::IsNullOrWhiteSpace($AvailabilityQueryPackagePath)) {
    throw 'BaselineSolutionDirectory and AvailabilityQueryPackagePath are only valid with -AvailabilityPhase22D.'
}
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$solutionsRoot = Join-Path $repositoryRoot 'solutions'
$packageHash = '5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e'
$packageAssemblyHash = '626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b'
if ([string]::IsNullOrWhiteSpace($CandidateCorePackagePath) -or
    -not (Test-Path -LiteralPath $CandidateCorePackagePath -PathType Leaf)) {
    throw 'The qualified Core 1.0.16 package path is required.'
}
if ((Get-FileHash -LiteralPath $CandidateCorePackagePath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $packageHash) {
    throw 'Accepted unsigned package artifact hash does not match the approved local pin.'
}
$outputFullPath = [IO.Path]::GetFullPath($OutputPath)
$relativeOutputPath = [IO.Path]::GetRelativePath($repositoryRoot, $outputFullPath)
if ($relativeOutputPath -eq '.' -or
    (-not [IO.Path]::IsPathRooted($relativeOutputPath) -and $relativeOutputPath -notmatch '^\.\.(\\|$)')) {
    throw 'Build output must be outside the repository.'
}
if (Test-Path -LiteralPath $outputFullPath) {
    throw 'Build output already exists; choose a new path.'
}
$outputParent = Split-Path -Parent $outputFullPath
if (-not (Test-Path -LiteralPath $outputParent -PathType Container)) {
    throw 'Build output directory must already exist.'
}
if (-not (Get-Command pac -ErrorAction SilentlyContinue)) {
    throw 'PAC CLI is required for the local source pack and round-trip check.'
}

$workRoot = Join-Path ([IO.Path]::GetTempPath()) "bso-rs-solution-$([Guid]::NewGuid().ToString('N'))"
$sourceRoot = Join-Path $workRoot 'source'
$roundTripRoot = Join-Path $workRoot 'roundtrip'
$outputCreated = $false

function Get-RootComponentSignature {
    param([Parameter(Mandatory)][string]$SolutionPath)
    [xml]$xml = [IO.File]::ReadAllText($SolutionPath)
    @($xml.SelectNodes('//*[local-name()="RootComponent"]') | ForEach-Object {
        '{0}|{1}|{2}|{3}' -f $_.GetAttribute('type'), $_.GetAttribute('id'), $_.GetAttribute('schemaName'), $_.GetAttribute('behavior')
    } | Sort-Object)
}

function Get-Sha256 {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

try {
    New-Item -ItemType Directory -Path $sourceRoot -Force | Out-Null
    foreach ($directory in @(
        'AppModules', 'AppModuleSiteMaps', 'customapis', 'Entities',
        'OptionSets', 'Other', 'pluginpackages', 'Roles', 'WebResources'
    )) {
        $source = Join-Path $solutionsRoot $directory
        if (-not (Test-Path -LiteralPath $source -PathType Container)) {
            throw "Required canonical Solution source is missing: $directory"
        }
        Copy-Item -LiteralPath $source -Destination $sourceRoot -Recurse
    }

    $payloadSource = Join-Path $solutionsRoot 'CandidateConsole\WebResources\os_\bso'
    $payloadTarget = Join-Path $sourceRoot 'WebResources\os_\bso'
    New-Item -ItemType Directory -Path $payloadTarget -Force | Out-Null
    foreach ($fileName in @(
        'candidate-console-environment.js',
        'candidate-console-policy.js',
        'candidate-console.css',
        'candidate-console.html',
        'candidate-console.js'
    )) {
        $source = Join-Path $payloadSource $fileName
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Canonical web-resource payload is missing: $fileName"
        }
        Copy-Item -LiteralPath $source -Destination $payloadTarget
    }
    foreach ($fileName in @('recruitment-dashboard.html', 'recruitment-dashboard.js')) {
        $source = Join-Path $solutionsRoot "RecruitmentDashboard\WebResources\os_\bso\$fileName"
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Canonical web-resource payload is missing: $fileName"
        }
        Copy-Item -LiteralPath $source -Destination $payloadTarget
    }

    $manifestPath = Join-Path $sourceRoot 'Other\Solution.xml'
    $manifestSignatures = @(Get-RootComponentSignature -SolutionPath $manifestPath)
    $expectedSignatures = @(
        '1||os_sr_call|0', '1||os_sr_cand|0', '1||os_sr_csh|0', '1||os_sr_csrc|0',
        '1||os_sr_intv|0', '1||os_sr_loc|0', '1||os_sr_oprc|0', '1||os_sr_pos|0',
        '1||os_sr_ta|0', '1||systemuser|1',
        '20|{63d7bb93-0bd2-f111-a05a-000d3a64b349}||0',
        '20|{ebce003f-0bd8-f111-a05b-002248a1ba20}||0',
        '300||os_atsugground1availability_4d2f7|0',
        '61||os_/bso/candidate-console-environment.js|0',
        '61||os_/bso/candidate-console-policy.js|0', '61||os_/bso/candidate-console.css|0',
        '61||os_/bso/candidate-console.html|0', '61||os_/bso/candidate-console.js|0',
        '61||os_/bso/recruitment-dashboard.html|0', '61||os_/bso/recruitment-dashboard.js|0',
        '62||srapp|0', '80||srapp|0', '9||os_sr_callout|0', '9||os_sr_candstat|0'
    ) | Sort-Object
    if ([string]::Join("`n", $manifestSignatures) -cne [string]::Join("`n", $expectedSignatures)) {
        throw 'Release manifest does not match the reconciled 24-root source inventory.'
    }
    $canvasSource = Join-Path $solutionsRoot 'CanvasApps'
    $canvasFiles = if (Test-Path -LiteralPath $canvasSource -PathType Container) {
        @(Get-ChildItem -LiteralPath $canvasSource -Filter '*.msapp' -File -Recurse |
            Where-Object { $_.BaseName -match '^os_atsugground1availability_4d2f7(?:_|$)' })
    } else { @() }
    if (@($canvasFiles).Count -ne 1) {
        throw 'CANVAS_APP_SOURCE_MISSING: the declared Canvas App root has no local solution source.'
    }
    $canvasRelativePath = [IO.Path]::GetRelativePath($canvasSource, $canvasFiles[0].FullName)
    $canvasHash = (Get-FileHash -LiteralPath $canvasFiles[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    Copy-Item -LiteralPath $canvasSource -Destination $sourceRoot -Recurse
    if ((Test-Path -LiteralPath (Join-Path $sourceRoot 'SdkMessageProcessingSteps')) -or
        (Test-Path -LiteralPath (Join-Path $sourceRoot 'PluginAssemblies')) -or
        (Test-Path -LiteralPath (Join-Path $sourceRoot 'customapis\os_sr_devcs'))) {
        throw 'Inactive guard, rollback assembly, or temporary DEV API source leaked into the release staging tree.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'customapis\os_sr_cact\customapi.xml') -PathType Leaf)) {
        throw 'Candidate Core Custom API source is missing from the release staging tree.'
    }

    $environmentSource = [IO.File]::ReadAllText((Join-Path $payloadTarget 'candidate-console-environment.js'))
    if ($environmentSource -notmatch 'mode:\s*"UNCONFIGURED"' -or
        $environmentSource -notmatch 'candidateCoreEnabled:\s*false' -or
        $environmentSource -notmatch 'syntheticDataOnly:\s*true' -or
        $environmentSource -notmatch 'devDirectWriteFallbackEnabled:\s*false' -or
        $environmentSource -match 'organizationUrl:\s*"https?://') {
        throw 'Portable source configuration must remain unconfigured and fail closed.'
    }

    $htmlPath = Join-Path $payloadTarget 'candidate-console.html'
    $html = [IO.File]::ReadAllText($htmlPath)
    foreach ($resourceName in @(
        'candidate-console-environment.js',
        'candidate-console-policy.js',
        'candidate-console.js'
    )) {
        $resourcePath = Join-Path $payloadTarget $resourceName
        $expectedVersion = (Get-Sha256 -Bytes ([IO.File]::ReadAllBytes($resourcePath))).Substring(0, 12)
        $pattern = [regex]::Escape($resourceName) + '\?v=([0-9a-f]{12})'
        $match = [regex]::Match($html, $pattern)
        if (-not $match.Success -or $match.Groups[1].Value -cne $expectedVersion) {
            throw "Candidate Console cache-bust does not match the current source hash: $resourceName"
        }
    }

    $packagePath = Join-Path $sourceRoot 'pluginpackages\os_sr_cact_pkg\package\os_sr_cact_pkg.nupkg'
    Copy-Item -LiteralPath $CandidateCorePackagePath -Destination $packagePath -Force
    if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf) -or
        (Get-Sha256 -Bytes ([IO.File]::ReadAllBytes($packagePath))) -cne $packageHash) {
        throw 'Accepted unsigned package artifact hash does not match the approved local pin.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($packagePath)
    try {
        $assemblyEntry = $archive.GetEntry('lib/net462/os_sr_cact.dll')
        if ($null -eq $assemblyEntry) { throw 'Accepted package does not contain the expected plug-in assembly.' }
        $assemblyStream = $assemblyEntry.Open()
        $memoryStream = [IO.MemoryStream]::new()
        try {
            $assemblyStream.CopyTo($memoryStream)
            if ((Get-Sha256 -Bytes $memoryStream.ToArray()) -cne $packageAssemblyHash) {
                throw 'Accepted package assembly hash does not match the approved local pin.'
            }
        } finally {
            $memoryStream.Dispose()
            $assemblyStream.Dispose()
        }
    } finally { $archive.Dispose() }

    $pack = @(& pac solution pack --zipfile $outputFullPath --folder $sourceRoot --packagetype Unmanaged 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "PAC unmanaged source pack failed: $($pack -join ' ')"
    }
    $outputCreated = $true

    New-Item -ItemType Directory -Path $roundTripRoot -Force | Out-Null
    $unpack = @(& pac solution unpack --zipfile $outputFullPath --folder $roundTripRoot --packagetype Unmanaged 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "PAC unmanaged source unpack failed: $($unpack -join ' ')"
    }

    $packedSignatures = @(Get-RootComponentSignature -SolutionPath (Join-Path $roundTripRoot 'Other\Solution.xml'))
    if ($packedSignatures.Count -ne 24 -or
        [string]::Join("`n", $packedSignatures) -cne [string]::Join("`n", $manifestSignatures)) {
        throw 'PAC source round-trip changed the approved Solution root component set.'
    }
    if ((Get-Sha256 -Bytes ([IO.File]::ReadAllBytes((Join-Path $roundTripRoot 'pluginpackages\os_sr_cact_pkg\package\os_sr_cact_pkg.nupkg')))) -cne $packageHash) {
        throw 'PAC source round-trip changed the accepted Candidate Core package.'
    }
    $roundTripCanvas = Join-Path (Join-Path $roundTripRoot 'CanvasApps') $canvasRelativePath
    if (-not (Test-Path -LiteralPath $roundTripCanvas -PathType Leaf) -or
        (Get-FileHash -LiteralPath $roundTripCanvas -Algorithm SHA256).Hash.ToLowerInvariant() -cne $canvasHash) {
        throw 'PAC source round-trip omitted or changed the declared Custom Page binary.'
    }
    if ((Get-ChildItem -LiteralPath $roundTripRoot -Directory -Name) -contains 'SdkMessageProcessingSteps' -or
        (Get-ChildItem -LiteralPath $roundTripRoot -Directory -Name) -contains 'PluginAssemblies' -or
        (Get-ChildItem -LiteralPath $roundTripRoot 'customapis' -Directory -Name) -contains 'os_sr_devcs') {
        throw 'PAC source round-trip reintroduced an excluded release component.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $roundTripRoot 'customapis\os_sr_cact\customapi.xml') -PathType Leaf)) {
        throw 'PAC source round-trip omitted the Candidate Core Custom API.'
    }

    [pscustomobject]@{
        Result = 'UNMANAGED_SOURCE_ROUNDTRIP_PASS'
        RootComponents = $packedSignatures.Count
        PackageSha256 = $packageHash
        PackageAssemblySha256 = $packageAssemblyHash
        ManagedRelease = 'MANAGED_RELEASE_ARTIFACT_REQUIRES_APPROVED_TEST_REHEARSAL'
        OutputPath = $outputFullPath
    }
} catch {
    if ($outputCreated -and (Test-Path -LiteralPath $outputFullPath)) {
        Remove-Item -LiteralPath $outputFullPath -Force
    }
    throw
} finally {
    if (Test-Path -LiteralPath $workRoot -PathType Container) {
        Remove-Item -LiteralPath $workRoot -Recurse -Force
    }
}
