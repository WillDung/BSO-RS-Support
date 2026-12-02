#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BaselineSolutionDirectory,
    [Parameter(Mandatory)][string]$AvailabilityQueryPackagePath,
    [Parameter(Mandatory)][string]$OutputPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$baselineRoot = [IO.Path]::GetFullPath($BaselineSolutionDirectory)
$packagePath = [IO.Path]::GetFullPath($AvailabilityQueryPackagePath)
$outputFullPath = [IO.Path]::GetFullPath($OutputPath)
$relativeOutputPath = [IO.Path]::GetRelativePath($repositoryRoot, $outputFullPath)
if ($relativeOutputPath -eq '.' -or
    (-not [IO.Path]::IsPathRooted($relativeOutputPath) -and $relativeOutputPath -notmatch '^\.\.(\\|$)')) {
    throw 'Build output must be outside the repository.'
}
if (-not (Test-Path -LiteralPath $baselineRoot -PathType Container)) {
    throw 'A freshly exported and unpacked baseline solution directory is required.'
}
if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
    throw 'The built Availability Query NuGet package is required.'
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

$solutionPath = Join-Path $baselineRoot 'Other\Solution.xml'
$workflowDirectory = Join-Path $baselineRoot 'Workflows'
$apiSource = Join-Path $repositoryRoot 'solutions\customapis\os_sr_avq_complete'
$flowSource = Join-Path $repositoryRoot 'solutions\AvailabilityQuery\os_sr_avchk.clientdata.json'
foreach ($requiredPath in @($solutionPath, $workflowDirectory, $apiSource, $flowSource)) {
    if (-not (Test-Path -LiteralPath $requiredPath)) {
        throw "Required Phase 2.2D source or baseline component is missing: $requiredPath"
    }
}

[xml]$solution = [IO.File]::ReadAllText($solutionPath)
$solutionName = $solution.SelectSingleNode('//*[local-name()="UniqueName"]')
if ($null -eq $solutionName -or $solutionName.InnerText -cne 'os_sr_bso_rs_support') {
    throw 'Baseline solution identity does not match os_sr_bso_rs_support.'
}
$versionNode = $solution.SelectSingleNode('//*[local-name()="SolutionManifest"]/*[local-name()="Version"]')
if ($null -eq $versionNode) { throw 'Baseline solution version is missing.' }
$parsedVersion = [version]::Parse($versionNode.InnerText)
if ($parsedVersion.Revision -lt 0) { throw 'Baseline solution version must use four parts.' }
$versionNode.InnerText = '{0}.{1}.{2}.{3}' -f $parsedVersion.Major, $parsedVersion.Minor,
    $parsedVersion.Build, ($parsedVersion.Revision + 1)

