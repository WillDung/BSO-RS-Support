#requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$fixture = Join-Path $root "ux-c05-test-$([Guid]::NewGuid().ToString('N'))"
$fixtureRepo = Join-Path $fixture 'repository'
$fixtureScripts = Join-Path $fixtureRepo 'scripts'
$fixtureSource = Join-Path $fixtureRepo 'solutions/CandidateConsole/WebResources/os_/bso'
$script = Join-Path $fixtureScripts 'New-BsoRsCandidateConsoleOfflineStage.ps1'
$names = @(
    'candidate-console-availability.js', 'candidate-console-environment.js',
    'candidate-console-policy.js', 'candidate-console.css', 'candidate-console.html', 'candidate-console.js'
)
$count = 0
function Assert-Test([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:count++
}
function Assert-Rejected([scriptblock]$Action, [string]$Name) {
    $rejected = $false
    try { & $Action | Out-Null } catch { $rejected = $true }
    Assert-Test $rejected $Name
}
try {
    New-Item -ItemType Directory -Path $fixtureScripts, $fixtureSource -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $root 'scripts/New-BsoRsCandidateConsoleOfflineStage.ps1') -Destination $script
    foreach ($name in $names) {
        Copy-Item -LiteralPath (Join-Path $root "solutions/CandidateConsole/WebResources/os_/bso/$name") -Destination $fixtureSource
    }
    # Other work may change the real Console concurrently; keep this fixture internally consistent.
    $fixtureHtml = Join-Path $fixtureSource 'candidate-console.html'
    $fixtureHtmlText = [IO.File]::ReadAllText($fixtureHtml)
    foreach ($resource in @('candidate-console-environment.js', 'candidate-console-policy.js',
            'candidate-console.css', 'candidate-console.js')) {
        $token = (Get-FileHash -LiteralPath (Join-Path $fixtureSource $resource)).Hash.ToLowerInvariant().Substring(0, 12)
        $pattern = [regex]::Escape($resource) + '\?v=[0-9a-f]{12}(?=")'
        if ([regex]::Matches($fixtureHtmlText, $pattern).Count -ne 1) { throw 'Fixture cache reference invalid' }
        $fixtureHtmlText = [regex]::Replace($fixtureHtmlText, $pattern, "$resource`?v=$token")
    }
    [IO.File]::WriteAllText($fixtureHtml, $fixtureHtmlText, [Text.UTF8Encoding]::new($false))
    $one = Join-Path $fixture 'ux-c05-staging-one'
    $two = Join-Path $fixture 'ux-c05-staging-two'
    & $script -Mode Create -OutputDirectory $one | Out-Null
    & $script -Mode create -OutputDirectory $two | Out-Null
    & $script -Mode verify -OutputDirectory $one | Out-Null
    Assert-Test (Test-Path -LiteralPath (Join-Path $two 'inventory.json')) 'Lowercase create creates output'
    $inventory = Get-Content -LiteralPath (Join-Path $one 'inventory.json') -Raw | ConvertFrom-Json
    Assert-Test ($inventory.classification -ceq 'OFFLINE_PROTOTYPE_NOT_IMPORTABLE' -and
        $inventory.resources.Count -eq 6 -and
        (($inventory.resources.path -join '|') -ceq ($names -join '|'))) 'Exact relative resource inventory'
    Assert-Test ((Get-FileHash (Join-Path $one 'inventory.json')).Hash -ceq
        (Get-FileHash (Join-Path $two 'inventory.json')).Hash) 'Inventory is deterministic across paths'
    $html = [IO.File]::ReadAllText((Join-Path $one 'candidate-console.html'))
    foreach ($entry in $inventory.resources) {
        $hash = (Get-FileHash -LiteralPath (Join-Path $one $entry.path)).Hash.ToLowerInvariant()
        Assert-Test ($entry.sha256 -ceq $hash) "Exact staged hash: $($entry.path)"
        Assert-Test ($hash -ceq (Get-FileHash -LiteralPath (Join-Path $fixtureSource $entry.path)).Hash.ToLowerInvariant()) "Unchanged resource: $($entry.path)"
        if ($entry.path -in @('candidate-console-environment.js', 'candidate-console-policy.js',
                'candidate-console.css', 'candidate-console.js')) {
            Assert-Test ($html.Contains("$($entry.path)?v=$($hash.Substring(0, 12))`"")) "SHA-256 cache prefix: $($entry.path)"
        }
    }
    Assert-Rejected { & $script -Mode Create -OutputDirectory $one } 'Existing output not overwritten'
    Assert-Rejected { & $script -Mode Create -OutputDirectory (Join-Path $fixtureRepo 'ux-c05-staging-unsafe') } 'In-repository output rejected'
    $css = Join-Path $one 'candidate-console.css'
    $saved = [IO.File]::ReadAllBytes($css)
    [IO.File]::AppendAllText($css, 'tamper')
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Staged tamper rejected'
    [IO.File]::WriteAllBytes($css, $saved)
    Remove-Item -LiteralPath $css
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Missing staged resource rejected'
    [IO.File]::WriteAllBytes($css, $saved)
    [IO.File]::WriteAllText((Join-Path $one 'unexpected'), 'synthetic')
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Extra output rejected'
    Remove-Item -LiteralPath (Join-Path $one 'unexpected')
    New-Item -ItemType Directory -Path (Join-Path $one 'unexpected') | Out-Null
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Extra output directory rejected'
    Remove-Item -LiteralPath (Join-Path $one 'unexpected')
    $inventoryPath = Join-Path $one 'inventory.json'
    $savedInventory = [IO.File]::ReadAllBytes($inventoryPath)
    [IO.File]::AppendAllText($inventoryPath, 'tamper')
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Inventory tamper rejected'
    [IO.File]::WriteAllBytes($inventoryPath, $savedInventory)
    $sourceCss = Join-Path $fixtureSource 'candidate-console.css'
    $savedSourceCss = [IO.File]::ReadAllBytes($sourceCss)
    [IO.File]::AppendAllText($sourceCss, 'tamper')
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Source drift rejected on verification'
    Assert-Rejected { & $script -Mode Create -OutputDirectory (Join-Path $fixture 'ux-c05-staging-drift') } 'Cache mismatch rejected on creation'
    [IO.File]::WriteAllBytes($sourceCss, $savedSourceCss)
    $envFile = Join-Path $fixtureSource 'candidate-console-environment.js'
    $savedEnv = [IO.File]::ReadAllBytes($envFile)
    [IO.File]::AppendAllText($envFile, 'tamper')
    $bad = Join-Path $fixture 'ux-c05-staging-bad'
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Configured or altered template rejected'
    Assert-Test (-not (Test-Path -LiteralPath $bad)) 'Template rejection precedes output creation'
    [IO.File]::WriteAllBytes($envFile, $savedEnv)
    $sourceHtml = Join-Path $fixtureSource 'candidate-console.html'
    $savedHtml = [IO.File]::ReadAllBytes($sourceHtml)
    [IO.File]::AppendAllText($sourceHtml, 'candidate-console.css?v=000000000000')
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Duplicate cache reference rejected'
    $malformed = [Text.Encoding]::UTF8.GetString($savedHtml)
    $malformed = $malformed -replace '(candidate-console\.css\?v=[0-9a-f]{12})"', '$1extra"'
    [IO.File]::WriteAllText($sourceHtml, $malformed)
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Malformed cache reference rejected'
    $originalHtml = [Text.Encoding]::UTF8.GetString($savedHtml)
    foreach ($case in @(
            @{ name = 'External script URL'; from = 'src="candidate-console.js?v='; to = 'src="https://example.invalid/candidate-console.js?v=' },
            @{ name = 'Incorrect relative script path'; from = 'src="candidate-console.js?v='; to = 'src="../candidate-console.js?v=' },
            @{ name = 'External stylesheet URL'; from = 'href="candidate-console.css?v='; to = 'href="https://example.invalid/candidate-console.css?v=' },
            @{ name = 'Wrong attribute'; from = 'src="candidate-console.js?v='; to = 'href="candidate-console.js?v=' },
            @{ name = 'Altered context URL'; from = '../../ClientGlobalContext.js.aspx'; to = 'https://example.invalid/ClientGlobalContext.js.aspx' }
        )) {
        [IO.File]::WriteAllText($sourceHtml, $originalHtml.Replace($case.from, $case.to))
        Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } $case.name
    }
    [IO.File]::WriteAllText($sourceHtml, $originalHtml.Replace('</head>', '<script src="https://example.invalid/other.js"></script></head>'))
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Additional script URL rejected'
    [IO.File]::WriteAllText($sourceHtml, $originalHtml.Replace('</head>', '<link rel="stylesheet" href="https://example.invalid/other.css"></head>'))
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Additional stylesheet URL rejected'
    [IO.File]::WriteAllText($sourceHtml, $originalHtml.Replace('</head>', '<img src="https://example.invalid/other"></head>'))
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Additional non-script URL rejected'
    [IO.File]::WriteAllText($sourceHtml, $originalHtml.Replace('</head>', '<img srcset="https://example.invalid/other"></head>'))
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Additional srcset URL rejected'
    [IO.File]::WriteAllBytes($sourceHtml, $savedHtml)
    Remove-Item -LiteralPath $sourceCss
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Missing source rejected'
    New-Item -ItemType SymbolicLink -Path $sourceCss -Target (Join-Path $one 'candidate-console.css') | Out-Null
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Source symlink rejected'
    Remove-Item -LiteralPath $sourceCss
    [IO.File]::WriteAllBytes($sourceCss, $savedSourceCss)
    Remove-Item -LiteralPath $css
    New-Item -ItemType SymbolicLink -Path $css -Target $sourceCss | Out-Null
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $one } 'Staged symlink rejected even if bytes match'
    Remove-Item -LiteralPath $css
    [IO.File]::WriteAllBytes($css, $saved)
    & $script -Mode Verify -OutputDirectory $one | Out-Null
    Assert-Test $true 'Restored stage verifies'
    $linkOutput = Join-Path $fixture 'ux-c05-staging-link'
    New-Item -ItemType SymbolicLink -Path $linkOutput -Target $one | Out-Null
    Assert-Rejected { & $script -Mode Verify -OutputDirectory $linkOutput } 'Output directory symlink rejected'
    Remove-Item -LiteralPath $linkOutput
    $sourceParent = Split-Path -Parent $fixtureSource
    $sourceMoved = Join-Path $sourceParent 'bso-original'
    Move-Item -LiteralPath $fixtureSource -Destination $sourceMoved
    New-Item -ItemType SymbolicLink -Path $fixtureSource -Target $sourceMoved | Out-Null
    Assert-Rejected { & $script -Mode Create -OutputDirectory $bad } 'Source directory symlink rejected'
    Write-Output "Candidate Console offline stage: $count checks passed"
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
