#requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '..\scripts\CandidateConsolePr60BaselineCollector.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '..\scripts\CandidateConsoleEnvironmentConfiguration.psm1') -Force

$script:passed = 0
function Assert-Test {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

function New-ConfigurationBytes {
    param(
        [Parameter(Mandatory)][string]$Object,
        [ValidateSet('JSON', 'LEGACY')][string]$Format = 'JSON'
    )
    $source = if ($Format -ceq 'JSON') {
        "(function (global) {`n  `"use strict`";`n  const configuration = $Object;`n  Object.defineProperty(global, `"BsoRsCandidateConsoleConfiguration`", {`n    configurable: false,`n    enumerable: false,`n    writable: false,`n    value: Object.freeze(configuration)`n  });`n})(window);`n"
    } else {
        "(function (global) {`n  `"use strict`";`n  Object.defineProperty(global, `"BsoRsCandidateConsoleConfiguration`", {`n    configurable: false,`n    enumerable: false,`n    writable: false,`n    value: Object.freeze($Object)`n  });`n})(window);`n"
    }
    [Text.UTF8Encoding]::new($false).GetBytes($source)
}

$requiredJson = '{"mode":"DEV","environmentId":"00000000-0000-0000-0000-000000000101","organizationId":"00000000-0000-0000-0000-000000000102","organizationUrl":"https://synthetic.invalid","candidateCoreEnabled":true,"syntheticDataOnly":true,"normalModeEnabled":false,"devDirectWriteFallbackEnabled":false,"diagnosticsMode":"OFF"}'
$legacyObject = '{mode:"DEV",environmentId:"00000000-0000-0000-0000-000000000101",organizationId:"00000000-0000-0000-0000-000000000102",organizationUrl:"https://synthetic.invalid",candidateCoreEnabled:true,syntheticDataOnly:true,candidateOperationMode:"SingleUserDev",normalModeEnabled:false,devDirectWriteFallbackEnabled:false,diagnosticsMode:"OFF",availabilityEnabled:false,}'
$expected = @{
    ExpectedEnvironmentId = '00000000-0000-0000-0000-000000000101'
    ExpectedOrganizationId = '00000000-0000-0000-0000-000000000102'
    ExpectedOrganizationUrl = 'https://synthetic.invalid'
}

$generated = ConvertFrom-BsoRsCandidateConsoleConfiguration `
    -Bytes (New-ConfigurationBytes -Object $requiredJson) @expected
Assert-Test ($generated.mode -ceq 'DEV' -and
    $generated.PSObject.Properties.Name -notcontains 'candidateOperationMode' -and
    $generated.PSObject.Properties.Name -notcontains 'availabilityEnabled') `
    'Accept generator JSON without injecting optional defaults'

$legacy = ConvertFrom-BsoRsCandidateConsoleConfiguration `
    -Bytes (New-ConfigurationBytes -Object $legacyObject -Format LEGACY) @expected
Assert-Test ($legacy.candidateOperationMode -ceq 'SingleUserDev' -and
    $legacy.availabilityEnabled -eq $false) `
    'Accept legacy frozen object with optional disabled availability'

$normalJson = $requiredJson.Replace('"normalModeEnabled":false', '"normalModeEnabled":true')
$normalJson = $normalJson.TrimEnd('}') + ',"candidateOperationMode":"SingleUserDev"}'
$normal = ConvertFrom-BsoRsCandidateConsoleConfiguration `
    -Bytes (New-ConfigurationBytes -Object $normalJson) @expected
Assert-Test ($normal.normalModeEnabled -and
    $normal.candidateOperationMode -ceq 'SingleUserDev') `
    'Accept explicitly authorized NORMAL mode only in valid DEV SingleUserDev configuration'

function Assert-ConfigurationRejected {
    param(
        [Parameter(Mandatory)][byte[]]$Bytes,
        [Parameter(Mandatory)][string]$Name,
        [hashtable]$Target = @{}
    )
    try {
        ConvertFrom-BsoRsCandidateConsoleConfiguration -Bytes $Bytes @Target | Out-Null
        return $false
    } catch {
        return $_.Exception.Message -ceq 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID' -or
            $_.Exception.Message -ceq 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_TARGET_MISMATCH'
    }
}

$unknown = $requiredJson.TrimEnd('}') + ',"unexpected":"private-value"}'
Assert-Test (Assert-ConfigurationRejected (New-ConfigurationBytes $unknown) 'unknown field') `
    'Reject unknown JSON fields'
try {
    ConvertFrom-BsoRsCandidateConsoleConfiguration -Bytes (New-ConfigurationBytes $unknown) | Out-Null
    throw 'FAIL: unknown field was accepted'
} catch {
    $safe = Get-BsoRsCandidateConsoleConfigurationFailureDiagnostic -Exception $_.Exception
    $serialized = ConvertTo-Json -InputObject $safe -Depth 10 -Compress
    Assert-Test ($safe.unexpectedFieldCount -eq 1 -and $serialized -notmatch 'private-value') `
        'Report unknown-field count without disclosing its name or value'
}

$duplicate = $requiredJson.Replace('"mode":"DEV"', '"mode":"DEV","Mode":"DEV"')
Assert-Test (Assert-ConfigurationRejected (New-ConfigurationBytes $duplicate) 'duplicate') `
    'Reject duplicate fields regardless of casing'

$wrongType = $requiredJson.Replace('"candidateCoreEnabled":true', '"candidateCoreEnabled":"true"')
Assert-Test (Assert-ConfigurationRejected (New-ConfigurationBytes $wrongType) 'wrong type') `
    'Reject string values for boolean fields'

