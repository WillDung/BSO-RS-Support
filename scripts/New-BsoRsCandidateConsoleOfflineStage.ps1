#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Create', 'Verify')][string]$Mode,
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$source = Join-Path $root 'solutions/CandidateConsole/WebResources/os_/bso'
$output = [IO.Path]::GetFullPath($OutputDirectory, $root)
$relative = [IO.Path]::GetRelativePath($root, $output)
$separator = [IO.Path]::DirectorySeparatorChar
if (($relative -cne '..' -and -not $relative.StartsWith("..$separator", [StringComparison]::Ordinal) -and
        -not [IO.Path]::IsPathRooted($relative)) -or
    [IO.Path]::GetFileName($output) -cnotmatch '^ux-c05-staging-[A-Za-z0-9-]+$' -or
    $output.StartsWith('\\', [StringComparison]::Ordinal)) {
    throw 'OFFLINE_STAGE_OUTPUT_MUST_BE_OUTSIDE_REPOSITORY'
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
function Get-Hash([byte[]]$Bytes) {
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

Assert-NoLink $source
Assert-NoLink $root
Assert-NoLink ([IO.Path]::GetDirectoryName($output))
$names = @(
    'candidate-console-availability.js',
    'candidate-console-environment.js',
    'candidate-console-policy.js',
    'candidate-console.css',
    'candidate-console.html',
    'candidate-console.js'
)
$bytes = [ordered]@{}
foreach ($name in $names) {
    $path = Join-Path $source $name
    Assert-NoLink $path
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'OFFLINE_STAGE_SOURCE_NOT_FILE' }
    $bytes[$name] = [IO.File]::ReadAllBytes($path)
}
if ((Get-Hash $bytes['candidate-console-environment.js']) -cne
    'bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab') {
    throw 'OFFLINE_STAGE_UNCONFIGURED_TEMPLATE_MISMATCH'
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
foreach ($name in @('candidate-console-environment.js', 'candidate-console-policy.js',
        'candidate-console.css', 'candidate-console.js')) {
    $literal = [regex]::Escape($name)
    $matches = [regex]::Matches($html, $literal)
    $pattern = if ($name -ceq 'candidate-console.css') {
        "<link rel=`"stylesheet`" href=`"$literal\?v=([0-9a-f]{12})`">"
    } else {
        "<script defer src=`"$literal\?v=([0-9a-f]{12})`">"
    }
    $reference = [regex]::Match($html, $pattern)
    if ($matches.Count -ne 1 -or [regex]::Matches($html, $pattern).Count -ne 1) {
        throw 'OFFLINE_STAGE_CACHE_REFERENCE_INVALID'
    }
    $token = (Get-Hash $bytes[$name]).Substring(0, 12)
    if ($reference.Groups[1].Value -cne $token) {
        throw 'OFFLINE_STAGE_CACHE_HASH_MISMATCH'
    }
}
$inventory = [ordered]@{
    classification = 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE'
    resources = @($names | ForEach-Object {
        [ordered]@{ path = $_; sha256 = (Get-Hash $bytes[$_]) }
    })
}
$inventoryBytes = $utf8.GetBytes((ConvertTo-Json -InputObject $inventory -Depth 5) + "`n")
$expected = [ordered]@{}
foreach ($name in $names) { $expected[$name] = $bytes[$name] }
$expected['inventory.json'] = $inventoryBytes

if ($Mode -eq 'Create') {
    if (Test-Path -LiteralPath $output) { throw 'OFFLINE_STAGE_OUTPUT_ALREADY_EXISTS' }
    New-Item -ItemType Directory -Path $output -ErrorAction Stop | Out-Null
    Assert-NoLink $output
    foreach ($name in $expected.Keys) {
        $path = Join-Path $output $name
        $stream = [IO.File]::Open($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try { $stream.Write($expected[$name], 0, $expected[$name].Length) }
        finally { $stream.Dispose() }
    }
}

Assert-NoLink $output
if (-not (Test-Path -LiteralPath $output -PathType Container)) { throw 'OFFLINE_STAGE_OUTPUT_NOT_DIRECTORY' }
$items = @(Get-ChildItem -LiteralPath $output -Force)
if ($items.Count -ne $expected.Count) { throw 'OFFLINE_STAGE_INVENTORY_MISMATCH' }
foreach ($item in $items) {
    Assert-NoLink $item.FullName
    if ($item.PSIsContainer -or $item.Name -cnotin $expected.Keys) {
        throw 'OFFLINE_STAGE_INVENTORY_MISMATCH'
    }
    if ((Get-Hash ([IO.File]::ReadAllBytes($item.FullName))) -cne (Get-Hash $expected[$item.Name])) {
        throw 'OFFLINE_STAGE_CONTENT_MISMATCH'
    }
}
[pscustomobject]@{ Result = 'OFFLINE_PROTOTYPE_VERIFIED_NOT_IMPORTABLE'; ResourceCount = $names.Count }
