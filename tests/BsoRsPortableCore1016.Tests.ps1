#requires -Version 7.4
param([string]$QualifiedPackagePath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
$build = Join-Path $root 'scripts\Build-BsoRsPortableSolution.ps1'
$prefix = Join-Path ([IO.Path]::GetTempPath()) "bso-portable-test-$([Guid]::NewGuid().ToString('N'))"
$output = "$prefix.zip"
$unqualified = "$prefix.nupkg"
$passed = 0
function Assert-Test([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}
try {
    [xml]$xml = Get-Content -LiteralPath (Join-Path $root 'solutions\Other\Solution.xml') -Raw
    $roots = @($xml.SelectNodes('//*[local-name()="RootComponent"]'))
    $counts = @{}
    foreach ($group in $roots | Group-Object { $_.GetAttribute('type') }) { $counts[$group.Name] = $group.Count }
    Assert-Test ($roots.Count -eq 24 -and $counts['1'] -eq 10 -and $counts['9'] -eq 2 -and
        $counts['20'] -eq 2 -and $counts['61'] -eq 7 -and $counts['62'] -eq 1 -and
        $counts['80'] -eq 1 -and $counts['300'] -eq 1) 'Current root inventory matches its component classes'
    foreach ($name in @('os_atsugground1availability_4d2f7', 'os_/bso/recruitment-dashboard.html',
        'os_/bso/recruitment-dashboard.js')) {
        Assert-Test (@($roots | Where-Object { $_.GetAttribute('schemaName') -ceq $name }).Count -eq 1) `
            "Current inventory includes $name"
    }
    [IO.File]::WriteAllText($unqualified, 'synthetic unqualified package')
    $failure = $null
    try { & $build -OutputPath $output -CandidateCorePackagePath $unqualified | Out-Null }
    catch { $failure = $_.Exception.Message }
    Assert-Test ($failure -ceq 'Accepted unsigned package artifact hash does not match the approved local pin.' -and
        -not (Test-Path -LiteralPath $output)) 'Reject unqualified package before producing output'
    if (-not [string]::IsNullOrWhiteSpace($QualifiedPackagePath)) {
        $failure = $null
        try { & $build -OutputPath $output -CandidateCorePackagePath $QualifiedPackagePath | Out-Null }
        catch { $failure = $_.Exception.Message }
        Assert-Test ($failure -like 'CANVAS_APP_SOURCE_MISSING:*' -and -not (Test-Path -LiteralPath $output)) `
            'Fail closed on the missing declared Canvas App source'
    }
    "BsoRsPortableCore1016.Tests.ps1: $passed assertions passed."
} finally {
    foreach ($path in @($unqualified, $output)) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
}
