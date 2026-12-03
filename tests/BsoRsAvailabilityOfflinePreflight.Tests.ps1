$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$scriptPath = Join-Path $root 'scripts\Test-BsoRsAvailabilityOfflinePreflight.ps1'
$scriptText = Get-Content -LiteralPath $scriptPath -Raw
$inventoryPath = Join-Path $root 'docs\P0_FAST_TRACK_RELEASE_CANDIDATE.json'
$candidateInventory = Get-Content -LiteralPath $inventoryPath -Raw | ConvertFrom-Json
$script:checks = 0

function Assert-Test([bool]$condition, [string]$message) {
    if (-not $condition) { throw "FAIL: $message" }
    $script:checks++
}

$preflight = (& $scriptPath -RepositoryRoot $root | Out-String) | ConvertFrom-Json
Assert-Test ($preflight.result -eq 'OFFLINE_PREFLIGHT_COMPLETED_RELEASE_BLOCKED') 'Read-only inspection completes with an explicit blocked release disposition.'
Assert-Test (-not $preflight.deploymentEligible) 'No offline preflight result can authorize deployment.'
Assert-Test (@($preflight.checks | Where-Object {
    $_.name -eq 'Fresh authorized BSO synthetic DEV acceptance prerequisites' -and
    $_.lastRecordedStateMatchesCurrentState
}).Count -eq 1) 'The report reflects the exact documented blocker state.'
Assert-Test ($preflight.currentGraphIntervalMinutes -eq 30) 'The 58d10c0 baseline remains accurately distinguished from PR #16.'
Assert-Test (@($preflight.pinnedDependencies | Where-Object { $_.availableInLocalGit }).Count -eq 0) 'Unfetched pinned PR sources remain missing rather than silently substituted.'
Assert-Test (-not $preflight.localDomIntegrationPresent) 'The absent PR #30 DOM harness is not represented as a local pass.'
Assert-Test (@($preflight.consoleResources | Where-Object { -not $_.matchesDeclaredHash }).Count -eq 3) 'All three local Console source/manifest mismatches are visible.'
Assert-Test (-not $preflight.consoleCacheReferences.stylesheet.matches -and
    -not $preflight.consoleCacheReferences.javascript.matches) 'Both stale cache references are visible.'
Assert-Test (@($preflight.checks | Where-Object { $_.name -eq 'ProviderResponse is optional String input and not persisted' -and $_.status -eq 'PASS' }).Count -eq 1) 'ProviderResponse API source contract is compatible.'
Assert-Test (@($preflight.checks | Where-Object { $_.name -eq 'Schedule-write provider remains fail-closed' -and $_.status -eq 'PASS' }).Count -eq 1) 'Production schedule-write capability remains fail-closed.'
Assert-Test (@($preflight.externalGates | Where-Object { $_ -match 'team-derived access' }).Count -eq 1) 'Effective BSO privilege diagnosis includes team grants.'
Assert-Test ($preflight.safety.liveOperationPerformed -eq $false -and
    $preflight.safety.tenantOrGraphConnectionAttempted -eq $false -and
    $preflight.safety.sourceFilesWritten -eq $false -and
    $preflight.safety.packageCreated -eq $false) 'The report explicitly records the offline/no-write boundary.'
Assert-Test (@($preflight.sourceInventory | Where-Object { $_.path -match 'OfflineBookingIntegration|Mock|Shim|stdio|fixtures' }).Count -eq 0) 'Test-only bridges, mocks, shims and data are outside the production source inventory.'
$invalidHashRecords = @($preflight.consoleResources | Where-Object { $_.status -eq 'SOURCE_DRIFT' } |
    Where-Object {
        $_.declaredSha256 -notmatch '^[0-9a-f]{64}$' -or
        $_.sourceSha256 -notmatch '^[0-9a-f]{64}$'
    })
Assert-Test ($invalidHashRecords.Count -eq 0) 'Each mismatched resource retains both exact SHA-256 values.'
$inventoryHashDrift = @(
    foreach ($source in $candidateInventory.observedSource.sourceFiles) {
        $actualHash = (Get-FileHash -LiteralPath (Join-Path $root $source.path) -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -cne $source.sha256) { $source.path }
    }
)
Assert-Test ($inventoryHashDrift.Count -eq 0) 'Additive source inventory hashes match the checked-in source bytes.'
$pinnedTestOnlyPaths = @(
    $candidateInventory.pinnedOverlayInventory |
        ForEach-Object { $_.testOnlyPaths } |
        Where-Object { $null -ne $_ }
)
$pinnedMockOnlyPaths = @(
    $candidateInventory.pinnedOverlayInventory |
        ForEach-Object { $_.mockOnlySourcePaths } |
        Where-Object { $null -ne $_ }
)
Assert-Test ($pinnedMockOnlyPaths -contains 'solutions/OfflineBooking/BookingDomain.cs' -and
    $pinnedMockOnlyPaths -contains 'solutions/OfflineBooking/InMemoryBookingAdapters.cs' -and
    $candidateInventory.excludedTestOnlyAssets -contains
        'solutions/OfflineBooking (mock-only domain implementation; not a production component)') 'PR #26 mock booking implementation is explicitly excluded from production inventory.'
Assert-Test ($pinnedTestOnlyPaths -contains 'tests/OfflineBookingIntegration/SyntheticGraphBookingProvider.cs' -and
    $pinnedTestOnlyPaths -contains 'tests/OfflineBookingIntegration/JavaScriptSerializerCompatibility.cs' -and
    $pinnedTestOnlyPaths -contains 'tests/OfflineBookingIntegration/BridgeProgram.cs' -and
    $candidateInventory.excludedTestOnlyAssets -contains '.NET stdio bridge') 'Pinned mock provider, compatibility shim and stdio bridge are explicitly test-only.'
$resolvedReleaseFields = @($candidateInventory.release.PSObject.Properties |
    Where-Object { $_.Name -ne 'deploymentEligible' -and $null -ne $_.Value })
Assert-Test (-not $candidateInventory.release.deploymentEligible -and
    $resolvedReleaseFields.Count -eq 0) 'Release inventory keeps every target/runtime/build field unresolved.'
Assert-Test (@($candidateInventory.pinnedFunctionalDependencies | Where-Object { $_.sourcePresentInThisCheckout }).Count -eq 0 -and
    @($candidateInventory.excludedTestOnlyAssets | Where-Object { $_ -match '(?i)mock|shim|stdio|synthetic' }).Count -ge 3) 'Pinned sources remain external and test-only assets are explicitly excluded.'
Assert-Test ($scriptText -notmatch '(?im)\b(Invoke-RestMethod|Invoke-WebRequest|pac\s+(solution|flow)|git\s+fetch|git\s+worktree\s+add|Start-Process|Set-Content|Out-File)\b') 'Preflight has no live, fetch, activation, packaging or file-write command.'

Write-Output "BSO-RS availability offline preflight checks passed: $script:checks"
