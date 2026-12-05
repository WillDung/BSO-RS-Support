#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Create', 'Verify')][string]$Mode,
    [Parameter(Mandatory)][string]$SourceRoot,
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$sourceRootFull = [IO.Path]::GetFullPath($SourceRoot)
$outputFull = [IO.Path]::GetFullPath($OutputDirectory)
$expectedHead = 'e75622c71884de8386ed30add8f5d0ba1f80b8bd'
$expectedResources = [ordered]@{
    'candidate-console-availability.js' = @{
        Path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console-availability.js'
        Sha256 = 'a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a'
    }
    'candidate-console-environment.js' = @{
        Path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console-environment.js'
        Sha256 = 'bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab'
    }
    'candidate-console-policy.js' = @{
        Path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js'
        Sha256 = '7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4'
    }
    'candidate-console.css' = @{
        Path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.css'
        Sha256 = '28815d060d8db4037a8751b71ffc21adcd2f9248212e3ba51545860ce695e14b'
    }
    'candidate-console.html' = @{
        Path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html'
        Sha256 = '24921d55fdd69a3737d115a9cdbe0ff0f0566807d70fe68728b5ffc7bb61cd08'
    }
    'candidate-console.js' = @{
        Path = 'solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js'
        Sha256 = '01941061f1edecd3e30cee45ed7df09ca9f30cb8b429fd450c0a765354c07f9a'
    }
}

function Get-Sha256([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Invoke-GitText {
    param([Parameter(Mandatory)][string[]]$Arguments)

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = 'git'
    $start.WorkingDirectory = $sourceRootFull
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $Arguments) { [void]$start.ArgumentList.Add($argument) }
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    if (-not $process.Start()) { throw 'OFFLINE_STAGE_GIT_START_FAILED' }
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $process.WaitForExit()
    $stdout = $stdoutTask.GetAwaiter().GetResult()
    $null = $stderrTask.GetAwaiter().GetResult()
    if ($process.ExitCode -ne 0) { throw 'OFFLINE_STAGE_GIT_COMMAND_FAILED' }
    $stdout.Trim()
}

function Read-GitBlob {
    param([Parameter(Mandatory)][string]$Path)

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = 'git'
    $start.WorkingDirectory = $sourceRootFull
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    [void]$start.ArgumentList.Add('cat-file')
    [void]$start.ArgumentList.Add('blob')
    [void]$start.ArgumentList.Add("$expectedHead`:$Path")
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    if (-not $process.Start()) { throw 'OFFLINE_STAGE_GIT_START_FAILED' }
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $buffer = [IO.MemoryStream]::new()
    try { $process.StandardOutput.BaseStream.CopyTo($buffer) }
    finally { $buffer.Dispose() }
    $process.WaitForExit()
    $null = $stderrTask.GetAwaiter().GetResult()
    if ($process.ExitCode -ne 0) { throw 'OFFLINE_STAGE_GIT_BLOB_READ_FAILED' }
    $buffer.ToArray()
}

function Assert-NoLink([string]$Path) {
    $current = [IO.Path]::GetFullPath($Path)
    while ($current) {
        $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw 'OFFLINE_STAGE_SYMLINK_REJECTED'
        }
        $current = [IO.Path]::GetDirectoryName($current)
    }
}

if (-not (Test-Path -LiteralPath $sourceRootFull -PathType Container)) {
    throw 'OFFLINE_STAGE_SOURCE_ROOT_MISSING'
}
Assert-NoLink $sourceRootFull
if ((Invoke-GitText -Arguments @('rev-parse', '--show-toplevel')) -cne
    $sourceRootFull.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)) {
    throw 'OFFLINE_STAGE_SOURCE_ROOT_NOT_REPOSITORY'
}
if ((Invoke-GitText -Arguments @('rev-parse', 'HEAD')) -cne $expectedHead -or
    (Invoke-GitText -Arguments @('rev-parse', '--abbrev-ref', 'HEAD')) -cne 'HEAD') {
    throw 'OFFLINE_STAGE_SOURCE_HEAD_INVALID'
}
if (Invoke-GitText -Arguments @('status', '--porcelain', '--untracked-files=all')) {
    throw 'OFFLINE_STAGE_SOURCE_NOT_CLEAN'
}
$outsidePath = [IO.Path]::GetRelativePath($sourceRootFull, $outputFull)
$separator = [string][IO.Path]::DirectorySeparatorChar
if (($outsidePath -cne '..' -and
        -not $outsidePath.StartsWith('..' + $separator, [StringComparison]::Ordinal) -and
        -not [IO.Path]::IsPathRooted($outsidePath)) -or
    [IO.Path]::GetFileName($outputFull) -cnotmatch '^ux-c05-staging-[A-Za-z0-9-]+$' -or
    $outputFull.StartsWith('\\', [StringComparison]::Ordinal)) {
    throw 'OFFLINE_STAGE_OUTPUT_MUST_BE_OUTSIDE_REPOSITORY'
}
Assert-NoLink ([IO.Path]::GetDirectoryName($outputFull))

