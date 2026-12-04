$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$runner = Join-Path $root 'scripts/Test-BsoRsBookingSdkOffline.ps1'
$checks = 0

function Assert-Test([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
    $script:checks++
}

$tokens = $null
$errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($runner, [ref]$tokens, [ref]$errors)
Assert-Test ($errors.Count -eq 0) 'Runner parses without errors.'
$source = Get-Content -LiteralPath $runner -Raw
$workflow = Get-Content -LiteralPath (Join-Path $root '.github/workflows/booking-sdk-offline.yml') -Raw
Assert-Test ($source.Contains("pr36DependencySha = '02d14878582b0cc04e3703a5e5573a5681848fc0'")) 'Original PR36 source provenance is retained.'
Assert-Test ($source.Contains('$result.combinedSourceSha = $result.runnerSha') -and
    $source.Contains('$result.actualSourceSha -ne $result.combinedSourceSha')) 'The harness uses the exact combined source commit.'
Assert-Test ($source.Contains('Combined source must be committed with a clean checkout')) 'Uncommitted source cannot be reported as tested.'
Assert-Test ($source.Contains("'worktree', 'add', '--detach', `$worktree, `$result.combinedSourceSha")) 'The isolated worktree is pinned to the combined source.'
Assert-Test ($source.Contains('"rollForward":"disable"')) 'SDK roll-forward is disabled.'
Assert-Test ($source.Contains("'--locked-mode'")) 'Restore enforces exact dependency locks.'
Assert-Test ($source.Contains("`$runtimeGraph = '-p:RuntimeIdentifiers=win7-x86'")) 'Windows inferred restore graph is explicit without forcing the binary RID.'
Assert-Test ($source.Contains("'--locked-mode', `$runtimeGraph") -and
    $source.Contains("'--no-restore', `$runtimeGraph")) 'Restore and build use the same runtime graph.'
Assert-Test ($source -notmatch "'--runtime'|'-r'|PlatformTarget=|RuntimeIdentifier=") 'Runner does not override CPU target or singular RuntimeIdentifier.'
Assert-Test ($source.Contains("'source-integrity'")) 'Tracked source is verified before execution.'
Assert-Test ($workflow.Contains('runs-on: windows-2022')) 'Windows image family is explicit.'
Assert-Test ($workflow.Contains("dotnet-version: '8.0.428'")) 'SDK setup matches runner.'
Assert-Test ($workflow.Contains('solutions/AvailabilityQuery/**') -and
    $workflow.Contains('solutions/CandidateCore/**')) 'Source changes trigger combined validation.'
Assert-Test ($workflow -notmatch 'git fetch.*02d148') 'The runner no longer substitutes PR36-only source.'
Assert-Test ($workflow -notmatch '(?m)^ {6}\w+:.*\$\{\{\s*runner\.') 'Job-level env does not reference the unavailable runner context.'
Assert-Test ($workflow.Contains('contents: read') -and $workflow.Contains('persist-credentials: false')) 'Checkout is read-only without persisted credentials.'
Assert-Test ($workflow -notmatch 'pull_request_target|secrets\.|continue-on-error|id-token:|contents: write') 'Workflow has no privileged trigger, secrets, or failure suppression.'
Assert-Test (([regex]::Matches($workflow, 'uses: actions/[\w-]+@[0-9a-f]{40}')).Count -eq 3) 'Actions are SHA-pinned.'
Assert-Test ($workflow.Contains('if: always()') -and $workflow.Contains('if-no-files-found: error')) 'Evidence upload runs after failure and rejects missing evidence.'
foreach ($lockName in @('AvailabilityQuery', 'AvailabilityQuerySdk.Tests')) {
    $lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot "offline-locks/$lockName.packages.lock.json") -Raw |
        ConvertFrom-Json -AsHashtable
    Assert-Test ($lock.version -eq 1) "$lockName NuGet lock format is supported."
    $framework = if ($lockName -eq 'AvailabilityQuery') { '.NETFramework,Version=v4.6.2' } else { '.NETFramework,Version=v4.8' }
    $dependencies = $lock.dependencies[$framework]
    Assert-Test ($lock.dependencies.ContainsKey("$framework/win7-x86") -and
        $lock.dependencies["$framework/win7-x86"].Count -eq 0) "$lockName locks the Windows graph without additional native dependencies."
    Assert-Test ($dependencies['Microsoft.CrmSdk.CoreAssemblies'].resolved -eq '9.0.2.60') "$lockName retains the baseline CRM SDK."
    Assert-Test ($dependencies['Microsoft.NETFramework.ReferenceAssemblies'].resolved -eq '1.0.3') "$lockName retains the baseline Framework references."
}

