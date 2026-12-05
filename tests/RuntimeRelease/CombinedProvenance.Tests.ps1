$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$validator = Join-Path $root 'scripts/Test-BsoRsBookingRuntimeCandidate.ps1'
$checks = 0
function Assert-Test([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
    $script:checks++
}

$tokens = $null
$parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($validator, [ref]$tokens, [ref]$parseErrors)
Assert-Test ($parseErrors.Count -eq 0) 'Validator parses.'
foreach ($name in @('Get-Sha256', 'Test-ContainedPath', 'Test-NoReparsePoint', 'Test-CombinedSourceManifest', 'Test-OfflineSchemaDrift')) {
    $function = $ast.Find({
        param($node)
        $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq $name
    }, $true)
    if ($null -eq $function) { throw "Missing validator function: $name" }
    . ([scriptblock]::Create($function.Extent.Text))
}

$manifest = Get-Content -LiteralPath (Join-Path $root 'docs/P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json') -Raw |
    ConvertFrom-Json -AsHashtable
Assert-Test (@(Test-CombinedSourceManifest -Combined $manifest -Root $root).Count -eq 0) 'Current combined inventory and hashes match.'

$changed = ($manifest | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
$changed.files[0].sha256 = '0' * 64
$errors = @(Test-CombinedSourceManifest -Combined $changed -Root $root)
Assert-Test (@($errors | Where-Object code -CEQ 'COMBINED_SOURCE_HASH_MISMATCH').Count -eq 1) 'Changed source hash is rejected.'

$changed = ($manifest | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
($changed.files | Where-Object path -CEQ 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json').sha256 = '0' * 64
$errors = @(Test-CombinedSourceManifest -Combined $changed -Root $root)
Assert-Test (@($errors | Where-Object {
    $_.code -ceq 'COMBINED_SOURCE_HASH_MISMATCH' -and $_.message.Contains('docs/P0_RUNTIME_SCHEMA_PROPOSAL.json')
}).Count -eq 1) 'Offline inventory independently rejects a changed proposal hash.'

$changed = ($manifest | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
$changed.files = @($changed.files | Where-Object path -CNE 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json')
$errors = @(Test-CombinedSourceManifest -Combined $changed -Root $root)
Assert-Test (@($errors | Where-Object {
    $_.code -ceq 'COMBINED_SOURCE_SET_CHANGED' -and $_.message.Contains('docs/P0_RUNTIME_SCHEMA_PROPOSAL.json')
}).Count -eq 1) 'Offline inventory rejects an omitted proposal.'

$changed = ($manifest | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
$changed.files = @($changed.files | Select-Object -Skip 1)
$errors = @(Test-CombinedSourceManifest -Combined $changed -Root $root)
Assert-Test (@($errors | Where-Object code -CEQ 'COMBINED_SOURCE_SET_CHANGED').Count -gt 0) 'Omitted source is rejected.'

$changed = ($manifest | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
$changed.files += $changed.files[0]
$changed.files += @{ path = '../outside.cs'; sha256 = '0' * 64 }
$errors = @(Test-CombinedSourceManifest -Combined $changed -Root $root)
Assert-Test (@($errors | Where-Object code -CEQ 'COMBINED_SOURCE_SET_CHANGED').Count -eq 2) 'Duplicate and traversal paths are rejected.'

$changed = ($manifest | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable)
$changed.deploymentEligible = $true
$errors = @(Test-CombinedSourceManifest -Combined $changed -Root $root)
Assert-Test (@($errors | Where-Object code -CEQ 'COMBINED_MANIFEST_IDENTITY_INVALID').Count -eq 1) 'Manifest cannot claim deployment eligibility.'

$candidate = Get-Content -LiteralPath (Join-Path $root 'docs/P0_RUNTIME_RELEASE_CANDIDATE_MANIFEST.json') -Raw |
    ConvertFrom-Json -AsHashtable
$schemaDrift = @{ code = 'SCHEMA_HASH_MISMATCH' }
Assert-Test (Test-OfflineSchemaDrift -Blocker $schemaDrift -Manifest $candidate) 'Only historical schema drift can use the offline inventory.'
$candidate.schemaProposal.sha256 = '0' * 64
Assert-Test (-not (Test-OfflineSchemaDrift -Blocker $schemaDrift -Manifest $candidate)) 'A changed historical schema pin is not source drift.'
$candidate.schemaProposal.sha256 = '5d6693056f47636680b277e507b991f1683cb66a184948d1108fd13346b90820'
$candidate.schemaProposal.path = 'docs/other.json'
Assert-Test (-not (Test-OfflineSchemaDrift -Blocker $schemaDrift -Manifest $candidate)) 'A changed historical schema path is not source drift.'
$candidate.schemaProposal.path = 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json'
Assert-Test (-not (Test-OfflineSchemaDrift -Blocker @{ code = 'INVALID_SCHEMA_NAME' } -Manifest $candidate)) 'Other schema blockers remain enforced offline.'

$schema = Get-Content -LiteralPath (Join-Path $root 'docs/P0_RUNTIME_SCHEMA_PROPOSAL.json') -Raw |
    ConvertFrom-Json -AsHashtable
$api = @($schema.interfaces.observedSourceDispatchers | Where-Object messageName -CEQ 'os_sr_bkapi')[0]
$cmd = @($schema.interfaces.observedSourceDispatchers | Where-Object messageName -CEQ 'os_sr_bkcmd')[0]
Assert-Test ((@($api.methods.Keys | Sort-Object) -join ',') -ceq 'getCapability,getStatus,revoke,submit') 'Observed API methods recorded.'
Assert-Test ((@($cmd.commands.Keys | Sort-Object) -join ',') -ceq 'Begin,Claim,Confirm,Event,NonConfirmed,Verify') 'Observed command methods recorded.'
foreach ($dispatcher in @($api, $cmd)) {
    $source = Get-Content -LiteralPath (Join-Path $root $dispatcher.source) -Raw
    $cases = @([regex]::Matches($source, 'case "([^"]+)":') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    $documented = if ($dispatcher.messageName -ceq 'os_sr_bkapi') {
        @($dispatcher.methods.Keys | Sort-Object)
    } else { @($dispatcher.commands.Keys | Sort-Object) }
    Assert-Test (($cases -join ',') -ceq ($documented -join ',')) "Source cases match $($dispatcher.messageName) proposal."
}
Assert-Test (($schema.tables | Where-Object logicalName -CEQ 'os_sr_bkw').keys[0].columns[0] -ceq 'os_sr_bkw_corid') 'Work-item key remains correlation ID.'
Assert-Test (($schema.tables | Where-Object logicalName -CEQ 'os_sr_bkrs').reservationModel.resourceSlots.Contains('[start,end)')) 'Reservation uses exact half-open intervals.'
foreach ($store in @(
    @{ table = 'os_sr_bkw'; source = 'solutions/CandidateCore/BookingRuntime/WorkItemDataverseStore.cs' },
    @{ table = 'os_sr_bkrs'; source = 'solutions/CandidateCore/BookingRuntime/ReservationStore.cs' },
    @{ table = 'os_sr_bke'; source = 'solutions/CandidateCore/BookingRuntime/EvidenceProof.cs' }
)) {
    $source = Get-Content -LiteralPath (Join-Path $root $store.source) -Raw
    $pattern = [regex]::Escape($store.table) + '_(?!ak_)[a-z0-9]+'
    $observed = @([regex]::Matches($source, $pattern) | ForEach-Object Value | Sort-Object -Unique)
    $documented = @(($schema.tables | Where-Object logicalName -CEQ $store.table).columns.logicalName |
        Where-Object { $store.table -cne 'os_sr_bke' -or $_ -cne 'os_sr_bke_nm' } | Sort-Object)
    Assert-Test (($observed -join ',') -ceq ($documented -join ',')) "Store columns match $($store.table) proposal."
}

$pwsh = (Get-Command pwsh -ErrorAction Stop).Source
$liveOutput = & $pwsh -NoLogo -NoProfile -File $validator
$liveExit = $LASTEXITCODE
$live = $liveOutput | ConvertFrom-Json -AsHashtable
$offlineOutput = & $pwsh -NoLogo -NoProfile -File $validator -OfflineCombinedSource
$offlineExit = $LASTEXITCODE
$offline = $offlineOutput | ConvertFrom-Json -AsHashtable
Assert-Test ($liveExit -ne 0 -and $live.result -ceq 'SOURCE_CANDIDATE_BLOCKED') 'Live validator remains blocked.'
Assert-Test (@($live.blockers | Where-Object code -CEQ 'INPUT_HANDOFF_MISSING').Count -eq 1) 'Missing handoff remains a live blocker.'
Assert-Test ($offlineExit -eq 0 -and $offline.result -ceq 'COMBINED_SOURCE_PROVENANCE_PASSED') 'Offline provenance passes separately.'
Assert-Test ($offline.deploymentEligible -eq $false -and $offline.sourceBundleBuilt -eq $false) 'Offline check does not claim release eligibility or package.'
Assert-Test (($live.blockers | ConvertTo-Json -Depth 10 -Compress) -ceq
    ($offline.liveBlockers | ConvertTo-Json -Depth 10 -Compress)) 'Offline output retains every original live blocker.'
Assert-Test (@($offline.liveBlockers | Where-Object code -CEQ 'SOURCE_DEPENDENCY_HASH_MISMATCH').Count -gt 0) 'Original historical mismatch remains visible.'
Assert-Test (@($offline.liveBlockers | Where-Object code -CEQ 'SCHEMA_HASH_MISMATCH').Count -eq 1) 'Historical schema mismatch remains visible to live validation.'
$rejectedOutput = & $pwsh -NoLogo -NoProfile -File $validator -OfflineCombinedSource -InputManifestPath $validator
$rejectedExit = $LASTEXITCODE
$rejected = $rejectedOutput | ConvertFrom-Json -AsHashtable
Assert-Test ($rejectedExit -ne 0 -and
    @($rejected.blockers | Where-Object code -CEQ 'COMBINED_HANDOFF_NOT_ALLOWED').Count -eq 1) 'Offline mode rejects handoffs.'
Assert-Test (@($rejected.liveBlockers | Where-Object code -CEQ 'UNSAFE_HANDOFF_ROOT').Count -eq 0) 'Offline mode does not inspect a supplied handoff.'

Write-Output "Combined provenance checks passed: $checks"