$bytes = [ordered]@{}
$resources = [System.Collections.Generic.List[object]]::new()
foreach ($name in $expectedResources.Keys) {
    $content = Read-GitBlob -Path $expectedResources[$name].Path
    if ((Get-Sha256 $content) -cne $expectedResources[$name].Sha256) {
        throw 'OFFLINE_STAGE_SOURCE_PIN_MISMATCH'
    }
    $bytes[$name] = $content
    $resources.Add([ordered]@{ path = $name; sha256 = (Get-Sha256 $content) })
}
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$html = $utf8.GetString($bytes['candidate-console.html'])
$tags = [regex]::Matches($html, '(?i)<\s*(?:script|link)\b[^>]*>')
$attributes = [regex]::Matches($html, '(?i)(?<![\w:.-])(?:src|href)\s*=')
if ($tags.Count -ne 5 -or $attributes.Count -ne 5 -or
    [regex]::IsMatch($html, '(?i)(?<![\w:.-])srcset\s*=') -or
    [regex]::Matches($html, '<script src="\.\./\.\./ClientGlobalContext\.js\.aspx">').Count -ne 1) {
    throw 'OFFLINE_STAGE_REFERENCE_NOT_ALLOWLISTED'
}
foreach ($name in @(
        'candidate-console-environment.js',
        'candidate-console-policy.js',
        'candidate-console.css',
        'candidate-console.js'
    )) {
    $literal = [regex]::Escape($name)
    $pattern = if ($name -ceq 'candidate-console.css') {
        "<link rel=`"stylesheet`" href=`"$literal\?v=([0-9a-f]{12})`">"
    } else {
        "<script defer src=`"$literal\?v=([0-9a-f]{12})`">"
    }
    $reference = [regex]::Match($html, $pattern)
    $literalMatches = @([regex]::Matches($html, $literal))
    if ($literalMatches.Count -ne 1 -or
        -not $reference.Success -or
        $reference.Groups[1].Value -cne (Get-Sha256 $bytes[$name]).Substring(0, 12)) {
        throw 'OFFLINE_STAGE_CACHE_BINDING_INVALID'
    }
}

$inventory = [ordered]@{
    classification = 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE'
    resources = @($resources)
}
$inventoryJson = ConvertTo-Json -InputObject $inventory -Depth 5
$inventoryJson = $inventoryJson.Replace("`r`n", "`n")
$inventoryBytes = $utf8.GetBytes($inventoryJson + "`n")
$expected = [ordered]@{}
foreach ($name in $bytes.Keys) { $expected[$name] = $bytes[$name] }
$expected['inventory.json'] = $inventoryBytes

if ($Mode -eq 'Create') {
    if (Test-Path -LiteralPath $outputFull) { throw 'OFFLINE_STAGE_OUTPUT_ALREADY_EXISTS' }
    $null = [IO.Directory]::CreateDirectory($outputFull)
}
Assert-NoLink $outputFull
if (-not (Test-Path -LiteralPath $outputFull -PathType Container)) {
    throw 'OFFLINE_STAGE_OUTPUT_NOT_DIRECTORY'
}
$items = @(Get-ChildItem -LiteralPath $outputFull -Force)
if ($Mode -eq 'Create' -and $items.Count -ne 0) { throw 'OFFLINE_STAGE_OUTPUT_ALREADY_EXISTS' }
if ($Mode -eq 'Create') {
    foreach ($name in $expected.Keys) {
        $path = Join-Path $outputFull $name
        $stream = [IO.File]::Open($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try { $stream.Write($expected[$name], 0, $expected[$name].Length) }
        finally { $stream.Dispose() }
    }
}
$items = @(Get-ChildItem -LiteralPath $outputFull -Force)
if ($items.Count -ne $expected.Count) { throw 'OFFLINE_STAGE_INVENTORY_MISMATCH' }
foreach ($item in $items) {
    Assert-NoLink $item.FullName
    if ($item.PSIsContainer -or $item.Name -cnotin $expected.Keys -or
        (Get-Sha256 ([IO.File]::ReadAllBytes($item.FullName))) -cne
            (Get-Sha256 $expected[$item.Name])) {
        throw 'OFFLINE_STAGE_CONTENT_OR_INVENTORY_MISMATCH'
    }
}
[pscustomobject]@{
    Result = 'OFFLINE_PROTOTYPE_VERIFIED_NOT_IMPORTABLE'
    SourceHead = $expectedHead
    ResourceCount = $bytes.Count
    InventorySha256 = Get-Sha256 $inventoryBytes
}