$temp = Join-Path ([IO.Path]::GetTempPath()) ('booking-runner-tests-' + [Guid]::NewGuid().ToString('N'))
$evidence = Join-Path $temp 'evidence'
$null = New-Item -ItemType Directory -Path $evidence -Force
$result = @{ phases = @{} }
$script:executable = (Get-Process -Id $PID).Path
try {
    # Load only the two evidence functions; never invoke the Windows build from these unit checks.
    foreach ($name in @('Invoke-Logged', 'Invoke-Harness')) {
        $definition = $ast.Find({
            param($node)
            $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
        }.GetNewClosure(), $true)
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $pattern = '^Calendar booking checks passed: (\d+)\r?$'
    $pass = Invoke-Harness 'pass' @('-NoProfile', '-Command', '"Calendar booking checks passed: 3"; exit 0') $pattern
    Assert-Test ($pass.status -eq 'PASS' -and $pass.assertions -eq 3 -and $pass.exitCode -eq 0) 'Successful executed assertions are counted.'
    $fail = Invoke-Harness 'nonzero' @('-NoProfile', '-Command', '"Calendar booking checks passed: 3"; exit 7') $pattern
    Assert-Test ($fail.status -eq 'FAIL' -and $fail.exitCode -eq 7) 'Nonzero exit cannot be hidden by success text.'
    Assert-Test ((Get-Content -LiteralPath (Join-Path $evidence 'nonzero.exitcode.txt') -Raw).Trim() -eq '7') 'Raw native exit code is retained.'
    Assert-Test ((Get-Content -LiteralPath (Join-Path $evidence 'nonzero.log') -Raw).Contains('Calendar booking checks passed: 3')) 'Raw harness output is retained.'
    $stderr = Invoke-Harness 'stderr' @('-NoProfile', '-Command', '[Console]::Error.WriteLine("Synthetic assertion failure"); exit 9') $pattern
    Assert-Test ($stderr.status -eq 'FAIL' -and $stderr.exitCode -eq 9) 'Assertion errors on stderr preserve the native failure code.'
    Assert-Test ((Get-Content -LiteralPath (Join-Path $evidence 'stderr.log') -Raw).Contains('Synthetic assertion failure')) 'Raw stderr is retained.'
    $missing = Invoke-Harness 'missing' @('-NoProfile', '-Command', '"Build succeeded."; exit 0') $pattern
    Assert-Test ($missing.status -eq 'FAIL' -and $null -eq $missing.assertions) 'Build success is not test success.'
    $zero = Invoke-Harness 'zero' @('-NoProfile', '-Command', '"Calendar booking checks passed: 0"; exit 0') $pattern
    Assert-Test ($zero.status -eq 'FAIL') 'Zero assertions cannot pass.'
    $duplicate = Invoke-Harness 'duplicate' @('-NoProfile', '-Command', '1..2 | ForEach-Object { "Calendar booking checks passed: 3" }; exit 0') $pattern
    Assert-Test ($duplicate.status -eq 'FAIL') 'Ambiguous duplicate summaries cannot pass.'
    $full = Invoke-Harness 'full-after-failure' @('-NoProfile', '-Command', '"Availability Query SDK checks passed: 5"; exit 0') '^Availability Query SDK checks passed: (\d+)\r?$'
    Assert-Test ($full.status -eq 'PASS' -and $full.assertions -eq 5) 'Full result is separate and can run after a focused failure.'
    Assert-Test ($result.phases['nonzero'] -eq 7 -and $result.phases['full-after-failure'] -eq 0) 'Each invocation has an independent exit code.'
    $guardOutput = & $script:executable -NoProfile -File $runner -EvidenceDirectory $root 2>&1
    Assert-Test ($LASTEXITCODE -ne 0) 'Evidence writes inside the repository are rejected.'
    $guardOutput = & $script:executable -NoProfile -File $runner -EvidenceDirectory $evidence 2>&1
    Assert-Test ($LASTEXITCODE -ne 0) 'Nonempty evidence directories cannot be overwritten.'
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        $guardEvidence = Join-Path $temp 'non-windows'
        $guardOutput = & $script:executable -NoProfile -File $runner -EvidenceDirectory $guardEvidence 2>&1
        Assert-Test ($LASTEXITCODE -ne 0) 'Non-Windows execution fails closed.'
        $guard = Get-Content -LiteralPath (Join-Path $guardEvidence 'result.json') -Raw | ConvertFrom-Json
        Assert-Test ($guard.status -eq 'NOT EXECUTED' -and $guard.booking.status -eq 'NOT EXECUTED' -and
            $guard.fullHarness.status -eq 'NOT EXECUTED') 'Unsupported platform never reports harness success.'
    }
}
finally { Remove-Item -LiteralPath $temp -Recurse -Force }
Write-Output "Booking SDK offline runner checks passed: $checks"
exit 0
