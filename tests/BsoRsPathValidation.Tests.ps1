#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SourceRoot,
    [Parameter(Mandatory)][string]$StageGeneratorPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Import-Module (Join-Path $root 'scripts\BsoRsPathValidation.psm1') -Force
$passed = 0

function Assert-Test {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

function Assert-GeneratorFailure {
    param(
        [Parameter(Mandatory)][string]$Expected,
        [Parameter(Mandatory)][string]$OutputPath,
        [string]$Source = $SourceRoot
    )
    $message = $null
    try {
        & $StageGeneratorPath -Mode Create -SourceRoot $Source -OutputDirectory $OutputPath |
            Out-Null
    } catch {
        $message = $_.Exception.Message
    }
    Assert-Test -Condition ($null -ne $message -and $message.Contains($Expected)) `
        -Name "Reject unsafe source/output path: $Expected"
}

$windowsA = ConvertTo-BsoRsCanonicalPath -Path 'C:\Build Agent\BSO Repo\' -PathStyle Windows
$windowsB = ConvertTo-BsoRsCanonicalPath -Path 'c:/build agent/bso repo' -PathStyle Windows
Assert-Test ($windowsA -ceq 'C:\Build Agent\BSO Repo' -and
    (Test-BsoRsCanonicalPathEqual -FirstPath $windowsA -SecondPath $windowsB -PathStyle Windows)) `
    'Normalize Windows separators, trailing slash, drive casing, path casing, and spaces'
Assert-Test ((ConvertTo-BsoRsCanonicalPath -Path 'C:\' -PathStyle Windows) -ceq 'C:\' -and
    (Test-BsoRsCanonicalPathEqual -FirstPath 'C:\' -SecondPath 'c:/' -PathStyle Windows)) `
    'Preserve and compare a Windows drive root'
Assert-Test (Test-BsoRsCanonicalPathEqual `
    -FirstPath '\\BuildServer\Build Share\repo\' `
    -SecondPath '//buildserver/build share/repo' `
    -PathStyle Windows) 'Normalize Windows UNC paths and case'
Assert-Test (Test-BsoRsPathWithinDirectory `
    -Path 'C:\Build Agent\BSO Repo\stage\child' `
    -Directory 'c:/build agent/bso repo/' -PathStyle Windows) `
    'Recognize Windows descendants across path case and separator forms'
Assert-Test (-not (Test-BsoRsPathWithinDirectory `
    -Path 'C:\Build Agent\BSO Repo-sibling\stage' `
    -Directory 'C:\Build Agent\BSO Repo' -PathStyle Windows)) `
    'Reject Windows sibling-prefix paths'
Assert-Test (-not (Test-BsoRsPathWithinDirectory `
    -Path 'C:\Build Agent\BSO Repo\..\outside' `
    -Directory 'C:\Build Agent\BSO Repo' -PathStyle Windows)) `
    'Resolve Windows parent traversal before containment comparison'
Assert-Test ((ConvertTo-BsoRsCanonicalPath `
    -Path 'C:\Build Agent\BSO Repo\..\outside\' -PathStyle Windows) -ceq
    'C:\Build Agent\outside') 'Normalize Windows traversal and trailing separators'
Assert-Test ((ConvertTo-BsoRsCanonicalPath -Path '/' -PathStyle Unix) -ceq '/' -and
    -not (Test-BsoRsCanonicalPathEqual `
        -FirstPath '/tmp/Repo' -SecondPath '/tmp/repo' -PathStyle Unix)) `
    'Preserve Unix root and case-sensitive path equality'

$temp = Join-Path ([IO.Path]::GetTempPath()) "bso-rs path validation $([guid]::NewGuid().ToString('N'))"
$repository = Join-Path $temp 'repo with spaces'
$sibling = Join-Path $temp 'repo with spaces-sibling'
$external = Join-Path $temp 'external evidence'
$stage = Join-Path $external 'ux-c05-staging-path-test'
$null = [IO.Directory]::CreateDirectory($repository)
$null = [IO.Directory]::CreateDirectory($sibling)
$null = [IO.Directory]::CreateDirectory($external)
try {
    Assert-Test (Test-BsoRsPathWithinDirectory `
        -Path (Join-Path $repository 'nested\..\stage') -Directory $repository) `
        'Resolve actual parent traversal before repository containment'
    Assert-Test (-not (Test-BsoRsPathWithinDirectory `
        -Path $sibling -Directory $repository)) `
        'Reject actual sibling-prefix path'

    $create = & $StageGeneratorPath -Mode Create -SourceRoot $SourceRoot -OutputDirectory $stage
    $verify = & $StageGeneratorPath -Mode Verify -SourceRoot $SourceRoot -OutputDirectory $stage
    Assert-Test ($create.Result -ceq 'OFFLINE_PROTOTYPE_VERIFIED_NOT_IMPORTABLE' -and
        $verify.InventorySha256 -ceq '91bc07651fd6800c6c4826fe974c4ae501b88bff01466be8b8b6f12e0a37cd59') `
        'Run portable generator Create and Verify against the exact pinned source'
    Assert-Test ((Get-ChildItem -LiteralPath $stage -File).Count -eq 7) `
        'Stage exactly six pinned resources and inventory'
    Assert-GeneratorFailure -Expected 'OFFLINE_STAGE_OUTPUT_MUST_BE_OUTSIDE_REPOSITORY' `
        -OutputPath (Join-Path $SourceRoot 'ux-c05-staging-path-test')

    $linkedSource = Join-Path $temp 'source link'
    $linkedParent = Join-Path $temp 'linked stage parent'
    try {
        [void][IO.Directory]::CreateSymbolicLink($linkedSource, [IO.Path]::GetFullPath($SourceRoot))
        [void][IO.Directory]::CreateSymbolicLink($linkedParent, $external)
        Assert-GeneratorFailure -Expected 'OFFLINE_STAGE_SYMLINK_REJECTED' `
            -OutputPath (Join-Path $external 'ux-c05-staging-linked-source') -Source $linkedSource
        Assert-GeneratorFailure -Expected 'OFFLINE_STAGE_SYMLINK_REJECTED' `
            -OutputPath (Join-Path $linkedParent 'ux-c05-staging-linked-output')
        $script:passed += 2
    } catch [UnauthorizedAccessException] {
        if (-not $IsWindows) { throw }
        Write-Output 'Windows symlink checks skipped: this runner lacks symlink privileges.'
    } catch [PlatformNotSupportedException] {
        if (-not $IsWindows) { throw }
        Write-Output 'Windows symlink checks skipped: this runner does not support symlinks.'
    }
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}

Write-Output "BsoRs path validation checks passed: $passed"
