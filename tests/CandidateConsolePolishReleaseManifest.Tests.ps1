$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Import-Module (Join-Path $root 'scripts\CandidateConsoleReleaseManifest.psm1') -Force
$names = @('os_/bso/candidate-console.html', 'os_/bso/candidate-console.css', 'os_/bso/candidate-console.js')
$identities = @{
    'os_/bso/candidate-console.html' = @{ WebResourceId = 'd83e5079-ced1-f111-a05a-7c1e52376817' }
    'os_/bso/candidate-console.css' = @{ WebResourceId = 'dbf3efa7-ced1-f111-a05a-002248a1ba20' }
    'os_/bso/candidate-console.js' = @{ WebResourceId = '564803aa-ced1-f111-a05c-70a8a581cbfa' }
}
$paths = @{}
foreach ($name in $names) {
    $paths[$name] = Join-Path $root ('solutions\CandidateConsole\WebResources\os_\bso\' + $name.Split('/')[-1])
}
$tempRoot = Join-Path $env:TEMP ('bso-polish-tests-' + [guid]::NewGuid().ToString('N'))
$docs = Join-Path $tempRoot 'docs'
[void][IO.Directory]::CreateDirectory($docs)
$releasePath = Join-Path $docs 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json'
$sourcePath = Join-Path $docs 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json'
$ancestorPath = Join-Path $docs 'CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
foreach ($path in @($releasePath, $sourcePath, $ancestorPath)) {
    Copy-Item -LiteralPath (Join-Path $root ('docs\' + (Split-Path -Leaf $path))) -Destination $path
}
$originalRelease = [IO.File]::ReadAllText($releasePath)
$originalSource = [IO.File]::ReadAllText($sourcePath)
$originalAncestor = [IO.File]::ReadAllText($ancestorPath)
$passed = 0
function Get-Plan {
    Get-CandidateConsolePolishReleasePlan -ManifestPath $releasePath -RepositoryRoot $tempRoot `
        -ResourceIdentities $identities -SourcePaths $paths
}
function Assert-Test([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}
function Assert-Rejected([scriptblock]$Mutation, [string]$Expected) {
    [IO.File]::WriteAllText($releasePath, $originalRelease)
    [IO.File]::WriteAllText($sourcePath, $originalSource)
    [IO.File]::WriteAllText($ancestorPath, $originalAncestor)
    & $Mutation
    try { $null = Get-Plan; return $false } catch { return $_.Exception.Message -like $Expected }
}
try {
    $plan = Get-Plan
    Assert-Test ($plan.Manifest.status -ceq 'PUBLISHED' -and
        $plan.Manifest.deployment.writesPerformed -eq $true -and
        $plan.Manifest.deployment.eligible -eq $false) 'Accept the published release without making it eligible'
    $fixture = $originalRelease | ConvertFrom-Json -DateKind String
    $fixture.status = 'BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED'
    $fixture.publisherCoordinationAttestation = $null
    $fixture.deployment.writesPerformed = $false
    $originalRelease = $fixture | ConvertTo-Json -Depth 20
    [IO.File]::WriteAllText($releasePath, $originalRelease)
    $plan = Get-Plan
    Assert-Test ($plan.Manifest.status -ceq 'PREPARED_BLOCKED' -and
        $plan.Manifest.exclusivePublishingWindow -ceq 'NOT_CONFIRMED_FOR_THIS_RELEASE' -and
        $plan.Manifest.baseline.release -ceq 'PHASE_2_2C' -and @($plan.Manifest.resources).Count -eq 3) `
        'Accept the exact local release but keep writes blocked'
    Assert-Test (Assert-Rejected {
        $item = $originalSource | ConvertFrom-Json
        $item.resources[0].webResourceId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
        [IO.File]::WriteAllText($sourcePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_PIN_INVALID:*') 'Reject altered resource identity'
    Assert-Test (Assert-Rejected {
        $item = $originalSource | ConvertFrom-Json
        $item.resources[1].previousSha256 = 'a' * 64
        [IO.File]::WriteAllText($sourcePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_PIN_INVALID:*') 'Reject changed ancestor hash'
    Assert-Test (Assert-Rejected {
        $item = $originalSource | ConvertFrom-Json
        $item.resources[1].sha256 = 'b' * 64
        [IO.File]::WriteAllText($sourcePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_PIN_INVALID:*') 'Reject changed source hash'
    Assert-Test (Assert-Rejected {
        $item = $originalSource | ConvertFrom-Json
        $item.resources[0].cacheReferences.stylesheet = 'candidate-console.css?v=incorrect'
        [IO.File]::WriteAllText($sourcePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_CACHE_PIN_INVALID') 'Reject cache mismatch'
    Assert-Test (Assert-Rejected {
        $item = $originalAncestor | ConvertFrom-Json
        $item.publication.resources[0].version = '1'
        [IO.File]::WriteAllText($ancestorPath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_PIN_INVALID:*') 'Reject changed published version'
    Assert-Test (Assert-Rejected {
        $item = $originalAncestor | ConvertFrom-Json
        $item.publication.result = 'UNVERIFIED'
        [IO.File]::WriteAllText($ancestorPath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_ANCESTOR_INVALID') 'Reject unverified ancestor'
    Assert-Test (Assert-Rejected {
        $item = $originalRelease | ConvertFrom-Json
        $item.status = 'READY_FOR_DEPLOYMENT'
        $item.rollback.backupCapturedReadOnly = $false
        $item.rollback.backupManifestSha256 = ''
        [IO.File]::WriteAllText($releasePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_MANIFEST_INVALID') 'Reject ready status without backup'
    Assert-Test (Assert-Rejected {
        $item = $originalRelease | ConvertFrom-Json -DateKind String
        $item.status = 'PUBLISHED'
        [IO.File]::WriteAllText($releasePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_MANIFEST_INVALID') 'Reject published status without recorded writes'
    Assert-Test (Assert-Rejected {
        $item = $originalRelease | ConvertFrom-Json
        $item.deployment.allowedResources[0] = $item.deployment.allowedResources[1]
        [IO.File]::WriteAllText($releasePath, ($item | ConvertTo-Json -Depth 20))
    } 'CANDIDATE_CONSOLE_POLISH_RELEASE_MANIFEST_INVALID') 'Reject duplicate resource scope'
    Assert-Test (Assert-Rejected {
        $changed = $originalRelease.Replace('"publisherCoordinationAttestation": null,',
            '"publisherCoordinationAttestation": null, "publisherCoordinationAttestation": null,')
        [IO.File]::WriteAllText($releasePath, $changed)
    } 'CANDIDATE_CONSOLE_PHASE_2_2C_COORDINATION_FIELDS_INVALID') 'Reject duplicate attestation'
    [IO.File]::WriteAllText($releasePath, $originalRelease)
    [IO.File]::WriteAllText($sourcePath, $originalSource)
    [IO.File]::WriteAllText($ancestorPath, $originalAncestor)
    $withAttestation = $originalRelease.Replace('"publisherCoordinationAttestation": null', @'
"publisherCoordinationAttestation": {
    "status": "CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT",
    "source": "OWNER_CONFIRMATION_IN_DEPLOYMENT_REQUEST",
    "receivedAtLocal": "2026-11-30T20:45:00+07:00",
    "receivedAtUtc": "2026-11-30T13:45:00Z"
  }
'@)
    [IO.File]::WriteAllText($releasePath, $withAttestation)
    $window = (Get-Plan).Manifest.exclusivePublishingWindowDetails
    Assert-Test ($window.coordinationReceiptTimestampLocal -ceq '2026-11-30T20:45:00+07:00' -and
        $window.coordinationObservedAtUtc -ceq '2026-11-30T13:45:00Z') `
        'Preserve the supplied attestation offset and instant'

    $tokens = $null; $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $root 'scripts\Deploy-BsoRsCandidateConsole.ps1'), [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors) { throw 'Deployer parse failed' }
    foreach ($functionName in @('Test-Phase22BPublishableDraft', 'Test-Phase22CSourceBaseline', 'Test-Phase22CReconciliationState')) {
        $definition = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName
        }, $true)
        if ($null -eq $definition) { throw "Missing $functionName" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $state = [pscustomobject]@{
        CurrentSha256 = 'a' * 64; PublishedSha256 = 'a' * 64; EffectiveSha256 = 'a' * 64
        CurrentComponentState = 0; PublishedComponentState = 0
        CurrentVersionNumber = '100'; PublishedVersionNumber = '100'
        CurrentETag = 'W/"100"'; PublishedETag = 'W/"100"'
        CurrentWebResourceIdUnique = 'same'; PublishedWebResourceIdUnique = 'same'
        PublishedMatchesCurrent = $true
    }
    Assert-Test (Test-Phase22CReconciliationState -State $state -SourceSha256 ('b' * 64) `
        -BaselineSha256 ('a' * 64) -BaselineVersion '100' -AllowMatchingDrafts) `
        'Allow an unchanged ancestor in a mixed release'
    $state.CurrentSha256 = 'b' * 64; $state.CurrentComponentState = 1
    $state.CurrentVersionNumber = '101'; $state.CurrentETag = 'W/"101"'
    $state.PublishedMatchesCurrent = $false
    Assert-Test (Test-Phase22CReconciliationState -State $state -SourceSha256 ('b' * 64) `
        -BaselineSha256 ('a' * 64) -BaselineVersion '100' -AllowMatchingDrafts) `
        'Allow an exact matching draft in a mixed release'
    $state.CurrentSha256 = 'c' * 64
    Assert-Test (-not (Test-Phase22CReconciliationState -State $state -SourceSha256 ('b' * 64) `
        -BaselineSha256 ('a' * 64) -BaselineVersion '100' -AllowMatchingDrafts)) `
        'Reject an unrelated draft in a mixed release'
    $state.CurrentSha256 = 'b' * 64; $state.PublishedETag = 'W/"99"'
    Assert-Test (-not (Test-Phase22CReconciliationState -State $state -SourceSha256 ('b' * 64) `
        -BaselineSha256 ('a' * 64) -BaselineVersion '100' -AllowMatchingDrafts)) `
        'Reject a mismatched ETag in a mixed release'
} finally {
    if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
}
Write-Output "Candidate Console polish release tests passed: $passed"