$trailingJson = $requiredJson.TrimEnd('}') + ',}'
Assert-Test (Assert-ConfigurationRejected (New-ConfigurationBytes $trailingJson) 'JSON trailing comma') `
    'Reject JavaScript trailing commas in generated JSON'

$unsafeUrl = $requiredJson.Replace('https://synthetic.invalid', '******synthetic.invalid/private')
try {
    ConvertFrom-BsoRsCandidateConsoleConfiguration -Bytes (New-ConfigurationBytes $unsafeUrl) | Out-Null
    throw 'FAIL: unsafe organization URL was accepted'
} catch {
    $safe = Get-BsoRsCandidateConsoleConfigurationFailureDiagnostic -Exception $_.Exception
    $serialized = ConvertTo-Json -InputObject $safe -Depth 10 -Compress
    Assert-Test ($_.Exception.Message -ceq 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID' -and
        $serialized -notmatch 'secret|synthetic\.invalid|private') `
        'Reject unsafe URL without exposing configuration values in diagnostics'
}

$diagnosticRoot = Join-Path ([IO.Path]::GetTempPath()) "pr60-config-diagnostic-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($diagnosticRoot)
try {
    $diagnosticException = $null
    try {
        ConvertFrom-BsoRsCandidateConsoleConfiguration `
            -Bytes (New-ConfigurationBytes $unsafeUrl) | Out-Null
    } catch {
        $diagnosticException = $_.Exception
    }
    $currentBytes = [Text.UTF8Encoding]::new($false).GetBytes('synthetic current content')
    $publishedBytes = [Text.UTF8Encoding]::new($false).GetBytes('synthetic published content')
    $servedBytes = [Text.UTF8Encoding]::new($false).GetBytes('synthetic served content')
    & (Get-Module CandidateConsolePr60BaselineCollector) {
        param($Output, $Root, $Exception, $Current, $Published, $Served)
        $state = [pscustomobject]@{
            CurrentStatusCode = 200
            CurrentBytes = $Current
            CurrentHash = Get-Pr60Sha256 $Current
            PublishedStatusCode = 200
            PublishedBytes = $Published
            PublishedHash = Get-Pr60Sha256 $Published
        }
        Write-Pr60ConfigurationFailureDiagnostic `
            -OutputDirectory $Output `
            -RepositoryRoot $Root `
            -ProfileHash ('a' * 64) `
            -StageInventoryHash ('b' * 64) `
            -State $state `
            -ServedResponse ([pscustomobject]@{ StatusCode = 200 }) `
            -ServedBytes $Served `
            -Exception $Exception
    } (Join-Path $diagnosticRoot 'evidence') $PSScriptRoot $diagnosticException `
        $currentBytes $publishedBytes $servedBytes
    $diagnosticPath = Join-Path $diagnosticRoot 'evidence.configuration-diagnostic.json'
    $diagnostic = Get-Content -LiteralPath $diagnosticPath -Raw | ConvertFrom-Json
    $diagnosticText = Get-Content -LiteralPath $diagnosticPath -Raw
    Assert-Test ($diagnostic.classification -ceq 'LOCAL_DIAGNOSTIC_ONLY_NOT_EVIDENCE' -and
        $diagnostic.deploymentEligible -eq $false -and
        $diagnostic.applyAuthorized -eq $false -and
        $diagnosticText -notmatch 'synthetic\.invalid|private|environmentId.*00000000|current content') `
        'Write bounded non-evidence configuration diagnostics without values or target details'
} finally {
    Remove-Item -LiteralPath $diagnosticRoot -Recurse -Force
}

$availabilityEnabled = $requiredJson.TrimEnd('}') + ',"availabilityEnabled":true}'
Assert-Test (Assert-ConfigurationRejected (New-ConfigurationBytes $availabilityEnabled) 'availability') `
    'Reject accidental availability enablement'

$invalidNormalMode = $requiredJson.Replace('"normalModeEnabled":false', '"normalModeEnabled":true')
Assert-Test (Assert-ConfigurationRejected (New-ConfigurationBytes $invalidNormalMode) 'NORMAL policy') `
    'Reject NORMAL mode unless explicitly bound to approved SingleUserDev DEV policy'

$invalidSingleUser = $legacyObject.Replace('mode:"DEV"', 'mode:"TEST"')
Assert-Test (Assert-ConfigurationRejected `
    (New-ConfigurationBytes -Object $invalidSingleUser -Format LEGACY) 'SingleUserDev policy') `
    'Reject SingleUserDev outside DEV'

try {
    ConvertFrom-BsoRsCandidateConsoleConfiguration `
        -Bytes (New-ConfigurationBytes $requiredJson) `
        -ExpectedEnvironmentId '00000000-0000-0000-0000-000000000201' `
        -ExpectedOrganizationId $expected.ExpectedOrganizationId `
        -ExpectedOrganizationUrl $expected.ExpectedOrganizationUrl | Out-Null
    throw 'FAIL: mismatched target was accepted'
} catch {
    Assert-Test ($_.Exception.Message -ceq 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_TARGET_MISMATCH') `
        'Bind normalized configuration to exact target identifiers'
}

$injected = [Text.UTF8Encoding]::new($false).GetBytes(
    '(function (global) { global.configuration = {}; })(window);'
)
Assert-Test (Assert-ConfigurationRejected $injected 'unsupported wrapper') `
    'Reject executable or unsupported wrappers without evaluation'

Write-Output "Candidate Console environment configuration tests passed: $script:passed"
