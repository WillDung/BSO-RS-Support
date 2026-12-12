$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
$builder = Join-Path $root 'scripts\New-BsoRsSchedulingBridgeCandidate.ps1'
$work = Join-Path ([IO.Path]::GetTempPath()) "bso-scheduling-bridge-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $work | Out-Null
$bso1 = [guid]'136d8045-cb4c-4a78-8e05-ef85c7a6e213'
$bso2 = [guid]'1e080ca7-1108-4c7e-b25d-11e46674cc5b'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Assert-Rejected([scriptblock]$Operation, [string]$Message) {
    $rejected = $false
    try { & $Operation | Out-Null } catch { $rejected = $true }
    Assert-True $rejected $Message
}

try {
    $bridgePath = Join-Path $work 'recovered-bridge.json'
    $dataversePath = Join-Path $work 'existing-dataverse-flow.json'
    $output = Join-Path $work 'candidate.json'
    $graphReference = @{
        api = @{ name = 'shared_webcontents' }
        connection = @{ connectionReferenceLogicalName = 'new_sharedwebcontents_8b646' }
        runtimeSource = 'embedded'
    }
    $bridge = @{
        schemaVersion = '1.0.0.0'
        properties = @{
            retainedProperty = 'synthetic-existing-property'
            connectionReferences = @{ shared_webcontents = $graphReference }
            definition = @{ actions = @{
                Invoke_getSchedule = @{
                    type = 'OpenApiConnection'
                    inputs = @{
                        host = @{
                            operationId = 'InvokeHttp'
                            connectionName = 'shared_webcontents'
                            apiId = '/providers/Microsoft.PowerApps/apis/shared_webcontents'
                        }
                        parameters = @{
                            'request/method' = 'POST'
                            'request/url' = '/v1.0/me/calendar/getSchedule'
                            'request/body' = '{}'
                        }
                    }
                }
            } }
        }
    }
    $dataverse = @{ properties = @{ connectionReferences = @{
        shared_commondataserviceforapps = @{
            api = @{ name = 'shared_commondataserviceforapps' }
            connection = @{ connectionReferenceLogicalName = 'os_sr_avchk_dataverse_cr' }
            runtimeSource = 'embedded'
        }
    } } }
    $bridge | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $bridgePath
    $dataverse | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $dataversePath
    $before = (Get-FileHash -LiteralPath $bridgePath).Hash
    $arguments = @{
        RecoveredBridgeClientDataPath = $bridgePath
        ExistingDataverseFlowPath = $dataversePath
        ApprovedBsoUserIds = @($bso1, $bso2)
        OutputPath = $output
    }
    $result = & $builder @arguments
    $actual = Get-Content -LiteralPath $output -Raw | ConvertFrom-Json -AsHashtable -Depth 100
    $refs = $actual.properties.connectionReferences
    Assert-True ($actual.properties.retainedProperty -ceq 'synthetic-existing-property') 'Existing Flow container changed.'
    Assert-True ($actual.schemaVersion -ceq '1.0.0.0') 'Recovered schema version changed.'
    Assert-True ($refs.shared_webcontents.connection.connectionReferenceLogicalName -ceq 'new_sharedwebcontents_8b646') 'Graph reference changed.'
    Assert-True ($refs.shared_webcontents.runtimeSource -ceq 'embedded') 'Graph must use the existing shared connection.'
    Assert-True ($refs.shared_commondataserviceforapps.runtimeSource -ceq 'invoker') 'Dataverse must execute as invoker.'
    $ids = @($actual.properties.definition.parameters.approvedBsoUserIds.defaultValue)
    Assert-True ($ids.Count -eq 2 -and $ids[0] -ceq $bso1.ToString('D') -and $ids[1] -ceq $bso2.ToString('D')) 'Both approved IDs were not bound.'
    $gate = $actual.properties.definition.actions.Try_request.actions.Runtime_enabled_gate
    Assert-True ($gate.expression -ceq "@and(outputs('Validate_request'), equals(false, true))") 'Candidate enabled the runtime.'
    Assert-True (-not $result.RuntimeEnabled -and -not $result.BindingRuntimeVerified) 'Candidate claims runtime qualification.'
    Assert-True ($result.CandidateSha256 -ceq (Get-FileHash -LiteralPath $output).Hash.ToLowerInvariant()) 'Candidate hash mismatch.'
    Assert-True ((Get-FileHash -LiteralPath $bridgePath).Hash -ceq $before) 'Recovered source was mutated.'

    $bridgeWithDataversePath = Join-Path $work 'recovered-bridge-with-dataverse.json'
    $candidateWithDataversePath = Join-Path $work 'candidate-with-dataverse.json'
    $bridgeDataverseReference = [ordered]@{
        api = @{ name = 'shared_commondataserviceforapps' }
        connection = @{ connectionReferenceLogicalName = 'os_sr_avchk_dataverse_cr' }
        runtimeSource = 'invoker'
        preservedMetadata = 'synthetic-existing-reference-metadata'
    }
    $bridgeWithDataverse = $bridge | ConvertTo-Json -Depth 20 |
        ConvertFrom-Json -AsHashtable -Depth 20
    $bridgeWithDataverse.properties.connectionReferences.shared_commondataserviceforapps =
        $bridgeDataverseReference
    $bridgeWithDataverse | ConvertTo-Json -Depth 20 |
        Set-Content -LiteralPath $bridgeWithDataversePath
    $twoReferenceArguments = $arguments.Clone()
    $twoReferenceArguments.RecoveredBridgeClientDataPath = $bridgeWithDataversePath
    $twoReferenceArguments.OutputPath = $candidateWithDataversePath
    $null = & $builder @twoReferenceArguments
    $candidateWithDataverse = Get-Content -LiteralPath $candidateWithDataversePath -Raw |
        ConvertFrom-Json -AsHashtable -Depth 100
    $retainedDataverseReference =
        $candidateWithDataverse.properties.connectionReferences.shared_commondataserviceforapps
    Assert-True ($retainedDataverseReference.runtimeSource -ceq 'invoker' -and
        $retainedDataverseReference.preservedMetadata -ceq
            'synthetic-existing-reference-metadata') 'Existing Dataverse reference was replaced.'

    Assert-Rejected { & $builder @arguments } 'Existing outputs must not be overwritten.'
    $arguments.OutputPath = Join-Path $work 'duplicate-actor.json'
    $arguments.ApprovedBsoUserIds = @($bso1, $bso1)
    Assert-Rejected { & $builder @arguments } 'Duplicate actors were accepted.'
    $arguments.ApprovedBsoUserIds = @($bso1, $bso2)
    $arguments.OutputPath = Join-Path $root 'blocked-bridge-test-output.json'
    Assert-Rejected { & $builder @arguments } 'Git output was accepted.'
    Assert-True (-not (Test-Path -LiteralPath $arguments.OutputPath)) 'Git output was created.'
    $arguments.OutputPath = Join-Path $work 'wrong-reference.json'
    $bridge.properties.connectionReferences.shared_webcontents.connection.connectionReferenceLogicalName = 'synthetic_wrong_reference'
    $bridge | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $bridgePath
    Assert-Rejected { & $builder @arguments } 'An unapproved Graph reference was accepted.'
    Assert-True (-not (Test-Path -LiteralPath $arguments.OutputPath)) 'Rejected candidate was written.'
    Write-Output 'Scheduling bridge candidate tests passed: container variants, preserved references, two actors, gates and rejection cases.'
} finally {
    Remove-Item -LiteralPath $work -Recurse
}
