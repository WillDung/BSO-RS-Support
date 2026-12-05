[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$EvidenceDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
$sdk = '8.0.428'
$evidence = [IO.Path]::GetFullPath($EvidenceDirectory)
$rootPrefix = [IO.Path]::GetFullPath($root).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
if ($evidence -eq $rootPrefix.TrimEnd('\', '/') -or
    $evidence.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'EvidenceDirectory must be outside the repository.'
}
if ((Test-Path -LiteralPath $evidence) -and
    @(Get-ChildItem -LiteralPath $evidence -Force).Count -ne 0) {
    throw 'EvidenceDirectory must be new or empty; do not overwrite prior evidence.'
}
$null = New-Item -ItemType Directory -Path $evidence -Force
$worktree = Join-Path ([IO.Path]::GetTempPath()) ('bso-booking-sdk-' + [Guid]::NewGuid().ToString('N'))
$addedWorktree = $false
$result = [ordered]@{
    combinedSourceSha = $null
    mainBasisSha = '58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba'
    pr36DependencySha = '02d14878582b0cc04e3703a5e5573a5681848fc0'
    lifecyclePlanSha = 'd3d6af69f5e36fb326487966b42adbaae8118d13'
    runnerSha = $null
    runnerScriptSha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $PSCommandPath).Hash
    actualBaselineSha = $null
    overlay = 'Runner-only global.json and exact NuGet locks; all executable source comes from combinedSourceSha'
    sdk = $sdk
    restoreRuntimeIdentifiers = 'win7-x86'
    startedUtc = [DateTime]::UtcNow.ToString('o')
    status = 'NOT EXECUTED'
    phases = [ordered]@{}
    booking = [ordered]@{ status = 'NOT EXECUTED'; exitCode = $null; assertions = $null }
    fullHarness = [ordered]@{ status = 'NOT EXECUTED'; exitCode = $null; assertions = $null }
}

function Invoke-Logged([string]$Name, [string]$File, [string[]]$Arguments) {
    "$File $($Arguments -join ' ')" | Set-Content -LiteralPath (Join-Path $evidence "$Name.command.txt")
    & $File @Arguments 2>&1 | Tee-Object -FilePath (Join-Path $evidence "$Name.log") | Out-Host
    $code = $LASTEXITCODE
    $code | Set-Content -LiteralPath (Join-Path $evidence "$Name.exitcode.txt")
    $result.phases[$Name] = $code
    return $code
}

function Invoke-Harness([string]$Name, [string[]]$Arguments, [string]$SummaryPattern) {
    $code = Invoke-Logged $Name $script:executable $Arguments
    $text = Get-Content -LiteralPath (Join-Path $evidence "$Name.log") -Raw
    $summary = [regex]::Matches($text, $SummaryPattern, [Text.RegularExpressions.RegexOptions]::Multiline)
    $count = $null
    if ($summary.Count -eq 1) { $count = [int]$summary[0].Groups[1].Value }
    return [ordered]@{
        status = $(if ($code -eq 0 -and $null -ne $count -and $count -gt 0) { 'PASS' } else { 'FAIL' })
        exitCode = $code
        assertions = $count
    }
}

$exitCode = 1
try {
    $result.runnerSha = (& git -C $root rev-parse HEAD)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot identify runner checkout.' }
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'Windows with .NET Framework 4.8 is required. No harness was executed.'
    }
    $checkoutState = (& git -C $root status --porcelain)
    if ($LASTEXITCODE -ne 0 -or $checkoutState) {
        throw 'Combined source must be committed with a clean checkout before execution.'
    }
    $result.combinedSourceSha = $result.runnerSha
    $release = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release
    $result['frameworkRelease'] = $release
    if ($release -lt 528040) { throw '.NET Framework 4.8 or later is required.' }
    $result['imageVersion'] = $env:ImageVersion
    $result['powerShellVersion'] = $PSVersionTable.PSVersion.ToString()
    if ((Invoke-Logged 'worktree-add' 'git' @('-C', $root, 'worktree', 'add', '--detach', $worktree, $result.combinedSourceSha)) -ne 0) {
        throw 'Combined source commit is unavailable in the local repository.'
    }
    $addedWorktree = $true
    $result.actualSourceSha = (& git -C $worktree rev-parse HEAD)
    if ($LASTEXITCODE -ne 0 -or $result.actualSourceSha -ne $result.combinedSourceSha) {
        throw 'Execution worktree is not the exact combined source commit.'
    }
    $locks = Join-Path $root 'tests/AvailabilityQuerySdk/offline-locks'
    Copy-Item -LiteralPath (Join-Path $locks 'AvailabilityQuery.packages.lock.json') `
        -Destination (Join-Path $worktree 'solutions/AvailabilityQuery/packages.lock.json')
    Copy-Item -LiteralPath (Join-Path $locks 'AvailabilityQuerySdk.Tests.packages.lock.json') `
        -Destination (Join-Path $worktree 'tests/AvailabilityQuerySdk/packages.lock.json')
    '{"sdk":{"version":"8.0.428","rollForward":"disable","allowPrerelease":false}}' |
        Set-Content -LiteralPath (Join-Path $worktree 'global.json')
    Push-Location $worktree
    try {
        $actualSdk = (& dotnet --version)
        if ($LASTEXITCODE -ne 0 -or $actualSdk -ne $sdk) { throw 'Exact SDK 8.0.428 is required; roll-forward is disabled.' }
        if ((Invoke-Logged 'toolchain' 'dotnet' @('--info')) -ne 0) { throw 'Toolchain inspection failed.' }
        $project = Join-Path $worktree 'tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj'
        # Match Windows Framework EXE restore inference without forcing an x86 binary.
        $runtimeGraph = '-p:RuntimeIdentifiers=win7-x86'
        if ((Invoke-Logged 'restore' 'dotnet' @('restore', $project, '--locked-mode', $runtimeGraph,
                    '--source', 'https://api.nuget.org/v3/index.json', '--packages', (Join-Path $worktree '.packages'))) -ne 0) {
            throw 'Exact dependency restore failed; harness not executed.'
        }
        if ((Invoke-Logged 'build' 'dotnet' @('build', $project, '-c', 'Release', '--no-restore', $runtimeGraph)) -ne 0) {
            throw 'Build failed; harness not executed.'
        }
        if ((Invoke-Logged 'source-integrity' 'git' @('diff', '--exit-code', 'HEAD', '--')) -ne 0) {
            throw 'Tracked combined source changed during preparation; refusing execution.'
        }
        $script:executable = Join-Path $worktree 'tests/AvailabilityQuerySdk/bin/Release/net48/AvailabilityQuerySdk.Tests.exe'
        Get-FileHash -Algorithm SHA256 -LiteralPath $script:executable |
            Select-Object Algorithm, Hash | ConvertTo-Json |
            Set-Content -LiteralPath (Join-Path $evidence 'harness.sha256.json')
        # Execute the Framework EXE directly, never dotnet run on Linux/Mono.
        $result.status = 'FAIL'
        $result.booking = Invoke-Harness 'booking' @('--booking') '^Calendar booking checks passed: (\d+)\r?$'
        $result.fullHarness = Invoke-Harness 'full-harness' @() '^Availability Query SDK checks passed: (\d+)\r?$'
        $result.status = 'FAIL'
        if ($result.booking.status -eq 'PASS' -and $result.fullHarness.status -eq 'PASS') {
            $result.status = 'PASS'
            $exitCode = 0
        }
    }
    finally { Pop-Location }
}
catch {
    $result['error'] = $_.Exception.Message
    $_.Exception.Message | Tee-Object -FilePath (Join-Path $evidence 'runner-error.log') | Out-Host
}
finally {
    if ($addedWorktree) {
        if ((Invoke-Logged 'worktree-remove' 'git' @('-C', $root, 'worktree', 'remove', '--force', $worktree)) -ne 0) {
            $result['cleanupError'] = 'Temporary worktree removal failed.'
            if ($result.status -eq 'PASS') { $result.status = 'FAIL' }
            $exitCode = 1
        }
    }
    Copy-Item -LiteralPath (Join-Path $root 'tests/AvailabilityQuerySdk/offline-locks') -Destination $evidence -Recurse
    $result['finishedUtc'] = [DateTime]::UtcNow.ToString('o')
    $result['runnerExitCode'] = $exitCode
    $result | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $evidence 'result.json')
}
exit $exitCode
