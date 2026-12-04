#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputPath,
    [string]$InputManifestPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$testScriptPath = Join-Path $PSScriptRoot 'Test-BsoRsBookingRuntimeCandidate.ps1'
$outputFullPath = [IO.Path]::GetFullPath($OutputPath)
$repositoryPrefix = $repositoryRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) +
    [IO.Path]::DirectorySeparatorChar

if ($outputFullPath.StartsWith($repositoryPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Build output must be outside the repository.'
}
if ([IO.Path]::GetExtension($outputFullPath) -cne '.zip') {
    throw 'OutputPath must end with .zip for the non-importable source-candidate bundle.'
}
if (Test-Path -LiteralPath $outputFullPath) {
    throw 'Build output already exists; choose a new path.'
}
$outputParent = Split-Path -Parent $outputFullPath
if (-not (Test-Path -LiteralPath $outputParent -PathType Container)) {
    throw 'Build output parent directory must already exist.'
}
function Test-NoReparsePointPath {
    param([Parameter(Mandatory)][string]$Path)
    $current = [IO.Path]::GetFullPath($Path)
    while (-not [string]::IsNullOrWhiteSpace($current)) {
        if ((Test-Path -LiteralPath $current) -and
            (Get-Item -LiteralPath $current -Force).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
            return $false
        }
        $parent = Split-Path -Parent $current
        if ([string]::Equals($current, $parent, [StringComparison]::OrdinalIgnoreCase)) { break }
        $current = $parent
    }
    return $true
}
if (-not (Test-NoReparsePointPath -Path $outputParent)) {
    throw 'Build output parent must not traverse a reparse point.'
}
$pwshPath = (Get-Command pwsh -ErrorAction Stop).Source
$startInfo = [Diagnostics.ProcessStartInfo]::new($pwshPath)
$startInfo.UseShellExecute = $false
$startInfo.RedirectStandardOutput = $true
$startInfo.RedirectStandardError = $true
$arguments = @('-NoLogo', '-NoProfile', '-File', $testScriptPath)
if (-not [string]::IsNullOrWhiteSpace($InputManifestPath)) {
    if (-not (Test-Path -LiteralPath $InputManifestPath -PathType Leaf)) {
        throw 'The external input handoff file does not exist.'
    }
    $arguments += @('-InputManifestPath', [IO.Path]::GetFullPath($InputManifestPath))
}
foreach ($argument in $arguments) {
    $null = $startInfo.ArgumentList.Add($argument)
}
$validator = [Diagnostics.Process]::Start($startInfo)
$validatorOutput = $validator.StandardOutput.ReadToEnd()
$validatorError = $validator.StandardError.ReadToEnd()
$validator.WaitForExit()
if ($validator.ExitCode -ne 0) {
    $reason = 'Candidate validation failed.'
    try {
        $validationResult = $validatorOutput | ConvertFrom-Json
        $reason = 'Candidate validation blocked: ' +
            (($validationResult.blockers | ForEach-Object { $_.code } | Sort-Object -Unique) -join ', ')
    } catch {
        if (-not [string]::IsNullOrWhiteSpace($validatorError)) {
            $reason = 'Candidate validation failed; see validator output.'
        }
    }
    throw $reason
}

$handoff = Get-Content -LiteralPath $InputManifestPath -Raw | ConvertFrom-Json -AsHashtable
$inputRoot = [IO.Path]::GetFullPath([string]$handoff.inputRoot)
if ($outputFullPath.StartsWith($inputRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) +
    [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Build output must not be inside the external input root.'
}

$outputCreated = $false
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) "bso-runtime-e-$([Guid]::NewGuid().ToString('N'))"

function Get-Sha256 {
    param([Parameter(Mandatory)][string]$Path)
    $stream = [IO.File]::OpenRead($Path)
    try {
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)).ToLowerInvariant()
    } finally { $stream.Dispose() }
}

