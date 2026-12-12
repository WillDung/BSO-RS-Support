#requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RecoveredBridgeClientDataPath,
    [Parameter(Mandatory)][string]$ExistingDataverseFlowPath,
    [Parameter(Mandatory)][guid[]]$ApprovedBsoUserIds,
    [Parameter(Mandatory)][string]$OutputPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$definitionPath = Join-Path $repositoryRoot 'automation\SchedulingAvailabilityBridge\definition.json'
$outputFullPath = [IO.Path]::GetFullPath($OutputPath)
$receiptPath = "$outputFullPath.receipt.json"
$outputParent = Split-Path -Parent $outputFullPath
if (-not (Test-Path -LiteralPath $outputParent -PathType Container)) {
    throw 'The protected output directory must already exist.'
}
$ancestor = [IO.DirectoryInfo]::new($outputParent)
while ($null -ne $ancestor) {
    if (Test-Path -LiteralPath (Join-Path $ancestor.FullName '.git')) {
        throw 'Generated target-bound Flow files must remain outside Git worktrees.'
    }
    $ancestor = $ancestor.Parent
}
foreach ($path in @($outputFullPath, $receiptPath)) {
    if (Test-Path -LiteralPath $path) {
        throw 'Candidate or receipt already exists; choose a new output path.'
    }
}
if ($ApprovedBsoUserIds.Count -ne 2 -or
    @($ApprovedBsoUserIds | Sort-Object -Unique).Count -ne 2 -or
    [guid]::Empty -in $ApprovedBsoUserIds) {
    throw 'Exactly two distinct, nonempty, previously verified BSO user IDs are required.'
}
foreach ($path in @($RecoveredBridgeClientDataPath, $ExistingDataverseFlowPath, $definitionPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw 'A required recovered Flow or reviewed source file is missing.'
    }
}

$bridge = Get-Content -LiteralPath $RecoveredBridgeClientDataPath -Raw |
    ConvertFrom-Json -AsHashtable -Depth 100
$existingDataverseFlow = Get-Content -LiteralPath $ExistingDataverseFlowPath -Raw |
    ConvertFrom-Json -AsHashtable -Depth 100
$definition = Get-Content -LiteralPath $definitionPath -Raw |
    ConvertFrom-Json -AsHashtable -Depth 100

function Find-BridgeAction {
    param([System.Collections.IDictionary]$Actions, [string]$Name)
    foreach ($key in $Actions.Keys) {
        if ($key -ceq $Name) { return $Actions[$key] }
        $action = $Actions[$key]
        if ($action.Contains('actions')) {
            $found = Find-BridgeAction -Actions $action.actions -Name $Name
            if ($null -ne $found) { return $found }
        }
        if ($action.Contains('else') -and $action.else.Contains('actions')) {
            $found = Find-BridgeAction -Actions $action.else.actions -Name $Name
            if ($null -ne $found) { return $found }
        }
    }
    return $null
}