$rootComponents = $solution.SelectSingleNode('//*[local-name()="RootComponents"]')
if ($null -eq $rootComponents) { throw 'Baseline Solution.xml has no RootComponents element.' }
$workflowDataFiles = @(Get-ChildItem -LiteralPath $workflowDirectory -Filter '*.json.data.xml' -File)
$workflowMatches = @()
foreach ($dataFile in $workflowDataFiles) {
    [xml]$data = [IO.File]::ReadAllText($dataFile.FullName)
    if ($data.DocumentElement.GetAttribute('Name') -ceq 'os_sr_avchk') {
        $workflowMatches += [pscustomobject]@{
            DataPath = $dataFile.FullName
            JsonPath = Join-Path $baselineRoot ($data.SelectSingleNode('//*[local-name()="JsonFileName"]').InnerText.TrimStart('/').Replace('/', '\'))
            Id = ([guid]$data.DocumentElement.GetAttribute('WorkflowId').Trim('{}')).ToString('D').ToLowerInvariant()
        }
    }
}
if ($workflowMatches.Count -ne 1 -or
    -not (Test-Path -LiteralPath $workflowMatches[0].JsonPath -PathType Leaf)) {
    throw 'Baseline must contain exactly one complete os_sr_avchk workflow component.'
}
$flow = $workflowMatches[0]
$flowRoot = @($rootComponents.ChildNodes | Where-Object {
    $_.NodeType -eq [Xml.XmlNodeType]::Element -and
    $_.GetAttribute('type') -eq '29' -and
    $_.GetAttribute('id').Trim('{}') -ieq $flow.Id
})
if ($flowRoot.Count -ne 1) {
    throw 'Baseline Flow identity does not reconcile to exactly one type-29 solution root.'
}

$flowText = Get-Content -LiteralPath $flowSource -Raw
if ($flowText -notmatch '"operationId"\s*:\s*"InvokeHttp"' -or
    $flowText -notmatch 'new_sharedwebcontents_8b646' -or
    $flowText -match 'FindMeetingTimes_V2') {
    throw 'Phase 2.2D Flow source is not the reviewed Graph transport definition.'
}
$requestParameters = Join-Path $apiSource 'customapirequestparameters'
$expectedParameters = @(
    'CorrelationId', 'ErrorCode', 'ExpectedRowVersion', 'ExpiresAt',
    'ProviderResponse', 'QueriedAt', 'QueryId', 'ReasonCode', 'SlotsJson', 'TerminalStatus'
)
$actualParameters = @(Get-ChildItem -LiteralPath $requestParameters -Directory |
    ForEach-Object Name | Sort-Object)
if (@($actualParameters | Where-Object { $_ -notin $expectedParameters }).Count -gt 0 -or
    @($expectedParameters | Where-Object { $_ -notin $actualParameters }).Count -gt 0) {
    throw 'Custom API request metadata is not the complete reconciled contract plus ProviderResponse.'
}
$providerResponsePath = Join-Path $requestParameters 'ProviderResponse\customapirequestparameter.xml'
if (-not (Test-Path -LiteralPath $providerResponsePath -PathType Leaf)) {
    throw 'ProviderResponse API metadata is missing.'
}
[xml]$providerResponse = [IO.File]::ReadAllText($providerResponsePath)
if ($providerResponse.DocumentElement.GetAttribute('uniquename') -cne 'ProviderResponse' -or
    $providerResponse.SelectSingleNode('//*[local-name()="isoptional"]').InnerText -cne '1' -or
    $providerResponse.SelectSingleNode('//*[local-name()="type"]').InnerText -cne '10') {
    throw 'ProviderResponse must remain an optional String Custom API input.'
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$packageArchive = [IO.Compression.ZipFile]::OpenRead($packagePath)
try {
    $nuspec = @($packageArchive.Entries | Where-Object FullName -like '*.nuspec')
    $assembly = $packageArchive.GetEntry('lib/net462/os_sr_avqg.dll')
    if ($nuspec.Count -ne 1 -or $null -eq $assembly) {
        throw 'Availability Query package identity or assembly payload is invalid.'
    }
    $nuspecReader = [IO.StreamReader]::new($nuspec[0].Open())
    try { [xml]$packageMetadata = $nuspecReader.ReadToEnd() } finally { $nuspecReader.Dispose() }
    if ($packageMetadata.SelectSingleNode('//*[local-name()="id"]').InnerText -cne 'os_sr_avqg_pkg' -or
        $packageMetadata.SelectSingleNode('//*[local-name()="version"]').InnerText -cne '1.0.3') {
        throw 'Availability Query package must preserve its identity and use version 1.0.3.'
    }
} finally { $packageArchive.Dispose() }

$workRoot = Join-Path ([IO.Path]::GetTempPath()) "bso-rs-availability-22d-$([guid]::NewGuid().ToString('N'))"
$stageRoot = Join-Path $workRoot 'source'
$roundTripRoot = Join-Path $workRoot 'roundtrip'
$outputCreated = $false
try {
    New-Item -ItemType Directory -Path $stageRoot -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $stageRoot 'Other') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $stageRoot 'Workflows') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $stageRoot 'customapis') -Force | Out-Null
    foreach ($baselineOtherFile in Get-ChildItem -LiteralPath (Join-Path $baselineRoot 'Other') -Force) {
        Copy-Item -LiteralPath $baselineOtherFile.FullName -Destination (Join-Path $stageRoot 'Other') -Recurse -Force
    }

    $stagedSolutionPath = Join-Path $stageRoot 'Other\Solution.xml'
    foreach ($node in @($rootComponents.ChildNodes)) {
        if ($node.NodeType -eq [Xml.XmlNodeType]::Element) {
            [void]$rootComponents.RemoveChild($node)
        }
    }
    $flowRootComponent = $solution.CreateElement('RootComponent')
    $flowRootComponent.SetAttribute('type', '29')
    $flowRootComponent.SetAttribute('id', "{$($flow.Id)}")
    $flowRootComponent.SetAttribute('behavior', '0')
    [void]$rootComponents.AppendChild($flowRootComponent)
    $apiRootComponent = $solution.CreateElement('RootComponent')
    $apiRootComponent.SetAttribute('type', '10036')
    $apiRootComponent.SetAttribute('schemaName', 'os_sr_avq_complete')
    $apiRootComponent.SetAttribute('behavior', '0')
    [void]$rootComponents.AppendChild($apiRootComponent)
    [void]$solution.Save($stagedSolutionPath)

    $stagedFlowDirectory = Join-Path $stageRoot 'Workflows'
    $stagedFlowJson = Join-Path $stagedFlowDirectory ([IO.Path]::GetFileName($flow.JsonPath))
    Copy-Item -LiteralPath $flowSource -Destination $stagedFlowJson
    Copy-Item -LiteralPath $flow.DataPath -Destination (Join-Path $stagedFlowDirectory ([IO.Path]::GetFileName($flow.DataPath)))
    $stagedApi = Join-Path $stageRoot 'customapis\os_sr_avq_complete'
    Copy-Item -LiteralPath $apiSource -Destination $stagedApi -Recurse

    $outputCreated = $true
    $pack = @(& pac solution pack --zipfile $outputFullPath --folder $stageRoot --packagetype Unmanaged 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "PAC Phase 2.2D solution pack failed: $($pack -join ' ')"
    }

    New-Item -ItemType Directory -Path $roundTripRoot -Force | Out-Null
    $unpack = @(& pac solution unpack --zipfile $outputFullPath --folder $roundTripRoot --packagetype Unmanaged 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "PAC Phase 2.2D solution round-trip failed: $($unpack -join ' ')"
    }
    [xml]$roundTripSolution = [IO.File]::ReadAllText((Join-Path $roundTripRoot 'Other\Solution.xml'))
    $roundTripRoots = @($roundTripSolution.SelectNodes('//*[local-name()="RootComponent"]'))
    $rootSignatures = @($roundTripRoots | ForEach-Object {
        '{0}|{1}|{2}' -f $_.GetAttribute('type'), $_.GetAttribute('id'), $_.GetAttribute('schemaName')
    } | Sort-Object)
    $expectedRootSignatures = @(
        '10036||os_sr_avq_complete'
        "29|{$($flow.Id)}|"
    ) | Sort-Object
    $roundTripFlowJson = Join-Path $roundTripRoot ('Workflows\' + [IO.Path]::GetFileName($flow.JsonPath))
    $roundTripApiPath = Join-Path $roundTripRoot 'customapis\os_sr_avq_complete'
    $roundTripApiOutputs = Join-Path $roundTripApiPath 'customapiresponseproperties\ResultCode\customapiresponseproperty.xml'
    if ($roundTripRoots.Count -ne 2 -or
        [string]::Join('|', $rootSignatures) -cne [string]::Join('|', $expectedRootSignatures) -or
        -not (Test-Path -LiteralPath (Join-Path $roundTripApiPath 'customapi.xml')) -or
        -not (Test-Path -LiteralPath $roundTripApiOutputs) -or
        -not (Test-Path -LiteralPath $roundTripFlowJson)) {
        throw 'PAC round-trip changed the exact Phase 2.2D root/component set.'
    }
    if ((Get-ChildItem (Join-Path $roundTripRoot 'customapis\os_sr_avq_complete\customapirequestparameters') -Directory).Count -ne 10) {
        throw 'PAC round-trip omitted or duplicated Custom API request metadata.'
    }

    [pscustomobject]@{
        Result = 'PHASE_2_2D_MINIMAL_UNMANAGED_PACKAGE_BUILT'
        RootComponents = $roundTripRoots.Count
        FlowId = $flow.Id
        SolutionVersion = $roundTripSolution.SelectSingleNode('//*[local-name()="SolutionManifest"]/*[local-name()="Version"]').InnerText
        AvailabilityPackageSha256 = (Get-FileHash -LiteralPath $packagePath -Algorithm SHA256).Hash.ToLowerInvariant()
        SolutionPackageSha256 = (Get-FileHash -LiteralPath $outputFullPath -Algorithm SHA256).Hash.ToLowerInvariant()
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
