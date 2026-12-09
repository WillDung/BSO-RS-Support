[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $RecoveredSource,
    [Parameter(Mandatory)] [string] $OutputMsapp,
    [string] $PacPath = (Join-Path $HOME '.dotnet\tools\pac.exe')
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path.TrimEnd('\')
$recovered = (Resolve-Path -LiteralPath $RecoveredSource).Path.TrimEnd('\')
$output = [IO.Path]::GetFullPath($OutputMsapp)
$parent = (Resolve-Path -LiteralPath (Split-Path -Parent $output)).Path.TrimEnd('\')
$ancestor = [IO.DirectoryInfo]::new($parent)
while ($null -ne $ancestor) {
    if (Test-Path -LiteralPath (Join-Path $ancestor.FullName '.git')) {
        throw 'Generated Canvas containers must remain outside all Git worktrees.'
    }
    $ancestor = $ancestor.Parent
}

function Test-Within([string] $Path, [string] $Directory) {
    return $Path.Equals($Directory, [StringComparison]::OrdinalIgnoreCase) -or
        $Path.StartsWith($Directory + '\', [StringComparison]::OrdinalIgnoreCase)
}

if ((Test-Within $parent $repo) -or (Test-Within $parent $recovered) -or
    (Test-Within $recovered $repo)) {
    throw 'Output staging and recovered metadata must be outside the repository and recovered source.'
}
if ([IO.Path]::GetExtension($output) -ne '.msapp' -or (Test-Path -LiteralPath $output)) {
    throw 'Output must be a new .msapp file; existing files are not overwritten.'
}
if (-not (Test-Path -LiteralPath $PacPath -PathType Leaf)) { throw 'PAC executable not found.' }
if (-not (Test-Path -LiteralPath (Join-Path $recovered 'Src') -PathType Container)) {
    throw 'Recovered SourceCode metadata must contain Src.'
}

$stage = Join-Path $parent ('scheduling-pack-' + [guid]::NewGuid().ToString('N'))
$stageCreated = $false
try {
    New-Item -ItemType Directory -Path $stage | Out-Null
    $stageCreated = $true
    $overlay = Join-Path $stage 'overlay'
    $readback = Join-Path $stage 'readback'
    $candidate = Join-Path $stage 'candidate.msapp'
    Copy-Item -LiteralPath $recovered -Destination $overlay -Recurse
    $source = Join-Path $repo 'solutions\CandidateConsole\CustomPageSource\Src'
    $files = @('App.pa.yaml', 'Screen1.pa.yaml', '_EditorState.pa.yaml')
    foreach ($file in $files) {
        Copy-Item -LiteralPath (Join-Path $source $file) -Destination (Join-Path $overlay "Src\$file") -Force
    }
    & $PacPath canvas pack --sources $overlay --msapp $candidate --layout SourceCode
    if ($LASTEXITCODE -ne 0) { throw 'PAC canvas pack failed.' }
    & $PacPath canvas unpack --msapp $candidate --sources $readback --layout SourceCode
    if ($LASTEXITCODE -ne 0) { throw 'PAC canvas unpack failed.' }
    foreach ($file in $files) {
        $originalHash = (Get-FileHash -LiteralPath (Join-Path $source $file) -Algorithm SHA256).Hash
        $readbackHash = (Get-FileHash -LiteralPath (Join-Path $readback "Src\$file") -Algorithm SHA256).Hash
        if ($originalHash -ne $readbackHash) { throw "Source readback mismatch: $file" }
        Write-Output "$file SHA256 $originalHash"
    }
    Move-Item -LiteralPath $candidate -Destination $output
    Write-Output "Local candidate: $output"
    Write-Output 'Source readback is not Studio compilation, deployment, or runtime acceptance.'
}
finally {
    if ($stageCreated -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