if (-not $bridge.Contains('properties') -or
    -not $bridge.properties.Contains('connectionReferences')) {
    throw 'Recovered bridge connection references are missing.'
}
$bridgeReferenceNames = @($bridge.properties.connectionReferences.Keys | Sort-Object -CaseSensitive)
$bridgeReferenceSet = [string]::Join('|', $bridgeReferenceNames)
if ($bridgeReferenceSet -cne 'shared_webcontents' -and
    $bridgeReferenceSet -cne 'shared_commondataserviceforapps|shared_webcontents') {
    throw 'Recovered bridge must contain only the existing Graph reference and optional existing Dataverse reference.'
}
$graphReference = $bridge.properties.connectionReferences.shared_webcontents
if ($graphReference.api.name -cne 'shared_webcontents' -or
    $graphReference.connection.connectionReferenceLogicalName -cne 'new_sharedwebcontents_8b646' -or
    $graphReference.runtimeSource -cne 'embedded') {
    throw 'Recovered Graph reference does not match the approved existing getSchedule connection mode.'
}
$originalGraphAction = Find-BridgeAction -Actions $bridge.properties.definition.actions `
    -Name 'Invoke_getSchedule'
if ($null -eq $originalGraphAction -or
    $originalGraphAction.inputs.host.operationId -cne 'InvokeHttp' -or
    $originalGraphAction.inputs.host.connectionName -cne 'shared_webcontents' -or
    $originalGraphAction.inputs.parameters['request/method'] -cne 'POST' -or
    $originalGraphAction.inputs.parameters['request/url'] -cne '/v1.0/me/calendar/getSchedule') {
    throw 'Recovered bridge does not contain the expected existing Invoke_getSchedule action.'
}
$existingDataverseReference =
    $existingDataverseFlow.properties.connectionReferences.shared_commondataserviceforapps
if ($null -eq $existingDataverseReference -or
    $existingDataverseReference.api.name -cne 'shared_commondataserviceforapps' -or
    $existingDataverseReference.connection.connectionReferenceLogicalName -cne 'os_sr_avchk_dataverse_cr') {
    throw 'The existing Dataverse connection reference was not recovered from the supplied Flow.'
}
if ($bridge.properties.connectionReferences.Contains('shared_commondataserviceforapps')) {
    $dataverseReference = $bridge.properties.connectionReferences.shared_commondataserviceforapps
    if ($dataverseReference.api.name -cne 'shared_commondataserviceforapps' -or
        $dataverseReference.connection.connectionReferenceLogicalName -cne 'os_sr_avchk_dataverse_cr' -or
        $dataverseReference.runtimeSource -cne 'invoker') {
        throw 'Recovered Dataverse reference does not match the existing invoker connection mode.'
    }
} else {
    $dataverseReference = $existingDataverseReference
}
$runtimeGate = Find-BridgeAction -Actions $definition.actions -Name 'Runtime_enabled_gate'
$providerAction = Find-BridgeAction -Actions $definition.actions -Name 'Invoke_getSchedule'
$callerAction = Find-BridgeAction -Actions $definition.actions -Name 'Get_invoker_systemuser'
$expectedRuntimeGate = "@and(outputs('Validate_request'), equals(false, true))"
if ($null -eq $runtimeGate -or $runtimeGate.expression -cne $expectedRuntimeGate -or
    $null -eq $providerAction -or
    $providerAction.inputs.host.operationId -cne $originalGraphAction.inputs.host.operationId -or
    $providerAction.inputs.host.apiId -cne $originalGraphAction.inputs.host.apiId -or
    $providerAction.inputs.parameters['request/url'] -cne $originalGraphAction.inputs.parameters['request/url'] -or
    $null -eq $callerAction -or
    $callerAction.inputs.host.connectionName -cne 'shared_commondataserviceforapps') {
    throw 'Reviewed native definition lost its disabled runtime, invoker, or existing Graph transport.'
}

$graphReference.runtimeSource = 'embedded'
$dataverseReference.runtimeSource = 'invoker'
$bridge.properties.connectionReferences.shared_commondataserviceforapps = $dataverseReference
$definition.parameters.approvedBsoUserIds.defaultValue = @(
    $ApprovedBsoUserIds | ForEach-Object { $_.ToString('D').ToLowerInvariant() }
)
$bridge.properties.definition = $definition
$candidateJson = $bridge | ConvertTo-Json -Depth 100 -Compress
$candidateBytes = [Text.UTF8Encoding]::new($false).GetBytes($candidateJson)
$candidateSha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($candidateBytes)).ToLowerInvariant()
$receipt = [ordered]@{
    status = 'LOCAL_TARGET_BOUND_CANDIDATE_NOT_DEPLOYED'
    generatedAtUtc = [DateTime]::UtcNow.ToString('o')
    candidateSha256 = $candidateSha
    sourceDefinitionSha256 = (Get-FileHash -LiteralPath $definitionPath -Algorithm SHA256).Hash.ToLowerInvariant()
    recoveredBridgeSha256 = (Get-FileHash -LiteralPath $RecoveredBridgeClientDataPath -Algorithm SHA256).Hash.ToLowerInvariant()
    existingDataverseFlowSha256 = (Get-FileHash -LiteralPath $ExistingDataverseFlowPath -Algorithm SHA256).Hash.ToLowerInvariant()
    approvedBsoCount = 2
    runtimeEnabled = $false
    graphRuntimeSource = 'embedded'
    dataverseRuntimeSource = 'invoker'
    graphConnectionReused = $true
    newConnections = 0
    tenantWrites = 0
    bindingRuntimeVerified = $false
    manualActionDiscovered = $false
}
$created = [Collections.Generic.List[string]]::new()
try {
    foreach ($entry in @(
        @{ Path = $outputFullPath; Text = $candidateJson },
        @{ Path = $receiptPath; Text = ($receipt | ConvertTo-Json -Depth 10) }
    )) {
        $stream = [IO.File]::Open($entry.Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        $created.Add($entry.Path)
        try {
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes($entry.Text)
            $stream.Write($bytes)
        } finally { $stream.Dispose() }
    }
} catch {
    foreach ($path in $created) { Remove-Item -LiteralPath $path }
    throw
}

[pscustomobject]@{
    CandidatePath = $outputFullPath
    CandidateSha256 = $candidateSha
    ReceiptPath = $receiptPath
    ApprovedBsoCount = 2
    RuntimeEnabled = $false
    BindingRuntimeVerified = $false
}