function Add-ZipBytesEntry {
    param(
        [Parameter(Mandatory)][IO.Compression.ZipArchive]$Archive,
        [Parameter(Mandatory)][string]$EntryName,
        [Parameter(Mandatory)][byte[]]$Bytes
    )
    $entry = $Archive.CreateEntry($EntryName, [IO.Compression.CompressionLevel]::Optimal)
    $entry.LastWriteTime = [DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
    $entry.ExternalAttributes = 0
    $stream = $entry.Open()
    try { $stream.Write($Bytes, 0, $Bytes.Length) } finally { $stream.Dispose() }
}

function Add-ZipFileEntry {
    param(
        [Parameter(Mandatory)][IO.Compression.ZipArchive]$Archive,
        [Parameter(Mandatory)][string]$EntryName,
        [Parameter(Mandatory)][string]$Path
    )
    $entry = $Archive.CreateEntry($EntryName, [IO.Compression.CompressionLevel]::Optimal)
    $entry.LastWriteTime = [DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
    $entry.ExternalAttributes = 0
    $source = [IO.File]::OpenRead($Path)
    $destination = $entry.Open()
    try { $source.CopyTo($destination) } finally {
        $destination.Dispose()
        $source.Dispose()
    }
}

try {
    $stagingRoot = Join-Path $temporaryRoot 'staging'
    $null = New-Item -ItemType Directory -Path $stagingRoot -Force
    if (-not (Test-NoReparsePointPath -Path $stagingRoot)) {
        throw 'Temporary staging must not traverse a reparse point.'
    }
    $payloads = [Collections.Generic.List[object]]::new()
    [long]$totalBytes = 0
    foreach ($item in @($handoff.items | Sort-Object id)) {
        $sourcePath = [IO.Path]::GetFullPath((Join-Path $inputRoot ([string]$item.path)))
        $sourceLength = (Get-Item -LiteralPath $sourcePath).Length
        if ($sourceLength -gt 100MB) {
            throw "Input exceeds the 100 MiB source-bundle limit: $($item.id)"
        }
        $totalBytes += $sourceLength
        if ($totalBytes -gt 500MB) {
            throw 'Inputs exceed the 500 MiB source-bundle limit.'
        }
        $extension = [IO.Path]::GetExtension([string]$item.path)
        if ($extension -notmatch '^\.[A-Za-z0-9]{1,10}$') {
            $extension = '.bin'
        }
        $entryName = "inputs/$($item.id)/payload$($extension.ToLowerInvariant())"
        $stagedPath = Join-Path $stagingRoot "$($item.id)$($extension.ToLowerInvariant())"
        $inputStream = [IO.File]::OpenRead($sourcePath)
        $stagedStream = [IO.File]::Open($stagedPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try { $inputStream.CopyTo($stagedStream) } finally {
            $stagedStream.Dispose()
            $inputStream.Dispose()
        }
        $stagedHash = Get-Sha256 -Path $stagedPath
        if ($stagedHash -cne [string]$item.sha256) {
            throw "Input changed after validation; candidate was not packaged: $($item.id)"
        }
        $payloads.Add([ordered]@{
            entry = $entryName
            sha256 = $stagedHash
            path = $stagedPath
        })
    }

    $bundleManifest = [ordered]@{
        format = 'BSO-RS non-importable source-candidate bundle'
        manifestVersion = 1
        sourceProvenance = [ordered]@{
            pr48Commit = '3052cabcb032c3231e811e3e1fa083ebabd394e0'
            pr46Commit = 'bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8'
        }
        inputs = @($payloads | ForEach-Object {
            [ordered]@{ entry = $_.entry; sha256 = $_.sha256 }
        })
        sourceBundleBuilt = $true
        dataverseSolutionExportBuilt = $false
        managedPackageBuilt = $false
        deploymentEligible = $false
        productionBookingEnabled = $false
        isOperational = $false
        manualScheduling = 'UNCHANGED'
    }
    $manifestBytes = [Text.UTF8Encoding]::new($false).GetBytes(
        ($bundleManifest | ConvertTo-Json -Depth 8 -Compress)
    )

    Add-Type -AssemblyName System.IO.Compression
    $fileStream = [IO.File]::Open($outputFullPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $outputCreated = $true
    try {
        $archive = [IO.Compression.ZipArchive]::new($fileStream, [IO.Compression.ZipArchiveMode]::Create, $false)
        try {
            Add-ZipBytesEntry -Archive $archive -EntryName 'candidate-bundle.json' -Bytes $manifestBytes
            foreach ($payload in $payloads) {
                Add-ZipFileEntry -Archive $archive -EntryName $payload.entry -Path $payload.path
            }
        } finally { $archive.Dispose() }
    } finally { $fileStream.Dispose() }
    [pscustomobject]@{
        result = 'NON_IMPORTABLE_SOURCE_CANDIDATE_BUNDLE_BUILT'
        outputPath = $outputFullPath
        sha256 = (Get-Sha256 -Path $outputFullPath)
        inputCount = $payloads.Count
        dataverseSolutionExportBuilt = $false
        managedPackageBuilt = $false
        deploymentEligible = $false
        productionBookingEnabled = $false
        isOperational = $false
        manualScheduling = 'UNCHANGED'
    } | ConvertTo-Json -Depth 5 -Compress
} catch {
    if ($outputCreated -and (Test-Path -LiteralPath $outputFullPath)) {
        Remove-Item -LiteralPath $outputFullPath -Force
    }
    throw
} finally {
    if (Test-Path -LiteralPath $temporaryRoot -PathType Container) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
