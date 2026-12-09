#requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path $PSScriptRoot -Parent
$updaterPath = Join-Path $root 'scripts\Update-BsoRsCandidatePluginPackage.ps1'
$manifest = Get-Content -LiteralPath (Join-Path $root 'docs\RELEASE_INPUT_MANIFEST.json') -Raw | ConvertFrom-Json
$packagePath = Join-Path $root 'solutions\pluginpackages\os_sr_cact_pkg\package\os_sr_cact_pkg.nupkg'
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) "bso-package-updater-tests-$([Guid]::NewGuid().ToString('N'))"
$passed = 0

function Assert-Test {
    param([Parameter(Mandatory)][bool]$Condition, [Parameter(Mandatory)][string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

function Get-TestSha256 {
    param([Parameter(Mandatory)][string]$Value)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
        [Text.Encoding]::UTF8.GetBytes($Value.ToLowerInvariant())
    )).ToLowerInvariant()
}

$planJournal = Join-Path $temporaryRoot 'plan-only-journal.json'
try {
. $updaterPath -Mode Plan -TargetProfile TEST `
    -OrganizationUrl 'https://test.invalid' `
    -ExpectedEnvironmentId '11111111-1111-4111-8111-111111111111' `
    -ExpectedOrganizationId '22222222-2222-4222-8222-222222222222' `
    -ArtifactPath $packagePath `
    -ExpectedPackageSha256 $manifest.candidateCore.packageSha256 `
    -ExpectedPackageUniqueName $manifest.candidateCore.packageUniqueName `
    -ExpectedHandlerTypeName $manifest.candidateCore.customApiHandlerTypeName `
    -JournalPath $planJournal | Out-Null

$plan = & $updaterPath -Mode Plan -TargetProfile TEST `
    -OrganizationUrl 'https://test.invalid' `
    -ExpectedEnvironmentId '11111111-1111-4111-8111-111111111111' `
    -ExpectedOrganizationId '22222222-2222-4222-8222-222222222222' `
    -ArtifactPath $packagePath `
    -ExpectedPackageSha256 $manifest.candidateCore.packageSha256 `
    -ExpectedPackageUniqueName $manifest.candidateCore.packageUniqueName `
    -ExpectedHandlerTypeName $manifest.candidateCore.customApiHandlerTypeName `
    -JournalPath $planJournal
$packageHash = (Get-FileHash -LiteralPath $packagePath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-Test ($plan.Result -ceq 'PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED' -and
    $plan.PackageSha256 -ceq $packageHash -and $plan.NetworkOperations -eq 0 -and
    $plan.MaximumDispatchCount -eq 1 -and $plan.AutomaticRetries -eq 0 -and
    -not $plan.JournalWritten -and -not (Test-Path -LiteralPath $planJournal)) `
    'Plan validates the real pinned package without network or journal writes'
$fixedPackageEntries = @(
    '[Content_Types].xml',
    '_rels/.rels',
    'lib/net462/os_sr_cact.dll',
    'os_sr_cact_pkg.nuspec'
)
$legacyMetadataEntries = @($fixedPackageEntries + 'package/services/metadata/core-properties/nuget.psmdcp')
$generatedMetadataEntries = @($fixedPackageEntries +
    'package/services/metadata/core-properties/0123456789abcdef0123456789abcdef.psmdcp')
$invalidMetadataEntries = @($fixedPackageEntries + 'package/services/metadata/core-properties/invalid.psmdcp')
$duplicateMetadataEntries = @($fixedPackageEntries +
    'package/services/metadata/core-properties/nuget.psmdcp',
    'package/services/metadata/core-properties/0123456789abcdef0123456789abcdef.psmdcp')
Assert-Test ((Test-PackageEntryContract -Entries $legacyMetadataEntries) -and
    (Test-PackageEntryContract -Entries $generatedMetadataEntries)) `
    'Package validation accepts the fixed and NuGet-generated metadata resource names'
Assert-Test ((-not (Test-PackageEntryContract -Entries $invalidMetadataEntries)) -and
    (-not (Test-PackageEntryContract -Entries $duplicateMetadataEntries))) `
    'Package validation rejects malformed or duplicate core-properties metadata resources'

$devPlan = & $updaterPath -Mode Plan -TargetProfile DEV `
    -DevelopmentSourceAheadOfFrozenRelease `
    -ExpectedEnvironmentDisplayName 'VN LMV IT' `
    -OrganizationUrl 'https://test.invalid' `
    -ExpectedEnvironmentId '11111111-1111-4111-8111-111111111111' `
    -ExpectedOrganizationId '22222222-2222-4222-8222-222222222222' `
    -ArtifactPath $packagePath `
    -ExpectedPackageSha256 $manifest.candidateCore.packageSha256 `
    -ExpectedAssemblySha256 $manifest.candidateCore.embeddedAssemblySha256 `
    -ExpectedPackageUniqueName $manifest.candidateCore.packageUniqueName `
    -ExpectedHandlerTypeName $manifest.candidateCore.customApiHandlerTypeName `
    -JournalPath $planJournal
Assert-Test ($devPlan.Result -ceq 'PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED' -and
    $devPlan.NetworkOperations -eq 0 -and $devPlan.DispatchCount -eq 0 -and
    -not $devPlan.JournalWritten) `
    'Explicit DEV source-ahead planning remains offline and cannot dispatch'

$devMissingOptIn = & $updaterPath -Mode Plan -TargetProfile DEV `
    -ExpectedEnvironmentDisplayName 'VN LMV IT' `
    -OrganizationUrl 'https://test.invalid' `
    -ExpectedEnvironmentId '11111111-1111-4111-8111-111111111111' `
    -ExpectedOrganizationId '22222222-2222-4222-8222-222222222222' `
    -ArtifactPath $packagePath `
    -ExpectedPackageSha256 $manifest.candidateCore.packageSha256 `
    -ExpectedAssemblySha256 $manifest.candidateCore.embeddedAssemblySha256 `
    -ExpectedPackageUniqueName $manifest.candidateCore.packageUniqueName `
    -ExpectedHandlerTypeName $manifest.candidateCore.customApiHandlerTypeName `
    -JournalPath $planJournal
Assert-Test ($devMissingOptIn.FailureCode -ceq 'PACKAGE_DEVELOPMENT_SOURCE_AUTHORIZATION_REQUIRED' -and
    $devMissingOptIn.NetworkOperations -eq 0) `
    'DEV source-ahead deployment is blocked without explicit recovery-only opt-in'

$expectedBsoPrivileges = Get-RolePrivilegeMapFromXml `
    -Path (Join-Path $root 'solutions\Roles\BSO-RS Support - BSO.xml') `
    -ExpectedRoleName 'BSO-RS Support - BSO'
$expectedReferencePrivileges = Get-RolePrivilegeMapFromXml `
    -Path (Join-Path $root 'solutions\Roles\BSO-RS Support - Reference Admin.xml') `
    -ExpectedRoleName 'BSO-RS Support - Reference Admin'
Assert-Test ($expectedBsoPrivileges.Count -eq 60 -and
    $expectedReferencePrivileges.Count -eq 20 -and
    -not ($expectedBsoPrivileges.ContainsKey('prvCreateos_sr_cand')) -and
    -not ($expectedBsoPrivileges.ContainsKey('prvWriteos_sr_cand'))) `
    'Local security baselines retain denied BSO direct-write privileges and bounded Reference Admin scope'
$alteredBsoPrivileges = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
foreach ($key in $expectedBsoPrivileges.Keys) { $alteredBsoPrivileges.Add($key, $expectedBsoPrivileges[$key]) }
$alteredBsoPrivileges['prvReados_sr_cand'] = 'Local'
Assert-Test ((Test-RolePrivilegeMapEqual -Expected $expectedBsoPrivileges -Actual $expectedBsoPrivileges) -and
    -not (Test-RolePrivilegeMapEqual -Expected $expectedBsoPrivileges -Actual $alteredBsoPrivileges)) `
    'Role definition reconciliation detects privilege-depth drift'

$badHash = & $updaterPath -Mode Plan -TargetProfile TEST `
    -OrganizationUrl 'https://test.invalid' `
    -ExpectedEnvironmentId '11111111-1111-4111-8111-111111111111' `
    -ExpectedOrganizationId '22222222-2222-4222-8222-222222222222' `
    -ArtifactPath $packagePath `
    -ExpectedPackageSha256 ('0' * 64) `
    -ExpectedPackageUniqueName $manifest.candidateCore.packageUniqueName `
    -ExpectedHandlerTypeName $manifest.candidateCore.customApiHandlerTypeName `
    -JournalPath $planJournal
Assert-Test ($badHash.Result -ceq 'DEPLOYMENT_NOT_DISPATCHED' -and
    $badHash.FailureCode -ceq 'PACKAGE_ARTIFACT_VALIDATION_FAILED' -and
    $badHash.NetworkOperations -eq 0) 'Artifact hash mismatch fails closed before dispatch'

$argumentPath = Join-Path $temporaryRoot 'cache with spaces\os_sr_cact_pkg.nupkg'
$arguments = New-PacPluginPushArguments -NormalizedOrganizationUrl 'https://test.invalid' `
    -ExistingPackageId '33333333-3333-4333-8333-333333333333' -PackageFile $argumentPath
Assert-Test ($arguments.Count -eq 12 -and $arguments[0] -ceq 'plugin' -and
    $arguments[1] -ceq 'push' -and $arguments[2] -ceq '--environment' -and
    $arguments[3] -ceq 'https://test.invalid' -and $arguments[4] -ceq '--pluginId' -and
    $arguments[6] -ceq '--pluginFile' -and $arguments[7] -ceq [IO.Path]::GetFullPath($argumentPath) -and
    $arguments[8] -ceq '--type' -and $arguments[9] -ceq 'Nuget' -and
    $arguments[10] -ceq '--configuration' -and $arguments[11] -ceq 'Release') `
    'PAC arguments remain separate values when the artifact path contains spaces'

$packageId = '33333333-3333-4333-8333-333333333333'
$packageRow = [pscustomobject]@{
    uniquename = 'os_sr_cact_pkg'
    name = 'os_sr_cact_pkg'
    version = '1.0.0'
    pluginpackageid = $packageId
}
Assert-Test ((Resolve-PackageMatch -Rows @($packageRow) -UniqueName 'os_sr_cact_pkg').pluginpackageid -ceq $packageId) `
    'Package lookup accepts exactly one matching existing record'
$ambiguousPackageResult = $null
try {
    Resolve-PackageMatch -Rows @($packageRow, $packageRow) -UniqueName 'os_sr_cact_pkg' | Out-Null
} catch { $ambiguousPackageResult = $_.Exception.Message }
Assert-Test ($ambiguousPackageResult -ceq 'PACKAGE_IDENTITY_AMBIGUOUS') `
    'Package lookup rejects duplicate existing records'

$legacyTopology = [pscustomobject]@{
    OneExistingPackage = $true
    ExpectedPluginTypeSetExact = $true
    PackageAssemblyLinked = $true
    RegisteredPackageVersionUnchanged = $true
    ExpectedHandlerPackageBacked = $true
    CustomApiMetadataUnchanged = $true
    LegacyAssemblyUntouched = $true
    AllProtectCandidateCoreStepsInactive = $true
    ProtectCandidateCoreStepCount = 49
    NoActiveLegacyHandlers = $true
    NoActiveCandidateCoreProfilerWrappers = $true
    PluginTraceLogOff = $true
    NoNewPluginPackage = $true
}
$legacyPreflightResult = $null
try { Assert-PreflightTopology -Snapshot $legacyTopology; $legacyPreflightResult = 'PASS' }
catch { $legacyPreflightResult = $_.Exception.Message }
Assert-Test ($legacyPreflightResult -ceq 'PASS') `
    'Legacy guard topology is gated by inactivity, not a fixed 62-step count'
$legacyTopology.ExpectedPluginTypeSetExact = $false
$wrongTypeSetPreflight = $null
try { Assert-PreflightTopology -Snapshot $legacyTopology; $wrongTypeSetPreflight = 'PASS' }
catch { $wrongTypeSetPreflight = $_.Exception.Message }
$legacyTopology.ExpectedPluginTypeSetExact = $true
$legacyTopology.RegisteredPackageVersionUnchanged = $false
$wrongPackageVersionPreflight = $null
try { Assert-PreflightTopology -Snapshot $legacyTopology; $wrongPackageVersionPreflight = 'PASS' }
catch { $wrongPackageVersionPreflight = $_.Exception.Message }
$legacyTopology.RegisteredPackageVersionUnchanged = $true
Assert-Test ($wrongTypeSetPreflight -ceq 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' -and
    $wrongPackageVersionPreflight -ceq 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED') `
    'Preflight rejects plugin-type and registered-package-version drift'
$legacyTopology.NoActiveLegacyHandlers = $false
$activeLegacyPreflight = $null
try { Assert-PreflightTopology -Snapshot $legacyTopology; $activeLegacyPreflight = 'PASS' }
catch { $activeLegacyPreflight = $_.Exception.Message }
Assert-Test ($activeLegacyPreflight -ceq 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED') `
    'Unexpected active signed rollback handler blocks the preflight'

Assert-Test ((Get-PacPushClassification -ProcessStarted $false -ExitCode -1 `
    -StandardOutput '' -StandardError '') -ceq 'NOT_DISPATCHED') `
    'Unstarted PAC process is classified as not dispatched'
Assert-Test ((Get-PacPushClassification -ProcessStarted $true -ExitCode 0 `
    -StandardOutput 'Plugin package updated successfully' -StandardError '') -ceq 'PAC_SUCCESS_REPORTED') `
    'PAC success requires a successful exit and package success output'
Assert-Test ((Get-PacPushClassification -ProcessStarted $true -ExitCode 2 `
    -StandardOutput '' -StandardError 'Error: unknown command') -ceq 'PAC_CLEAR_COMMAND_REJECTION') `
    'Clear PAC command rejection is not treated as an ambiguous update'
Assert-Test ((Get-PacPushClassification -ProcessStarted $true -ExitCode 0 `
    -StandardOutput '' -StandardError '') -ceq 'PAC_RESULT_AMBIGUOUS') `
    'Uninformative PAC success remains ambiguous'

$before = [pscustomobject]@{
    PackageId = $packageId
    PackageIdFingerprint = Get-TestSha256 $packageId
    PackageCount = 4
    AssemblyId = '44444444-4444-4444-8444-444444444444'
    HandlerTypeId = '55555555-5555-4555-8555-555555555555'
    LegacyAssemblyId = '66666666-6666-4666-8666-666666666666'
    ApiMetadataSha256 = 'a' * 64
    LegacyAssemblySha256 = 'b' * 64
}
$beforeJournal = [ordered]@{
    packageRecordIdentitySha256 = $before.PackageIdFingerprint
    packageAssemblyIdentitySha256 = Get-TestSha256 $before.AssemblyId
    handlerTypeIdentitySha256 = Get-TestSha256 $before.HandlerTypeId
    apiMetadataSha256 = $before.ApiMetadataSha256
    legacyAssemblyIdentitySha256 = Get-TestSha256 $before.LegacyAssemblyId
    legacyAssemblySha256 = $before.LegacyAssemblySha256
    packageCount = $before.PackageCount
    predicates = [ordered]@{}
}
$after = [pscustomobject]@{
    PackageIdFingerprint = $before.PackageIdFingerprint
    AssemblyId = $before.AssemblyId
    HandlerTypeId = $before.HandlerTypeId
    LegacyAssemblyId = $before.LegacyAssemblyId
    PackageCount = $before.PackageCount
    ApiMetadataSha256 = $before.ApiMetadataSha256
    LegacyAssemblySha256 = $before.LegacyAssemblySha256
    ExpectedPluginTypeSetExact = $true
    OneExistingPackage = $true
    SamePackageRecord = $true
    PackageAssemblyLinked = $true
    SamePackageAssembly = $true
    ExpectedHandlerPackageBacked = $true
    SameHandlerType = $true
    CustomApiMetadataUnchanged = $true
    LegacyAssemblyUntouched = $true
    AllProtectCandidateCoreStepsInactive = $true
    NoActiveLegacyHandlers = $true
    NoActiveCandidateCoreProfilerWrappers = $true
    PluginTraceLogOff = $true
    NoNewPluginPackage = $true
    RegisteredPackageVersionUnchanged = $true
    AssemblyVersionUpdated = $true
    ModifiedOnAdvanced = $false
    ServerPackageBytesAvailable = $false
}
Assert-Test (Test-SnapshotEquivalent -Before $before -After $after) `
    'Live snapshots reconcile package, assembly, handler, API, legacy, and safety predicates'
Assert-Test (Test-SnapshotEquivalent -Before $beforeJournal -After $after) `
    'Persisted sanitized fingerprints support restart reconciliation without raw record IDs'
$after.LegacyAssemblyId = '77777777-7777-4777-8777-777777777777'
Assert-Test (-not (Test-SnapshotEquivalent -Before $beforeJournal -After $after)) `
    'Restart reconciliation rejects a changed legacy assembly identity'
$after.LegacyAssemblyId = $before.LegacyAssemblyId

New-Item -ItemType Directory -Path $temporaryRoot -Force | Out-Null
$apiParameterId = '33333333-3333-4333-8333-333333333333'
$apiPlanPath = Join-Path $temporaryRoot 'approved-profile-mask-api-plan.json'
$maskContract = @((Get-Content -LiteralPath (Join-Path $root 'docs\PHASE_3C_API_CONTRACT.json') -Raw |
    ConvertFrom-Json).inputs | Where-Object name -CEQ 'ProfileFieldMask')
$apiPlan = [ordered]@{
    EnvironmentName = 'VN LMV IT'
    OrganizationUrl = 'https://test.invalid'
    ExpectedEnvironmentId = '11111111-1111-4111-8111-111111111111'
    ExpectedOrganizationId = '22222222-2222-4222-8222-222222222222'
    SolutionUniqueName = $manifest.solution.uniqueName
    ApiUniqueName = 'os_sr_cact'
    ApiId = '44444444-4444-4444-8444-444444444444'
    ExpectedMissingNames = @('ProfileFieldMask')
    AutomaticRetries = 0
    MaximumPostDispatches = 1
    Writes = @([ordered]@{
        Id = $apiParameterId
        Name = 'ProfileFieldMask'
        Type = [int]$maskContract[0].type
        IsOptional = [bool]$maskContract[0].optional
        Body = [ordered]@{
            customapirequestparameterid = $apiParameterId
            uniquename = 'ProfileFieldMask'
            type = [int]$maskContract[0].type
            isoptional = [bool]$maskContract[0].optional
        }
    })
}
$apiPlan | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $apiPlanPath
$ExpectedDevelopmentApiPlanPath = $apiPlanPath
$ExpectedDevelopmentApiPlanSha256 = (Get-FileHash -LiteralPath $apiPlanPath -Algorithm SHA256).Hash.ToLowerInvariant()
$apiPlanReadback = Get-ApprovedDevelopmentApiParameterPlan -Baseline ([pscustomobject]@{
    Api = [pscustomobject]@{ customapiid = $apiPlan.ApiId }
})
Assert-Test ($apiPlanReadback.Writes.Count -eq 1 -and
    $apiPlanReadback.Writes[0].Name -ceq 'ProfileFieldMask') `
    'DEV package gate accepts only a hash-pinned single ProfileFieldMask API plan'
$baselineMembershipLines = @(
    '60|aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa|0',
    '1|bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb|0'
)
$addedMaskMembership = '61|33333333-3333-4333-8333-333333333333|0'
Assert-Test (Test-ApprovedDevelopmentMembershipDelta -BaselineLines $baselineMembershipLines `
    -CurrentLines @($baselineMembershipLines + $addedMaskMembership) `
    -ApiParameterId $apiParameterId -ApiParameterPresent $true) `
    'DEV package gate permits the exact plan-pinned API parameter membership delta'
Assert-Test (-not (Test-ApprovedDevelopmentMembershipDelta -BaselineLines $baselineMembershipLines `
    -CurrentLines @($baselineMembershipLines + '61|55555555-5555-4555-8555-555555555555|0') `
    -ApiParameterId $apiParameterId -ApiParameterPresent $true) -and
    -not (Test-ApprovedDevelopmentMembershipDelta -BaselineLines $baselineMembershipLines `
        -CurrentLines @($baselineMembershipLines | Select-Object -First 1) `
        -ApiParameterId $apiParameterId -ApiParameterPresent $false)) `
    'DEV package gate rejects unrelated membership additions and missing baseline members'
$ExpectedDevelopmentApiPlanSha256 = ('0' * 64)
$invalidApiPlanFailure = $null
try {
    Get-ApprovedDevelopmentApiParameterPlan -Baseline ([pscustomobject]@{
        Api = [pscustomobject]@{ customapiid = $apiPlan.ApiId }
    }) | Out-Null
} catch { $invalidApiPlanFailure = $_.Exception.Message }
Assert-Test ($invalidApiPlanFailure -ceq 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED') `
    'DEV package gate rejects a changed API plan fingerprint'
Assert-Test ((Test-HasFileStoreSourceLabel -Labels @('File Store', 'File Store')) -and
    -not (Test-HasFileStoreSourceLabel -Labels @('Database'))) `
    'Package assembly source check accepts duplicate localized File Store labels only'
$profilerTypeId = '55555555-5555-4555-8555-555555555555'
$unrelatedProfilerStep = [pscustomobject]@{
    name = "CustomApi 'msdyn_ContentGenerationSemanticProfiler' implementation"
    _eventhandler_value = $profilerTypeId
}
$candidateProfilerStep = [pscustomobject]@{
    name = "CustomApi 'os_sr_cact' implementation"
    _eventhandler_value = $profilerTypeId
}
Assert-Test (-not (Test-IsCandidateCoreProfilerStep -Step $unrelatedProfilerStep `
        -ProfilerTypeIds @($profilerTypeId)) -and
    (Test-IsCandidateCoreProfilerStep -Step $candidateProfilerStep `
        -ProfilerTypeIds @($profilerTypeId))) `
    'Profiler safety gate is scoped to Candidate Core rather than unrelated platform plugins'
$originalUriGet = (Get-Item Function:\Invoke-DataverseUriGet).ScriptBlock
try {
    Set-Item Function:\Invoke-DataverseUriGet -Value {
        [pscustomobject]@{ value = @([pscustomobject]@{ id = 'synthetic-row' }) }
    }
    $script:ApiRoot = 'https://org.invalid/api/data/v9.2/'
    $rowsWithoutNextLink = @(Get-DataverseRows -Path 'syntheticrows')
    Assert-Test ($rowsWithoutNextLink.Count -eq 1 -and $rowsWithoutNextLink[0].id -ceq 'synthetic-row') `
        'Read-only paging accepts a single-page response without an optional nextLink'
} finally {
    Set-Item Function:\Invoke-DataverseUriGet -Value $originalUriGet
}

$successJournalPath = Join-Path $temporaryRoot 'success.json'
$successJournal = New-PackageUpdaterJournal -Profile TEST -UniqueName 'os_sr_cact_pkg' `
    -ArtifactSha256 $packageHash -EnvironmentId '11111111-1111-4111-8111-111111111111' `
    -OrganizationId '22222222-2222-4222-8222-222222222222'
$successJournal.packageRecordIdentitySha256 = $before.PackageIdFingerprint
$successJournal.preflightTopology = $beforeJournal
$script:SnapshotForReconcile = $after
$script:DispatchCount = 0
$script:ReadRequestCount = 2
$dispatchCalls = 0
$reconcileCalls = 0
$successState = Invoke-OneShotDispatchStateMachine -Path $successJournalPath -Journal $successJournal `
    -Dispatch {
        $script:DispatchCount++
        $script:dispatchCalls++
        [pscustomobject]@{ Classification = 'PAC_SUCCESS_REPORTED' }
    } -Reconcile {
        $script:reconcileCalls++
        $script:SnapshotForReconcile
    }
$savedSuccess = Get-Content -LiteralPath $successJournalPath -Raw | ConvertFrom-Json
Assert-Test ($successState.Result -ceq 'DEPLOYMENT_CONFIRMED' -and
    $successState.DispatchCount -eq 1 -and $successState.RetryCount -eq 0 -and
    $successState.NetworkOperations -eq 3 -and $script:dispatchCalls -eq 1 -and
    $script:reconcileCalls -eq 1 -and $savedSuccess.dispatchState -ceq 'RECONCILED') `
    'One reserved dispatch reconciles once and confirms only an equivalent topology'
Assert-Test (-not ($savedSuccess | ConvertTo-Json -Depth 20 | Select-String -Quiet $packageId)) `
    'Dispatch journal stores no raw package record identity'
Assert-Test (-not ($savedSuccess | ConvertTo-Json -Depth 20 | Select-String -Quiet '11111111-1111-4111-8111-111111111111|22222222-2222-4222-8222-222222222222')) `
    'Dispatch journal stores no target environment or organization identifiers'

$ambiguousJournalPath = Join-Path $temporaryRoot 'ambiguous.json'
$ambiguousJournal = New-PackageUpdaterJournal -Profile TEST -UniqueName 'os_sr_cact_pkg' `
    -ArtifactSha256 $packageHash -EnvironmentId '11111111-1111-4111-8111-111111111111' `
    -OrganizationId '22222222-2222-4222-8222-222222222222'
$ambiguousJournal.packageRecordIdentitySha256 = $before.PackageIdFingerprint
$ambiguousJournal.preflightTopology = $beforeJournal
$script:DispatchCount = 0
$reconcileCalls = 0
$ambiguousState = Invoke-OneShotDispatchStateMachine -Path $ambiguousJournalPath -Journal $ambiguousJournal `
    -Dispatch {
        $script:DispatchCount++
        [pscustomobject]@{ Classification = 'PAC_RESULT_AMBIGUOUS' }
    } -Reconcile { throw 'must not run' }
$savedAmbiguous = Get-Content -LiteralPath $ambiguousJournalPath -Raw | ConvertFrom-Json
Assert-Test ($ambiguousState.Result -ceq 'DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION' -and
    $savedAmbiguous.dispatchState -ceq 'OUTCOME_AMBIGUOUS' -and
    $script:reconcileCalls -eq 0 -and -not (Test-JournalCanReserveDispatch -Journal $savedAmbiguous)) `
    'Ambiguous dispatch is never resent or reconciled inline'
Assert-ReconcileJournal -Journal $savedAmbiguous
Assert-Test ($savedAmbiguous.targetEnvironmentIdentitySha256 -ceq
    (Get-TargetIdentityFingerprint -Identifier $ExpectedEnvironmentId) -and
    $savedAmbiguous.targetOrganizationIdentitySha256 -ceq
        (Get-TargetIdentityFingerprint -Identifier $ExpectedOrganizationId)) `
    'Journal target binding uses one-way identity fingerprints'
$reservedJournal = $savedAmbiguous | ConvertTo-Json -Depth 20 | ConvertFrom-Json
$reservedJournal.dispatchState = 'DISPATCH_RESERVED'
Assert-ReconcileJournal -Journal $reservedJournal
$wrongTargetJournal = $savedAmbiguous | ConvertTo-Json -Depth 20 | ConvertFrom-Json
$wrongTargetJournal.targetEnvironmentIdentitySha256 = 'f' * 64
$wrongTargetFailure = $null
try { Assert-ReconcileJournal -Journal $wrongTargetJournal }
catch { $wrongTargetFailure = $_.Exception.Message }
Assert-Test ($wrongTargetFailure -ceq 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE') `
    'Reconciliation rejects a journal bound to a different target before any live reads'
$reusedJournalFailure = $null
try {
    Invoke-OneShotDispatchStateMachine -Path $ambiguousJournalPath -Journal $ambiguousJournal `
        -Dispatch { throw 'must not run' } -Reconcile { throw 'must not run' } | Out-Null
} catch { $reusedJournalFailure = $_.Exception.Message }
Assert-Test ($reusedJournalFailure -ceq 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS') `
    'Existing one-shot journal prevents dispatch reuse'

$interruptedJournalPath = Join-Path $temporaryRoot 'interrupted-configuration-apply.json'
$interruptedJournal = New-PackageUpdaterJournal -Profile PROD -UniqueName 'os_sr_cact_pkg' `
    -ArtifactSha256 $manifest.candidateCore.packageSha256 -EnvironmentId $ExpectedEnvironmentId `
    -OrganizationId $ExpectedOrganizationId
$interruptedJournal.packageRecordIdentitySha256 = $before.PackageIdFingerprint
$interruptedJournal.preflightTopology = $beforeJournal
$interruptedJournal.normalBusinessConfiguration = [ordered]@{
    previousValueProtected = Protect-LocalConfigurationValue -Value `
        "v1|enabled=true|organizationId=$ExpectedOrganizationId"
    previousValueSha256 = Get-Sha256FromBytes -Bytes (
        [Text.Encoding]::UTF8.GetBytes("v1|enabled=true|organizationId=$ExpectedOrganizationId")
    )
    previousValueEtagSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes('W/"before-v1"'))
    valueRecordIdentitySha256 = 'a' * 64
    definitionIdentitySha256 = 'b' * 64
    policySha256 = 'c' * 64
    activationState = 'NOT_DISPATCHED'
    recoveryState = 'NOT_DISPATCHED'
}
$interruptedDispatchCalls = 0
$interrupted = Invoke-OneShotDispatchStateMachine -Path $interruptedJournalPath `
    -Journal $interruptedJournal -Dispatch {
        $script:interruptedDispatchCalls++
        throw 'simulated process interruption'
    } -Reconcile { throw 'must not run inline' }
$persistedInterrupted = Get-Content -LiteralPath $interruptedJournalPath -Raw | ConvertFrom-Json
$interruptedRetryFailure = $null
try {
    Invoke-OneShotDispatchStateMachine -Path $interruptedJournalPath `
        -Journal $interruptedJournal -Dispatch { $script:interruptedDispatchCalls++ } `
        -Reconcile { throw 'must not run' } | Out-Null
} catch { $interruptedRetryFailure = $_.Exception.Message }
Assert-Test ($interrupted.Result -ceq 'DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION' -and
    $persistedInterrupted.normalBusinessConfiguration.activationState -ceq 'NOT_DISPATCHED' -and
    $persistedInterrupted.normalBusinessConfiguration.previousValueProtected -and
    $persistedInterrupted.dispatchCount -eq 1 -and $persistedInterrupted.retryCount -eq 0 -and
    $interruptedDispatchCalls -eq 1 -and
    $interruptedRetryFailure -ceq 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS') `
    'Interrupted package apply preserves configuration evidence and permanently prevents dispatch retry'

$utcModifiedOn = [DateTimeOffset]::new(2026, 11, 4, 5, 44, 7, [TimeSpan]::Zero)
$offsetModifiedOn = [DateTimeOffset]::new(2026, 11, 4, 12, 44, 7, [TimeSpan]::FromHours(7))
$laterModifiedOn = $utcModifiedOn.AddSeconds(1)
Assert-Test (Test-PackageModifiedOnMatchesBaseline `
    -CurrentModifiedOn $utcModifiedOn -BaselineModifiedOn $offsetModifiedOn) `
    'Package timestamp baseline compares equivalent instants across offsets'
Assert-Test (-not (Test-PackageModifiedOnMatchesBaseline `
    -CurrentModifiedOn $laterModifiedOn -BaselineModifiedOn $utcModifiedOn)) `
    'Package timestamp baseline still detects a genuinely advanced timestamp'
Assert-Test (Test-PackageModifiedOnMatchesBaseline -CurrentModifiedOn $utcModifiedOn `
    -BaselineModifiedOn '11/04/2026 05:44:07' -SerializedUtcBaseline) `
    'Pinned pagination baseline interprets its legacy serialized Dataverse timestamp as UTC'
Assert-Test (-not (Test-PackageModifiedOnMatchesBaseline -CurrentModifiedOn $laterModifiedOn `
    -BaselineModifiedOn '11/04/2026 05:44:07' -SerializedUtcBaseline)) `
    'Legacy UTC serialization support does not admit a genuinely changed package timestamp'

 $updaterSource = Get-Content -LiteralPath $updaterPath -Raw
Assert-Test ($updaterSource.Contains('$start.ArgumentList.Add($argument)') -and
    -not $updaterSource.Contains('Invoke-Expression') -and
    -not $updaterSource.Contains('PublishAllXml') -and
    $updaterSource.Contains('$ExecutablePath help') -and
    -not $updaterSource.Contains('$ExecutablePath --version') -and
    $updaterSource.Contains("dispatchState -cnotin @('OUTCOME_AMBIGUOUS', 'DISPATCH_RESERVED')") -and
    $updaterSource.Contains("PSObject.Properties['ModifiedOn']") -and
    $updaterSource.Contains('ModifiedOn = $PackageRow.modifiedon') -and
    -not $updaterSource.Contains('ModifiedOn = [string]$PackageRow.modifiedon') -and
    -not $updaterSource.Contains('[string]$Before.ModifiedOn') -and
    $updaterSource.Contains("Manifest.releaseTooling.pacCliVersion") -and
    $updaterSource.Contains('-ExpectedPluginTypes (Get-ManifestExpectedPluginTypes)') -and
    $updaterSource.Contains('RegisteredPackageVersionUnchanged') -and
    $updaterSource.Contains("CommandType -ne 'Application'")) `
    'Updater uses structured PAC arguments, pinned CLI version, and restart-safe read-only journal reconciliation'
$preflightStart = $updaterSource.IndexOf("if (`$Mode -ceq 'Preflight') {")
$preflightEnd = $updaterSource.IndexOf("if (`$Mode -ceq 'Reconcile') {", $preflightStart)
$preflightBlock = if ($preflightStart -ge 0 -and $preflightEnd -gt $preflightStart) {
    $updaterSource.Substring($preflightStart, $preflightEnd - $preflightStart)
} else { '' }
Assert-Test ($updaterSource.Contains('ExpectedDevelopmentBaselinePath') -and
    $updaterSource.Contains('ExpectedDevelopmentApiPlanPath') -and
    $updaterSource.Contains('ExpectedDevelopmentApiPlanSha256') -and
    $updaterSource.Contains('SolutionMembershipMatchesApprovedPlan') -and
    $updaterSource.Contains('Test-ApprovedDevelopmentMembershipDelta') -and
    $updaterSource.Contains('PACKAGE_MODIFIED_SINCE_BASELINE') -and
    $updaterSource.Contains('NoActiveCandidateCoreProfilerWrappers') -and
    $updaterSource.Contains('BsoProtectedDirectCreateWriteAbsent') -and
    $updaterSource.Contains('ReferenceAdminRoleUnassigned') -and
    $updaterSource.Contains('$guardSteps.Count -eq 62') -eq $false -and
    $preflightBlock -and
    -not $preflightBlock.Contains('Write-NewJournal') -and
    -not $preflightBlock.Contains('Invoke-PacPluginPush') -and
    -not $preflightBlock.Contains('Invoke-OneShotDispatchStateMachine')) `
    'DEV preflight compares exact recorded topology and roles without a 62-step gate or dispatch path'

$patchManifest = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CORE_1.0.8_RELEASE_MANIFEST.json') -Raw |
    ConvertFrom-Json
$script:Manifest = $patchManifest
$script:Manifest.patchDeployment.securityBaselineSha256 = 'a' * 64
$AssemblyOnlyPatch = $true
$patchPrivileges = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
foreach ($key in $expectedBsoPrivileges.Keys) { $patchPrivileges.Add($key, $expectedBsoPrivileges[$key]) }
foreach ($key in @('prvCreateos_sr_avq', 'prvReados_sr_avq', 'prvAppendos_sr_avq')) {
    $patchPrivileges.Add($key, 'Basic')
}
foreach ($key in @('prvAppendToos_sr_ta', 'prvAppendToos_sr_loc')) { $patchPrivileges.Add($key, 'Global') }
$patchSecurity = [pscustomobject]@{
    Sha256 = 'a' * 64
    Roles = @(
        [pscustomobject]@{ State = [pscustomobject]@{ Privileges = $patchPrivileges } },
        [pscustomobject]@{ State = [pscustomobject]@{ Privileges = $expectedReferencePrivileges } }
    )
}
Assert-UnchangedPatchSecurity -Snapshot $patchSecurity
Assert-Test ($patchPrivileges.Count -eq 65) 'Patch admits only the exact approved Availability privilege delta'
$patchSecurity.Roles[0].State.Privileges = $expectedBsoPrivileges
Assert-UnchangedPatchSecurity -Snapshot $patchSecurity
Assert-Test $true 'Core security qualification does not require Calendar privileges'
$patchSecurity.Roles[0].State.Privileges = $patchPrivileges
$patchSecurity.Sha256 = 'b' * 64
$failure = $null
try { Assert-UnchangedPatchSecurity -Snapshot $patchSecurity } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_SECURITY_BASELINE_CHANGED') 'Patch rejects role or principal baseline fingerprint drift'
$patchSecurity.Sha256 = 'a' * 64
$patchPrivileges['prvAppendToos_sr_loc'] = 'Basic'
$failure = $null
try { Assert-UnchangedPatchSecurity -Snapshot $patchSecurity } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_SECURITY_PREFLIGHT_FAILED') 'Patch rejects Availability privilege-depth changes'
$patchPrivileges['prvAppendToos_sr_loc'] = 'Global'
$patchPrivileges.Add('prvWriteos_sr_cand', 'Basic')
$failure = $null
try { Assert-UnchangedPatchSecurity -Snapshot $patchSecurity } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_SECURITY_PREFLIGHT_FAILED') 'Patch rejects direct Candidate writes'
$patchPrivileges.Remove('prvWriteos_sr_cand') | Out-Null

$beforeJournal | Add-Member -NotePropertyName securityBaselineSha256 -NotePropertyValue ('a' * 64)
$after | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue ('a' * 64)
$after | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true
Assert-Test (Test-SnapshotEquivalent -Before $beforeJournal -After $after) 'Patch reconciliation retains exact security fingerprint'
$after.SecurityBaselineSha256 = 'b' * 64
Assert-Test (-not (Test-SnapshotEquivalent -Before $beforeJournal -After $after)) 'Patch reconciliation rejects security assignment drift'
$after.SecurityBaselineSha256 = 'a' * 64
$after.SecurityBaselineUnchanged = $false
Assert-Test (-not (Test-SnapshotEquivalent -Before $beforeJournal -After $after)) 'Patch cannot confirm without unchanged-security proof'
$after.SecurityBaselineUnchanged = $true

$script:Manifest = Get-Content -LiteralPath (Join-Path $root 'docs\RELEASE_INPUT_MANIFEST.json') -Raw | ConvertFrom-Json
$failure = $null
try { Assert-ReconcileJournal -Journal $savedAmbiguous } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE') 'Patch cannot reinterpret an ordinary dispatch journal'
$patchJournal = $savedAmbiguous | ConvertTo-Json -Depth 20 | ConvertFrom-Json
$patchJournal | Add-Member -NotePropertyName assemblyOnlyPatch -NotePropertyValue $true
$patchJournal.preflightTopology | Add-Member -NotePropertyName securityBaselineSha256 -NotePropertyValue ('a' * 64)
$script:Manifest | Add-Member -NotePropertyName patchDeployment -NotePropertyValue $patchManifest.patchDeployment -Force
Assert-ReconcileJournal -Journal $patchJournal
Assert-Test ($patchJournal.dispatchCount -eq 1) 'Patch journal remains target/artifact/security bound with one dispatch'
$recoveryAmbiguousJournal = $patchJournal | ConvertTo-Json -Depth 20 | ConvertFrom-Json
$recoveryAmbiguousJournal.dispatchState = 'RECONCILED'
$recoveryAmbiguousJournal | Add-Member -NotePropertyName normalBusinessConfiguration -NotePropertyValue @{
    activationState = 'NOT_APPLICABLE'
    recoveryState = 'OUTCOME_AMBIGUOUS'
} -Force
Assert-ReconcileJournal -Journal $recoveryAmbiguousJournal
Assert-Test ($recoveryAmbiguousJournal.normalBusinessConfiguration.recoveryState -ceq 'OUTCOME_AMBIGUOUS') `
    'Read-only reconciliation accepts a one-shot journal with ambiguous configuration recovery'
$AssemblyOnlyPatch = $false
$failure = $null
try { Assert-ReconcileJournal -Journal $patchJournal } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE') 'Ordinary mode cannot reinterpret a patch journal'

$AssemblyOnlyPatch = $true
$ExpectedDevelopmentBaselinePath = Join-Path $temporaryRoot 'patch-baseline.json'
[IO.File]::WriteAllText($ExpectedDevelopmentBaselinePath, (
    ConvertTo-Json @{ Package = @{ pluginpackageid = $packageId } }))
$failure = $null
try {
    Invoke-PacPluginPush -Executable 'must-not-start' -Arguments @('admin', 'assign-user') | Out-Null
} catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_SECURITY_METADATA_WRITE_PROHIBITED') 'Patch rejects security-write PAC commands before starting a process'

$TargetProfile = 'DEV'
$DevelopmentSourceAheadOfFrozenRelease = $true
$ExpectedEnvironmentDisplayName = 'VN LMV IT'
$ExpectedAssemblySha256 = $manifest.candidateCore.embeddedAssemblySha256
$ReleaseManifestPath = 'synthetic-manifest.json'
$RollbackArtifactPath = 'synthetic-rollback.nupkg'
$script:Manifest | Add-Member -NotePropertyName customApi -NotePropertyValue $patchManifest.customApi -Force
Assert-UpdaterInputs -RequestedMode Plan
Assert-Test $true 'Explicit DEV no-change manifest and rollback authorize the narrow patch path'
$script:Manifest.patchDeployment.securityMetadataWrites = 1
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Plan } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED') 'Patch manifest cannot authorize security metadata writes'
$script:Manifest.patchDeployment.securityMetadataWrites = 0
$script:Manifest.patchDeployment.allowedMutations = @('EXISTING_PLUGINPACKAGE_CONTENT', 'ROLE')
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Plan } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED') 'Patch manifest cannot authorize additional mutation types'
$script:Manifest.patchDeployment.allowedMutations = @('EXISTING_PLUGINPACKAGE_CONTENT')
$RollbackArtifactPath = ''
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Plan } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED') 'Patch authorization requires the rollback artifact even in Plan'

$TargetProfile = 'PROD'
$DevelopmentSourceAheadOfFrozenRelease = $false
$RollbackArtifactPath = 'synthetic-rollback.nupkg'
$ApprovalEvidencePath = 'synthetic-approval.json'
$ManagedSolutionArtifactPath = 'synthetic-managed.zip'
$script:Manifest.candidateCore | Add-Member -NotePropertyName rollbackArtifact -NotePropertyValue ([pscustomobject]@{}) -Force
$script:Manifest.solution | Add-Member -NotePropertyName membershipCount -NotePropertyValue 1 -Force
$script:Manifest.solution | Add-Member -NotePropertyName membershipSha256 -NotePropertyValue ('d' * 64) -Force
$script:Manifest | Add-Member -NotePropertyName releaseCandidate -NotePropertyValue ([pscustomobject]@{
    target = [pscustomobject]@{
        environmentName = 'Synthetic'
        environmentIdentitySha256 = Get-TestSha256 $ExpectedEnvironmentId
        organizationIdentitySha256 = Get-TestSha256 $ExpectedOrganizationId
    }
    componentIdentityFingerprints = [pscustomobject]@{
        packageRecord = 'a' * 64; assembly = 'b' * 64; handlerType = 'c' * 64; customApi = 'd' * 64
    }
}) -Force
Assert-UpdaterInputs -RequestedMode Preflight
Assert-Test $true 'PROD preflight accepts the same bounded patch inputs without a DEV opt-in'
$savedCandidate = $script:Manifest.releaseCandidate
$script:Manifest.PSObject.Properties.Remove('releaseCandidate')
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Preflight } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_TARGET_IDENTITY_MISMATCH') 'PROD patch requires pinned target and component identities'
$script:Manifest | Add-Member -NotePropertyName releaseCandidate -NotePropertyValue $savedCandidate
$AssemblyOnlyPatch = $false
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Apply } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED') 'PROD Apply cannot use the unchecked ordinary path'
$AssemblyOnlyPatch = $true
$script:Manifest.patchDeployment.allowedMutations = @('EXISTING_PLUGINPACKAGE_CONTENT', 'ROLE')
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Preflight } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED') 'PROD patch rejects extra mutations'
$script:Manifest.patchDeployment.allowedMutations = @('EXISTING_PLUGINPACKAGE_CONTENT')
$ApprovalEvidencePath = ''
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Preflight } catch { $failure = $_.Exception.Message }
Assert-Test ($null -eq $failure) 'PROD read-only Preflight does not require an import archive or deployment approval'
$failure = $null
try { Assert-UpdaterInputs -RequestedMode Apply } catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PRODUCTION_APPROVAL_REQUIRED') 'PROD mutation requires explicit approval evidence'

$savedManifest = $script:Manifest
$script:Manifest = $script:Manifest | ConvertTo-Json -Depth 50 | ConvertFrom-Json
$script:Manifest.candidateCore | Add-Member -NotePropertyName rollbackArtifact -NotePropertyValue ([pscustomobject]@{
    packageSha256 = 'a' * 64; embeddedAssemblySha256 = 'b' * 64
    artifactPackageVersion = '1.0.13'; assemblyVersion = '1.0.13.0'
    fileVersion = '1.0.13.0'; productVersion = 'synthetic'
}) -Force
& {
    $Mode = 'Preflight'
    $TargetProfile = 'PROD'
    $DevelopmentSourceAheadOfFrozenRelease = $false
    $ApprovalEvidencePath = Join-Path $temporaryRoot 'prod-approval.json'
    $ManagedSolutionArtifactPath = 'synthetic-managed.zip'
    $syntheticV1 = "v1|enabled=true|organizationId=$ExpectedOrganizationId"
    $syntheticV2 = "v2|enabled=true|organizationId=$ExpectedOrganizationId|firstActor=33333333-3333-4333-8333-333333333333|secondActor=44444444-4444-4444-8444-444444444444"
    $policyHash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($syntheticV2))
    $NormalBusinessPolicyPath = Join-Path $temporaryRoot 'normal-business-policy.txt'
    [IO.File]::WriteAllText($NormalBusinessPolicyPath, $syntheticV2)
    $ExpectedDevelopmentBaselinePath = Join-Path $temporaryRoot 'patch-baseline.json'
    [IO.File]::WriteAllText($ExpectedDevelopmentBaselinePath, (ConvertTo-Json @{
        Classification = 'PRODUCTION'
        OrganizationUrl = 'https://test.invalid'
        EnvironmentId = $ExpectedEnvironmentId
        OrganizationId = $ExpectedOrganizationId
        NormalCreateGate = $syntheticV1
        Package = @{ pluginpackageid = '11111111-1111-4111-8111-111111111111' }
    }))
    [ordered]@{
        schemaVersion = 1
        operation = 'CORE_1_0_16_ASSEMBLY_AND_V2_CONFIGURATION'
        environmentName = 'Synthetic'
        organizationUrl = 'https://test.invalid'
        environmentId = $ExpectedEnvironmentId
        organizationId = $ExpectedOrganizationId
        ownerApproved = $true
        approvalReference = 'synthetic-only'
        backupRecoveryConfirmed = $true
        rollbackPlanConfirmed = $true
        packageSha256 = [string]$script:Manifest.candidateCore.packageSha256
        rollbackPackageSha256 = [string]$script:Manifest.candidateCore.rollbackArtifact.packageSha256
        normalBusinessPolicySha256 = $policyHash
    } | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $failure = $null
    try {
        Assert-ProductionApprovalEvidence -Operation RECOVER -NormalBusinessPolicySha256 $policyHash | Out-Null
    } catch { $failure = $_.Exception.Message }
    Assert-Test ($failure -ceq 'PRODUCTION_APPROVAL_REQUIRED') `
        'Production deployment approval cannot authorize package recovery'
    $approvalDocument = Get-Content -LiteralPath $ApprovalEvidencePath -Raw | ConvertFrom-Json
    $approvalDocument.operation = 'CORE_1_0_13_AND_V1_CONFIGURATION_RECOVERY'
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $failure = $null
    try {
        Assert-ProductionApprovalEvidence -Operation DEPLOY -NormalBusinessPolicySha256 $policyHash | Out-Null
    } catch { $failure = $_.Exception.Message }
    Assert-Test ($failure -ceq 'PRODUCTION_APPROVAL_REQUIRED') `
        'Production recovery approval cannot authorize package deployment'
    $approvalDocument.operation = 'CORE_1_0_16_ASSEMBLY_AND_V2_CONFIGURATION'
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $script:probe = @{ approval = 0; target = 0; topology = 0; baseline = 0; failBaseline = $false
        security = 0; post = 0; dispatch = 0 }
    function Get-PackageArtifactEvidence {
        param($ExpectedSha256, $ExpectedAssemblySha256)
        [pscustomobject]@{
            Sha256 = [string]$ExpectedSha256
            DllSha256 = [string]$ExpectedAssemblySha256
            FullPath = $ArtifactPath
        }
    }
    function Assert-ApprovedTargetEvidence { $script:probe.approval++ }
    function Get-PacTargetIdentity { [pscustomobject]@{ EnvironmentName = 'Synthetic' } }
    function Assert-TargetAgreement { $script:probe.target++ }
    function Get-PagedRows {
        [pscustomobject]@{
            pluginpackageid = '11111111-1111-4111-8111-111111111111'
            name = $ExpectedPackageUniqueName
            uniquename = $ExpectedPackageUniqueName
            version = Get-ManifestRegisteredPackageVersion
        }
    }
    function Resolve-PackageMatch { [pscustomobject]@{ pluginpackageid = '11111111-1111-4111-8111-111111111111' } }
    function Get-TopologySnapshot {
        [pscustomobject]@{
            PackageName = 'synthetic'; PackageVersion = Get-ManifestRegisteredPackageVersion; PackageId = '11111111-1111-4111-8111-111111111111'
            PackageIdFingerprint = Get-PackageIdFingerprint '11111111-1111-4111-8111-111111111111'
            AssemblyId = '22222222-2222-4222-8222-222222222222'
            HandlerTypeId = '33333333-3333-4333-8333-333333333333'
            LegacyAssemblyId = '44444444-4444-4444-8444-444444444444'
            ApiMetadataSha256 = 'b' * 64; LegacyAssemblySha256 = 'c' * 64
            PackageCount = 1; ModifiedOn = '2026-01-01T00:00:00Z'
            AssemblyVersion = Get-ManifestAssemblyVersion
            OneExistingPackage = $true; ExpectedPluginTypeSetExact = $true
            SamePackageRecord = $true; SamePackageAssembly = $true; SameHandlerType = $true
            PackageAssemblyLinked = $true; ExpectedHandlerPackageBacked = $true
            CustomApiMetadataUnchanged = $true; LegacyAssemblyUntouched = $true
            AllProtectCandidateCoreStepsInactive = $true; NoActiveLegacyHandlers = $true
            NoActiveCandidateCoreProfilerWrappers = $true; PluginTraceLogOff = $true
            NoNewPluginPackage = $true; RegisteredPackageVersionUnchanged = $true
            AssemblyVersionUpdated = $true; ModifiedOnAdvanced = $true
            ServerPackageBytesAvailable = $false
            NormalBusinessConfiguration = [ordered]@{
                ValueSha256 = Get-Sha256FromBytes -Bytes (
                    [Text.Encoding]::UTF8.GetBytes($script:reconcileConfigurationValue)
                )
                ValueRecordIdentitySha256 = Get-Sha256FromBytes -Bytes (
                    [Text.Encoding]::UTF8.GetBytes('55555555-5555-4555-8555-555555555555')
                )
                DefinitionIdentitySha256 = Get-Sha256FromBytes -Bytes (
                    [Text.Encoding]::UTF8.GetBytes('66666666-6666-4666-8666-666666666666')
                )
            }
        }
    }
    function Get-NormalBusinessConfiguration {
        $configurationValue = $script:reconcileConfigurationValue
        [pscustomobject]@{
            ValueRecordId = '55555555-5555-4555-8555-555555555555'
            DefinitionId = '66666666-6666-4666-8666-666666666666'
            Value = $configurationValue
            ValueSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($configurationValue))
            ETag = 'W/"synthetic-v1"'
            Version = ($configurationValue -split '\|', 2)[0]
        }
    }
    $script:reconcileConfigurationValue = $syntheticV1
    function Assert-PreflightTopology { $script:probe.topology++ }
    function Assert-DevelopmentDeploymentBaseline {
        param($PackageSnapshot)
        $script:probe.baseline++
        if ($script:probe.failBaseline) { throw 'PACKAGE_SECURITY_BASELINE_CHANGED' }
        $PackageSnapshot | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue ('d' * 64) -Force
        [pscustomobject]@{ Verified = $true }
    }
    $result = Invoke-PackageUpdaterMain
    Assert-Test ($result.Result -ceq 'PROD_ASSEMBLY_PATCH_PREFLIGHT_READY_NOT_DISPATCHED' -and
        $result.DispatchCount -eq 0 -and -not $result.JournalWritten -and
        $script:probe.approval -eq 0 -and $script:probe.target -eq 1 -and
        $script:probe.topology -eq 1 -and $script:probe.baseline -eq 1) `
        'PROD preflight routes through approval, target, topology and baseline without dispatch'
    $script:probe.failBaseline = $true
    $failure = $null
    try { Invoke-PackageUpdaterMain | Out-Null } catch { $failure = $_.Exception.Message }
    Assert-Test ($failure -ceq 'PACKAGE_SECURITY_BASELINE_CHANGED') 'PROD preflight propagates baseline failures'
    $Mode = 'Apply'
    $failure = $null
    try { Invoke-PackageUpdaterMain | Out-Null } catch { $failure = $_.Exception.Message }
    Assert-Test ($failure -ceq 'PACKAGE_SECURITY_BASELINE_CHANGED' -and $script:probe.dispatch -eq 0) `
        'PROD Apply stops before dispatch on baseline failure'
    $script:probe.failBaseline = $false
    function New-PackageUpdaterJournal { [ordered]@{} }
    function Get-SanitizedTopologyPredicates { @{} }
    function Invoke-DataverseGet { [pscustomobject]@{ modifiedon = '2026-01-01T00:00:00Z' } }
    function Get-UnchangedSecuritySnapshot {
        [pscustomobject]@{ Sha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256 }
    }
    function Assert-UnchangedPatchSecurity { $script:probe.security++ }
    function New-PacPluginPushArguments { @('synthetic') }
    function Invoke-PacPluginPush { $script:probe.dispatch++ }
    function Assert-ProductionPostPatchBaseline { $script:probe.post++ }
    function Invoke-OneShotDispatchStateMachine {
        param($Path, $Journal, $Dispatch, $Reconcile)
        $Journal.dispatchState = 'DISPATCH_RESERVED'
        $Journal.dispatchCount = 0
        $Journal.retryCount = 0
        Write-NewJournal -Path $Path -Journal $Journal
        $script:applyJournalAtDispatch = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        & $Dispatch
        $null = & $Reconcile
        [pscustomobject]@{ Result = 'SYNTHETIC_DISPATCH_RECONCILED' }
    }
    $result = Invoke-PackageUpdaterMain
    Assert-Test ($result.Result -ceq 'SYNTHETIC_DISPATCH_RECONCILED' -and
        $script:probe.dispatch -eq 1 -and $script:probe.security -eq 2 -and $script:probe.post -eq 1 -and
        $script:applyJournalAtDispatch.rollbackArtifactSha256 -ceq
            [string]$script:Manifest.candidateCore.rollbackArtifact.packageSha256 -and
        $script:applyJournalAtDispatch.rollbackAssemblySha256 -ceq
            [string]$script:Manifest.candidateCore.rollbackArtifact.embeddedAssemblySha256 -and
        $script:applyJournalAtDispatch.protectedBaselineSha256 -ceq
            (Get-FileHash -LiteralPath $ExpectedDevelopmentBaselinePath -Algorithm SHA256).Hash.ToLowerInvariant() -and
        $script:applyJournalAtDispatch.normalBusinessConfiguration.policySha256 -ceq $policyHash -and
        $script:applyJournalAtDispatch.normalBusinessConfiguration.previousValueSha256 -ceq
            (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($syntheticV1))) -and
        $script:applyJournalAtDispatch.normalBusinessConfiguration.previousValueEtagSha256 -ceq
            (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes('W/"synthetic-v1"'))) -and
        $script:applyJournalAtDispatch.normalBusinessConfiguration.valueRecordIdentitySha256 -ceq
            (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
                '55555555-5555-4555-8555-555555555555'
            ))) -and
        $script:applyJournalAtDispatch.normalBusinessConfiguration.previousValueProtected -and
        $script:ConfigurationDispatchCount -eq 0) `
        'PROD Apply durably captures protected configuration and verified rollback hashes before one package dispatch'

    $Mode = 'Reconcile'
    $approvalDocument.operation = 'CORE_PACKAGE_CONFIGURATION_READ_ONLY_RECONCILIATION'
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $script:reconcileConfigurationValue = $syntheticV2
    $reconcileConfiguration = [ordered]@{
        previousValueProtected = Protect-LocalConfigurationValue -Value $syntheticV1
        previousValueSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($syntheticV1))
        valueRecordIdentitySha256 = Get-Sha256FromBytes -Bytes (
            [Text.Encoding]::UTF8.GetBytes('55555555-5555-4555-8555-555555555555')
        )
        definitionIdentitySha256 = Get-Sha256FromBytes -Bytes (
            [Text.Encoding]::UTF8.GetBytes('66666666-6666-4666-8666-666666666666')
        )
        policySha256 = $policyHash
        activationState = 'OUTCOME_AMBIGUOUS'
        recoveryState = 'NOT_DISPATCHED'
    }
    $reconcileJournalPath = Join-Path $temporaryRoot 'prod-config-reconcile-journal.json'
    $reconciliationOutputPath = Join-Path $temporaryRoot 'prod-config-reconciliation-output.json'
    [ordered]@{
        schemaVersion = 1
        dispatchState = 'RECONCILED'
        dispatchCount = 1
        retryCount = 0
        finalClassification = 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        reconciliation = [ordered]@{
            oneExistingPackage = $true
            expectedPluginTypeSetExact = $true
            packageAssemblyLinked = $true
            expectedHandlerPackageBacked = $true
            customApiMetadataUnchanged = $true
            legacyAssemblyUntouched = $true
            allProtectCandidateCoreStepsInactive = $true
            noActiveLegacyHandlers = $true
            noActiveCandidateCoreProfilerWrappers = $true
            pluginTraceLogOff = $true
            noNewPluginPackage = $true
            registeredPackageVersionUnchanged = $true
            assemblyVersionUpdated = $true
            modifiedOnAdvanced = $true
            securityBaselineUnchanged = $true
            securityBaselineSha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256
        }
        targetProfile = 'PROD'
        developmentSourceAheadOfFrozenRelease = $false
        assemblyOnlyPatch = $true
        securityPreservingUpdate = $false
        targetEnvironmentIdentitySha256 = Get-TargetIdentityFingerprint $ExpectedEnvironmentId
        targetOrganizationIdentitySha256 = Get-TargetIdentityFingerprint $ExpectedOrganizationId
        packageIdentity = 'EXISTING_PLUGINPACKAGE_UNIQUE_MATCH'
        packageUniqueName = $ExpectedPackageUniqueName
        packageRecordIdentitySha256 = Get-PackageIdFingerprint '11111111-1111-4111-8111-111111111111'
        artifactSha256 = [string]$script:Manifest.candidateCore.packageSha256
        preflightTopology = [ordered]@{
            packageRecordIdentitySha256 = Get-PackageIdFingerprint '11111111-1111-4111-8111-111111111111'
            packageAssemblyIdentitySha256 = Get-TestSha256 '22222222-2222-4222-8222-222222222222'
            handlerTypeIdentitySha256 = Get-TestSha256 '33333333-3333-4333-8333-333333333333'
            apiMetadataSha256 = 'b' * 64
            legacyAssemblyIdentitySha256 = Get-TestSha256 '44444444-4444-4444-8444-444444444444'
            legacyAssemblySha256 = 'c' * 64
            packageCount = 1
            securityBaselineSha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256
        }
        pacExitClassification = 'PAC_SUCCESS_REPORTED'
        normalBusinessConfiguration = $reconcileConfiguration
    } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $reconcileJournalPath
    $approvalDocument | Add-Member -NotePropertyName sourceJournalSha256 `
        -NotePropertyValue ((Get-FileHash -LiteralPath $reconcileJournalPath -Algorithm SHA256).Hash.ToLowerInvariant()) `
        -Force
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $wrongSourceApprovalFailure = $null
    try {
        Assert-ProductionApprovalEvidence -Operation RECONCILE `
            -NormalBusinessPolicySha256 $policyHash -SourceJournalSha256 ('0' * 64) | Out-Null
    } catch { $wrongSourceApprovalFailure = $_.Exception.Message }
    Assert-Test ($wrongSourceApprovalFailure -ceq 'PRODUCTION_APPROVAL_REQUIRED') `
        'Read-only Reconcile approval is bound to the exact preserved source-journal hash'
    $JournalPath = $reconcileJournalPath
    $ReconciliationOutputPath = $reconciliationOutputPath
    $script:Manifest.releaseCandidate.target.environmentName = 'Synthetic'
    $ExpectedDevelopmentBaselinePath = Join-Path $temporaryRoot 'patch-baseline.json'
    $script:ConfigurationDispatchCount = 0
    $sourceJournalHashBefore = (Get-FileHash -LiteralPath $JournalPath -Algorithm SHA256).Hash
    $result = Invoke-PackageUpdaterMain
    Assert-Test ($result.Result -ceq 'CORE_1_0_16_AND_V2_CONFIGURATION_READBACK_CONFIRMED' -and
        $result.Topology.normalBusinessConfiguration -ceq 'V2_CONFIGURATION_VERIFIED' -and
        $script:ConfigurationDispatchCount -eq 0 -and $script:probe.dispatch -eq 1 -and
        $result.ReconciliationOutputWritten -and
        (Test-Path -LiteralPath $ReconciliationOutputPath) -and
        (Get-FileHash -LiteralPath $JournalPath -Algorithm SHA256).Hash -ceq $sourceJournalHashBefore) `
        'PROD Reconcile writes separate read-only evidence and preserves the source journal without dispatch'

    $Mode = 'Reconcile'
    $approvalDocument.operation = 'CORE_PACKAGE_CONFIGURATION_READ_ONLY_RECONCILIATION'
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $script:reconcileConfigurationValue = $syntheticV1
    $incidentJournalPath = Join-Path $temporaryRoot 'prod-incomplete-apply-journal.json'
    $incidentEvidencePath = Join-Path $temporaryRoot 'prod-incomplete-apply-reconciliation.json'
    $identityFingerprint = {
        param($value)
        Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($value.ToLowerInvariant()))
    }
    $incidentJournal = [ordered]@{
        schemaVersion = 1
        dispatchState = 'RECONCILED'
        dispatchCount = 1
        retryCount = 0
        finalClassification = 'DEPLOYMENT_CONFIRMED'
        pacExitClassification = 'PAC_SUCCESS_REPORTED'
        targetProfile = 'PROD'
        developmentSourceAheadOfFrozenRelease = $false
        assemblyOnlyPatch = $true
        securityPreservingUpdate = $false
        targetEnvironmentIdentitySha256 = Get-TargetIdentityFingerprint $ExpectedEnvironmentId
        targetOrganizationIdentitySha256 = Get-TargetIdentityFingerprint $ExpectedOrganizationId
        packageIdentity = 'EXISTING_PLUGINPACKAGE_UNIQUE_MATCH'
        packageUniqueName = $ExpectedPackageUniqueName
        packageRecordIdentitySha256 = Get-PackageIdFingerprint '11111111-1111-4111-8111-111111111111'
        artifactSha256 = [string]$script:Manifest.candidateCore.packageSha256
        preflightTopology = [ordered]@{
            packageRecordIdentitySha256 = Get-PackageIdFingerprint '11111111-1111-4111-8111-111111111111'
            packageAssemblyIdentitySha256 = & $identityFingerprint '22222222-2222-4222-8222-222222222222'
            handlerTypeIdentitySha256 = & $identityFingerprint '33333333-3333-4333-8333-333333333333'
            apiMetadataSha256 = 'b' * 64
            legacyAssemblyIdentitySha256 = & $identityFingerprint '44444444-4444-4444-8444-444444444444'
            legacyAssemblySha256 = 'c' * 64
            packageCount = 1
            securityBaselineSha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256
        }
        reconciliation = [ordered]@{
            oneExistingPackage = $true
            expectedPluginTypeSetExact = $true
            packageAssemblyLinked = $true
            expectedHandlerPackageBacked = $true
            customApiMetadataUnchanged = $true
            legacyAssemblyUntouched = $true
            allProtectCandidateCoreStepsInactive = $true
            noActiveLegacyHandlers = $true
            noActiveCandidateCoreProfilerWrappers = $true
            pluginTraceLogOff = $true
            noNewPluginPackage = $true
            registeredPackageVersionUnchanged = $true
            assemblyVersionUpdated = $true
            modifiedOnAdvanced = $true
            securityBaselineUnchanged = $true
            securityBaselineSha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256
        }
    }
    $incidentJournal | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $incidentJournalPath
    $approvalDocument | Add-Member -NotePropertyName sourceJournalSha256 `
        -NotePropertyValue ((Get-FileHash -LiteralPath $incidentJournalPath -Algorithm SHA256).Hash.ToLowerInvariant()) `
        -Force
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $JournalPath = $incidentJournalPath
    $ReconciliationOutputPath = $incidentEvidencePath
    $script:probe.dispatch = 0
    $script:ConfigurationDispatchCount = 0
    $incidentSourceHash = (Get-FileHash -LiteralPath $incidentJournalPath -Algorithm SHA256).Hash
    $incidentResult = Invoke-PackageUpdaterMain
    Assert-Test ($incidentResult.Result -ceq 'CORE_1_0_16_INSTALLED_V1_CONFIGURATION_REMAINS_ACTIVE' -and
        $incidentResult.DispatchCount -eq 1 -and $incidentResult.CurrentRunDispatchCount -eq 0 -and
        $incidentResult.ConfigurationDispatchCount -eq 0 -and
        $incidentResult.ServerPackageBytesAvailable -eq $false -and
        $incidentResult.ExactInstalledPackageBytesVerified -eq $false -and
        $incidentResult.SourceJournalSha256Before -ceq $incidentResult.SourceJournalSha256After -and
        $incidentResult.SourceJournalSha256Before -ceq
            (Get-Sha256FromBytes -Bytes ([IO.File]::ReadAllBytes($incidentJournalPath))) -and
        $script:probe.dispatch -eq 0 -and $script:ConfigurationDispatchCount -eq 0) `
        'Incident reconciliation accepts the successful one-shot package journal with missing configuration evidence, performs zero writes, and preserves its hash'
    $incidentEvidence = Get-Content -LiteralPath $incidentEvidencePath -Raw | ConvertFrom-Json
    Assert-Test ($incidentEvidence.packageInstallationEstablished -and
        $incidentEvidence.packageInstallationEvidenceSource -ceq
            'PAC_SUCCESS_REPORTED_AND_RECONCILED_TOPOLOGY' -and
        $incidentEvidence.sourceDispatchModifiedOnAdvanced -and
        -not $incidentEvidence.currentPreDispatchModifiedOnAvailable -and
        $incidentEvidence.configurationClassification -ceq 'V1_CONFIGURATION_REMAINS_ACTIVE' -and
        $incidentEvidence.normalBusinessConfiguration.sourceJournalConfigurationEvidence -ceq 'MISSING' -and
        $incidentEvidence.exactInstalledPackageBytesVerified -eq $false) `
        'Incident evidence distinguishes topology-confirmed installation from unavailable server package bytes'

    $duplicateApplyFailure = $null
    $Mode = 'Apply'
    try { Invoke-PackageUpdaterMain | Out-Null }
    catch { $duplicateApplyFailure = $_.Exception.Message }
    Assert-Test ($duplicateApplyFailure -ceq 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS' -and
        $script:probe.dispatch -eq 0 -and $script:ConfigurationDispatchCount -eq 0) `
        'The consumed incident journal cannot be reused for a second package dispatch'

    $Mode = 'ContinueConfiguration'
    $approvalDocument.operation = 'CORE_1_0_16_CONFIGURATION_ONLY_CONTINUATION'
    $approvalDocument | Add-Member -NotePropertyName reconciliationEvidenceSha256 `
        -NotePropertyValue $incidentResult.ReconciliationOutputSha256 -Force
    $approvalDocument | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ApprovalEvidencePath
    $ReconciliationEvidencePath = $incidentEvidencePath
    $ExpectedReconciliationEvidenceSha256 = $incidentResult.ReconciliationOutputSha256
    $SourceJournalPath = $incidentJournalPath
    $JournalPath = Join-Path $temporaryRoot 'configuration-only-continuation-journal.json'
    $script:continuationReadIndex = 0
    function Get-NormalBusinessConfiguration {
        $value = if ($script:continuationReadIndex++ -lt 2) { $syntheticV1 } else { $syntheticV2 }
        [pscustomobject]@{
            ValueRecordId = '55555555-5555-4555-8555-555555555555'
            DefinitionId = '66666666-6666-4666-8666-666666666666'
            Value = $value
            ValueSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($value))
            ETag = if ($value -ceq $syntheticV1) { 'W/"continue-v1"' } else { 'W/"continue-v2"' }
            Version = ($value -split '\|', 2)[0]
        }
    }
    $script:ConfigurationDispatchCount = 0
    function Invoke-DataverseConditionalPatch { $script:ConfigurationDispatchCount++; 'PATCH_ACCEPTED' }
    $continuation = Invoke-PackageUpdaterMain
    Assert-Test ($continuation.Result -ceq 'CORE_1_0_16_AND_V2_CONFIGURATION_CONFIRMED' -and
        $continuation.PackageDispatchCount -eq 0 -and
        $continuation.ConfigurationDispatchCount -eq 1 -and
        $script:probe.dispatch -eq 0 -and $script:ConfigurationDispatchCount -eq 1 -and
        (Get-FileHash -LiteralPath $incidentJournalPath -Algorithm SHA256).Hash -ceq $incidentSourceHash) `
        'Separately approved configuration-only continuation verifies v2 without package redispatch or source-journal mutation'
    $continuationJournal = Get-Content -LiteralPath $JournalPath -Raw | ConvertFrom-Json
    Assert-Test ($continuation.JournalWritten -and
        $continuationJournal.packageDispatchCount -eq 0 -and
        $continuationJournal.normalBusinessConfiguration.activationState -ceq 'VERIFIED') `
        'Continuation journal durably records verified v2 state and zero package dispatches'

    $Mode = 'ContinueConfiguration'
    $JournalPath = Join-Path $temporaryRoot 'ambiguous-configuration-only-continuation-journal.json'
    $script:continuationReadIndex = 0
    $script:ConfigurationDispatchCount = 0
    function Invoke-DataverseConditionalPatch {
        $script:ConfigurationDispatchCount++
        throw 'simulated transport interruption after dispatch'
    }
    $ambiguousContinuation = Invoke-PackageUpdaterMain
    $ambiguousContinuationJournal = Get-Content -LiteralPath $JournalPath -Raw | ConvertFrom-Json
    Assert-Test ($ambiguousContinuation.Result -ceq 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION' -and
        $ambiguousContinuation.PackageDispatchCount -eq 0 -and
        $ambiguousContinuation.ConfigurationDispatchCount -eq 1 -and
        $ambiguousContinuation.JournalWritten -and
        $ambiguousContinuationJournal.packageDispatchCount -eq 0 -and
        $ambiguousContinuationJournal.normalBusinessConfiguration.activationState -ceq 'OUTCOME_AMBIGUOUS' -and
        $script:probe.dispatch -eq 0 -and $script:ConfigurationDispatchCount -eq 1 -and
        (Get-FileHash -LiteralPath $incidentJournalPath -Algorithm SHA256).Hash -ceq $incidentSourceHash) `
        'Ambiguous continuation preserves a durable journal, dispatches no package, and leaves the source journal unchanged'
    $continuationReplayFailure = $null
    try { Invoke-PackageUpdaterMain | Out-Null }
    catch { $continuationReplayFailure = $_.Exception.Message }
    Assert-Test ($continuationReplayFailure -ceq 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS' -and
        $script:probe.dispatch -eq 0 -and $script:ConfigurationDispatchCount -eq 1) `
        'An ambiguous configuration continuation cannot be replayed or redispatched automatically'
}
$script:Manifest = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CORE_1.0.16_RELEASE_MANIFEST.json') -Raw |
    ConvertFrom-Json
& {
    $TargetProfile = 'PROD'
    $OrganizationUrl = 'https://org.invalid'
    $ExpectedEnvironmentId = '11111111-1111-4111-8111-111111111111'
    $ExpectedOrganizationId = '22222222-2222-4222-8222-222222222222'
    $ExpectedPackageUniqueName = 'os_sr_cact_pkg'
    $ExpectedHandlerTypeName = 'os_sr_cact.ApplyCandidateAction'
    $ExpectedSolutionUniqueName = 'os_sr_bso_rs_support'
    $AssemblyOnlyPatch = $true
    $v1 = "v1|enabled=true|organizationId=$ExpectedOrganizationId"
    $v2 = "v2|enabled=true|organizationId=$ExpectedOrganizationId|firstActor=33333333-3333-4333-8333-333333333333|secondActor=44444444-4444-4444-8444-444444444444"
    $v1Hash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($v1))
    $v2Hash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($v2))
    $valueId = '55555555-5555-4555-8555-555555555555'
    $definitionId = '66666666-6666-4666-8666-666666666666'
    $valueIdHash = Get-TestSha256 $valueId
    $definitionIdHash = Get-TestSha256 $definitionId
    Assert-Test ((Test-NormalBusinessConfiguration -Value $v2 -Version 'v2') -and
        -not (Test-NormalBusinessConfiguration -Value ($v2 -replace 'secondActor=[^|]+', 'secondActor=33333333-3333-4333-8333-333333333333') -Version 'v2') -and
        -not (Test-NormalBusinessConfiguration -Value ($v2 -replace 'organizationId=[^|]+', 'organizationId=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') -Version 'v2')) `
        'V2 configuration accepts only distinct actors and the exact target organization'
    Assert-Test ((Test-ExactBaselineNormalBusinessConfiguration -BaselineValue $v1 -CurrentValue $v1) -and
        (Test-ExactBaselineNormalBusinessConfiguration -BaselineValue $v2 -CurrentValue $v2) -and
        -not (Test-ExactBaselineNormalBusinessConfiguration -BaselineValue $v1 -CurrentValue $v2) -and
        -not (Test-ExactBaselineNormalBusinessConfiguration -BaselineValue $v2 `
            -CurrentValue ($v2 -replace 'secondActor=[^|]+', 'secondActor=33333333-3333-4333-8333-333333333333'))) `
        'Read-only Production baseline accepts only exact valid V1 or V2 configuration values'

    $sealedV1 = Protect-LocalConfigurationValue -Value $v1
    Assert-Test ((Unprotect-LocalConfigurationValue -ProtectedValue $sealedV1) -ceq $v1 -and
        $sealedV1 -cnotmatch [regex]::Escape($v1)) `
        'Captured V1 configuration is DPAPI-protected and round-trips only on the local Windows identity'

    $script:ApiRoot = 'https://org.invalid/api/data/v9.2/'
    $script:AccessToken = 'synthetic-only'
    $script:ConfigurationDispatchCount = 0
    function Invoke-RestMethod {
        param($Uri, $Method, $Headers, $ContentType, $Body, $MaximumRetryCount,
            $MaximumRedirection, $TimeoutSec, $ErrorAction)
        $script:conditionalPatchRequest = [pscustomobject]@{
            Uri = [string]$Uri
            Method = $Method
            Headers = $Headers
            Body = $Body | ConvertFrom-Json
            MaximumRetryCount = $MaximumRetryCount
        }
    }
    $patchResult = Invoke-DataverseConditionalPatch -Path "environmentvariablevalues($valueId)" `
        -ETag 'W/"synthetic-1"' -Body ([ordered]@{ value = $v2 })
    Assert-Test ($patchResult -ceq 'PATCH_ACCEPTED' -and
        $script:conditionalPatchRequest.Method -ceq 'PATCH' -and
        $script:conditionalPatchRequest.Headers['If-Match'] -ceq 'W/"synthetic-1"' -and
        @($script:conditionalPatchRequest.Body.PSObject.Properties.Name).Count -eq 1 -and
        $script:conditionalPatchRequest.Body.value -ceq $v2 -and
        $script:ConfigurationDispatchCount -eq 1) `
        'Configuration update sends one value-only PATCH with the row ETag and no retry'
    $failure = $null
    try {
        Invoke-DataverseConditionalPatch -Path "environmentvariablevalues($valueId)" `
            -ETag '*' -Body ([ordered]@{ value = $v2 }) | Out-Null
    } catch { $failure = $_.Exception.Message }
    Assert-Test ($failure -ceq 'PACKAGE_CONFIGURATION_WRITE_REJECTED' -and
        $script:ConfigurationDispatchCount -eq 1) `
        'Configuration update rejects wildcard ETags before dispatch'

    $configurationResponses = @()
    $script:configurationReadIndex = 0
    $script:conditionalPatchResults = @()
    function Get-NormalBusinessConfiguration {
        $index = $script:configurationReadIndex++
        $configurationResponses[[Math]::Min($index, $configurationResponses.Count - 1)]
    }
    function Invoke-DataverseConditionalPatch {
        param($Path, $ETag, $Body)
        $script:conditionalPatchResults += [pscustomobject]@{ Path = $Path; ETag = $ETag; Body = $Body }
        'PATCH_ACCEPTED'
    }
    function New-ConfigurationTestJournal {
        [ordered]@{
            finalClassification = 'DEPLOYMENT_CONFIRMED'
            normalBusinessConfiguration = [ordered]@{
                previousValueSha256 = $v1Hash
                valueRecordIdentitySha256 = $valueIdHash
                definitionIdentitySha256 = $definitionIdHash
                policySha256 = $v2Hash
                activationState = 'NOT_DISPATCHED'
                recoveryState = 'NOT_DISPATCHED'
            }
        }
    }
    function New-ConfigurationSnapshot {
        param($Value, $ETag)
        [pscustomobject]@{
            DefinitionId = $definitionId
            ValueRecordId = $valueId
            Value = $Value
            ValueSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($Value))
            ETag = $ETag
            Version = ($Value -split '\|', 2)[0]
        }
    }

    $activationJournal = New-ConfigurationTestJournal
    $activationPath = Join-Path $temporaryRoot 'activation-journal.json'
    $activationJournal | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $activationPath
    $configurationResponses = @(
        (New-ConfigurationSnapshot -Value $v1 -ETag 'W/"before-v1"'),
        (New-ConfigurationSnapshot -Value $v2 -ETag 'W/"after-v2"')
    )
    $script:configurationReadIndex = 0
    $script:conditionalPatchResults = @()
    $script:ConfigurationDispatchCount = 0
    $activation = Set-NormalBusinessConfiguration -TargetValue $v2 `
        -ExpectedCurrentSha256 $v1Hash -Phase activation -Journal $activationJournal `
        -JournalPath $activationPath
    Assert-Test ($activation.Result -ceq 'V2_CONFIGURATION_VERIFIED' -and
        $activationJournal.normalBusinessConfiguration.activationState -ceq 'VERIFIED' -and
        $script:conditionalPatchResults.Count -eq 1 -and
        $script:conditionalPatchResults[0].ETag -ceq 'W/"before-v1"' -and
        $script:conditionalPatchResults[0].Body.value -ceq $v2) `
        'Activation verifies exact V2 configuration readback after one conditional update'

    $conflictJournal = New-ConfigurationTestJournal
    $conflictPath = Join-Path $temporaryRoot 'conflict-journal.json'
    $conflictJournal | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $conflictPath
    $configurationResponses = @((New-ConfigurationSnapshot -Value $v1 -ETag 'W/"conflict-v1"'))
    $script:configurationReadIndex = 0
    function Invoke-DataverseConditionalPatch { 'ETAG_CONFLICT' }
    $conflict = Set-NormalBusinessConfiguration -TargetValue $v2 `
        -ExpectedCurrentSha256 $v1Hash -Phase activation -Journal $conflictJournal `
        -JournalPath $conflictPath
    Assert-Test ($conflict.Result -ceq 'PACKAGE_CONFIGURATION_CONCURRENCY_CONFLICT' -and
        $conflictJournal.normalBusinessConfiguration.activationState -ceq 'ETAG_CONFLICT' -and
        $script:configurationReadIndex -eq 1) `
        'ETag conflict is journaled with no read-modify-retry or second PATCH'

    $ambiguousJournal = New-ConfigurationTestJournal
    $ambiguousPath = Join-Path $temporaryRoot 'ambiguous-configuration-journal.json'
    $ambiguousJournal | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $ambiguousPath
    $configurationResponses = @((New-ConfigurationSnapshot -Value $v1 -ETag 'W/"ambiguous-v1"'))
    $script:configurationReadIndex = 0
    function Invoke-DataverseConditionalPatch { throw 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS' }
    $ambiguous = Set-NormalBusinessConfiguration -TargetValue $v2 `
        -ExpectedCurrentSha256 $v1Hash -Phase activation -Journal $ambiguousJournal `
        -JournalPath $ambiguousPath
    Assert-Test ($ambiguous.Result -ceq 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION' -and
        $ambiguousJournal.normalBusinessConfiguration.activationState -ceq 'OUTCOME_AMBIGUOUS' -and
        $script:configurationReadIndex -eq 1) `
        'Ambiguous configuration write is recorded and never blindly redispatched'

    $recoveryJournal = New-ConfigurationTestJournal
    $recoveryJournal.normalBusinessConfiguration.recoveryState = 'NOT_DISPATCHED'
    $recoveryPath = Join-Path $temporaryRoot 'configuration-recovery-journal.json'
    $recoveryJournal | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $recoveryPath
    $configurationResponses = @(
        (New-ConfigurationSnapshot -Value $v2 -ETag 'W/"before-v2"'),
        (New-ConfigurationSnapshot -Value $v1 -ETag 'W/"after-v1"')
    )
    $script:configurationReadIndex = 0
    $script:conditionalPatchResults = @()
    function Invoke-DataverseConditionalPatch {
        param($Path, $ETag, $Body)
        $script:conditionalPatchResults += [pscustomobject]@{ Path = $Path; ETag = $ETag; Body = $Body }
        'PATCH_ACCEPTED'
    }
    $restoration = Set-NormalBusinessConfiguration -TargetValue $v1 `
        -ExpectedCurrentSha256 $v2Hash -Phase recovery -Journal $recoveryJournal `
        -JournalPath $recoveryPath
    Assert-Test ($restoration.Result -ceq 'V1_CONFIGURATION_RESTORED' -and
        $recoveryJournal.normalBusinessConfiguration.recoveryState -ceq 'VERIFIED' -and
        $script:conditionalPatchResults.Count -eq 1 -and
        $script:conditionalPatchResults[0].Body.value -ceq $v1) `
        'Recovery restores the captured V1 configuration with ETag and readback verification'

    $configurationResponses = @((New-ConfigurationSnapshot -Value $v2 -ETag 'W/"reconcile-v2"'))
    $script:configurationReadIndex = 0
    $script:conditionalPatchResults = @()
    $script:ConfigurationDispatchCount = 0
    $configurationReadback = Get-ProductionConfigurationReconciliation -JournalConfiguration @{
        previousValueProtected = $sealedV1
        previousValueSha256 = $v1Hash
        valueRecordIdentitySha256 = $valueIdHash
        definitionIdentitySha256 = $definitionIdHash
        policySha256 = $v2Hash
    }
    Assert-Test ($configurationReadback.Classification -ceq 'V2_CONFIGURATION_VERIFIED' -and
        $configurationReadback.ValueSha256 -ceq $v2Hash -and
        $configurationReadback.ValueRecordIdentityMatches -and
        $configurationReadback.DefinitionIdentityMatches -and
        $script:conditionalPatchResults.Count -eq 0 -and
        $script:ConfigurationDispatchCount -eq 0) `
        'Read-only reconciliation verifies exact V2 configuration and performs no writes'

    $configurationResponses = @((New-ConfigurationSnapshot -Value $v1 -ETag 'W/"reconcile-v1"'))
    $script:configurationReadIndex = 0
    $configurationReadback = Get-ProductionConfigurationReconciliation -JournalConfiguration @{
        previousValueProtected = $sealedV1
        previousValueSha256 = $v1Hash
        valueRecordIdentitySha256 = $valueIdHash
        definitionIdentitySha256 = $definitionIdHash
        policySha256 = $v2Hash
    }
    Assert-Test ($configurationReadback.Classification -ceq 'V1_CONFIGURATION_RESTORED' -and
        $configurationReadback.ValueSha256 -ceq $v1Hash) `
        'Read-only reconciliation recognizes the exact captured V1 configuration'

    $packageId = '77777777-7777-4777-8777-777777777777'
    $sourceJournalPath = Join-Path $temporaryRoot 'deployment-source-journal.json'
    $sourceConfiguration = [ordered]@{
        previousValueProtected = $sealedV1
        previousValueSha256 = $v1Hash
        valueRecordIdentitySha256 = $valueIdHash
        definitionIdentitySha256 = $definitionIdHash
        policySha256 = $v2Hash
        activationState = 'VERIFIED'
        recoveryState = 'NOT_DISPATCHED'
    }
    $sourceJournal = [ordered]@{
        schemaVersion = 1
        targetProfile = 'PROD'
        targetEnvironmentIdentitySha256 = Get-TargetIdentityFingerprint $ExpectedEnvironmentId
        targetOrganizationIdentitySha256 = Get-TargetIdentityFingerprint $ExpectedOrganizationId
        packageIdentity = 'EXISTING_PLUGINPACKAGE_UNIQUE_MATCH'
        packageUniqueName = $ExpectedPackageUniqueName
        packageRecordIdentitySha256 = Get-PackageIdFingerprint $packageId
        artifactSha256 = [string]$script:Manifest.candidateCore.packageSha256
        assemblyOnlyPatch = $true
        dispatchCount = 1
        preflightTopology = [ordered]@{ packageRecordIdentitySha256 = Get-PackageIdFingerprint $packageId }
        normalBusinessConfiguration = $sourceConfiguration
    }
    [IO.File]::WriteAllText($sourceJournalPath, (ConvertTo-Json -InputObject $sourceJournal -Depth 20))
    $readSource = Read-ProductionRecoverySource -Path $sourceJournalPath
    Assert-Test ($readSource.PreviousValue -ceq $v1 -and
        -not ([IO.File]::ReadAllText($sourceJournalPath).Contains($v1))) `
        'Recovery source validates target-bound journal and stores captured V1 only as DPAPI ciphertext'

    $rollbackPath = Join-Path $temporaryRoot 'synthetic-1.0.13.nupkg'
    [IO.File]::WriteAllText($rollbackPath, 'synthetic pinned rollback artifact')
    $rollbackArtifact = [pscustomobject]@{
        FullPath = $rollbackPath
        Sha256 = (Get-FileHash -LiteralPath $rollbackPath -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $ExpectedPackageUniqueName = 'os_sr_cact_pkg'
    $ExpectedHandlerTypeName = 'os_sr_cact.ApplyCandidateAction'
    $ExpectedSolutionUniqueName = 'os_sr_bso_rs_support'
    $ExpectedDevelopmentBaselinePath = Join-Path $temporaryRoot 'recovery-baseline.json'
    [IO.File]::WriteAllText($ExpectedDevelopmentBaselinePath, '{}')
    $RecoverySourceJournalPath = $sourceJournalPath
    $JournalPath = Join-Path $temporaryRoot 'recovery-dispatch-journal.json'
    $script:recoveryTopologyIndex = 0
    $script:recoveryPackagePushArguments = @()
    $script:recoveryExpectedAssemblyVersion = ''
    $script:configurationResponses = @(
        (New-ConfigurationSnapshot -Value $v2 -ETag 'W/"recovery-initial-v2"'),
        (New-ConfigurationSnapshot -Value $v2 -ETag 'W/"recovery-before-restore-v2"'),
        (New-ConfigurationSnapshot -Value $v2 -ETag 'W/"recovery-write-v2"'),
        (New-ConfigurationSnapshot -Value $v1 -ETag 'W/"recovery-readback-v1"')
    )
    $configurationResponses = $script:configurationResponses
    $script:configurationReadIndex = 0
    $script:conditionalPatchResults = @()
    function Get-PagedRows { [pscustomobject]@{ pluginpackageid = $packageId } }
    function Resolve-PackageMatch { [pscustomobject]@{ pluginpackageid = $packageId; version = '1.0.0' } }
    function Get-TopologySnapshot {
        $script:recoveryTopologyIndex++
        [pscustomobject]@{
            PackageId = $packageId
            PackageIdFingerprint = Get-PackageIdFingerprint $packageId
            AssemblyId = '88888888-8888-4888-8888-888888888888'
            AssemblyVersion = if ($script:recoveryTopologyIndex -eq 1) {
                [string]$script:Manifest.candidateCore.assemblyVersion
            } else { [string]$script:Manifest.candidateCore.rollbackArtifact.assemblyVersion }
            PackageVersion = Get-ManifestRegisteredPackageVersion
            HandlerTypeId = '99999999-9999-4999-8999-999999999999'
            LegacyAssemblyId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
            ApiMetadataSha256 = 'a' * 64
            LegacyAssemblySha256 = 'b' * 64
            PackageCount = 1
            ModifiedOn = '2026-01-01T00:00:00Z'
            OneExistingPackage = $true
            ExpectedPluginTypeSetExact = $true
            PackageAssemblyLinked = $true
            ExpectedHandlerPackageBacked = $true
            CustomApiMetadataUnchanged = $true
            LegacyAssemblyUntouched = $true
            AllProtectCandidateCoreStepsInactive = $true
            NoActiveLegacyHandlers = $true
            NoActiveCandidateCoreProfilerWrappers = $true
            PluginTraceLogOff = $true
            NoNewPluginPackage = $true
            RegisteredPackageVersionUnchanged = $true
            AssemblyVersionUpdated = $true
            ModifiedOnAdvanced = $true
            ServerPackageBytesAvailable = $false
            SecurityBaselineSha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256
            SecurityBaselineUnchanged = $true
        }
    }
    function Assert-PreflightTopology {}
    function Assert-ProductionPostPatchBaseline {}
    function Get-UnchangedSecuritySnapshot { [pscustomobject]@{ Sha256 = [string]$script:Manifest.patchDeployment.securityBaselineSha256 } }
    function Assert-UnchangedPatchSecurity {}
    function Invoke-DataverseGet { [pscustomobject]@{ modifiedon = '2026-01-01T00:00:00Z' } }
    function New-PacPluginPushArguments {
        param($NormalizedOrganizationUrl, $ExistingPackageId, $PackageFile)
        $script:recoveryPackagePushArguments = @($NormalizedOrganizationUrl, $ExistingPackageId, $PackageFile)
        @('plugin', 'push', '--pluginFile', $PackageFile)
    }
    function Invoke-PacPluginPush {
        param($Executable, $Arguments)
        [pscustomobject]@{ Classification = 'PAC_SUCCESS_REPORTED' }
    }
    function Invoke-OneShotDispatchStateMachine {
        param($Path, $Journal, $Dispatch, $Reconcile, $ExpectedAssemblyVersion, $ExpectedPackageVersion)
        $script:recoveryExpectedAssemblyVersion = $ExpectedAssemblyVersion
        Write-NewJournal -Path $Path -Journal $Journal
        $null = & $Dispatch
        $null = & $Reconcile
        $Journal.dispatchState = 'RECONCILED'
        $Journal.dispatchCount = 1
        $Journal.finalClassification = 'DEPLOYMENT_CONFIRMED'
        Save-ExistingJournal -Path $Path -Journal $Journal
        [pscustomobject]@{ Result = 'DEPLOYMENT_CONFIRMED'; DispatchCount = 1 }
    }
    function Invoke-DataverseConditionalPatch {
        param($Path, $ETag, $Body)
        $script:conditionalPatchResults += [pscustomobject]@{ Path = $Path; ETag = $ETag; Body = $Body }
        'PATCH_ACCEPTED'
    }
    $script:ConfigurationDispatchCount = 0
    $recoveryResult = Invoke-ProductionRecovery -Source $readSource -RollbackArtifact $rollbackArtifact
    Assert-Test ($recoveryResult.Result -ceq 'CORE_1_0_13_AND_V1_CONFIGURATION_CONFIRMED' -and
        $script:recoveryExpectedAssemblyVersion -ceq '1.0.13.0' -and
        $script:recoveryPackagePushArguments[2] -ceq $rollbackPath -and
        $script:conditionalPatchResults.Count -eq 1 -and
        $script:conditionalPatchResults[0].Body.value -ceq $v1 -and
        $recoveryResult.DispatchCount -eq 1 -and $recoveryResult.ConfigurationDispatchCount -eq 1) `
        'Coordinated recovery pushes the pinned 1.0.13 artifact first, then conditionally restores V1'
}
$script:Manifest.solution | Add-Member -NotePropertyName membershipCount -NotePropertyValue 1 -Force
$script:Manifest.solution | Add-Member -NotePropertyName membershipSha256 -NotePropertyValue ('d' * 64) -Force
& {
    $TargetProfile = 'PROD'
    $ExpectedDevelopmentBaselinePath = Join-Path $temporaryRoot 'prod-post-baseline.json'
    $solutionId = '11111111-1111-4111-8111-111111111111'
    $appId = '22222222-2222-4222-8222-222222222222'
    $componentId = '33333333-3333-4333-8333-333333333333'
    $baseline = @{
        Classification = 'PRODUCTION'
        Solution = @{ solutionid = $solutionId }
        App = @{ appmoduleid = $appId }
        Guards = @{ DisabledLegacySteps = 50 }
        Memberships = @(@{ componenttype = 1; objectid = $componentId; rootcomponentbehavior = 0 })
    }
    [IO.File]::WriteAllText($ExpectedDevelopmentBaselinePath, ($baseline | ConvertTo-Json -Depth 10))
    $script:postMutation = ''
    function Get-PagedRows {
        param([string]$Path)
        if ($Path -like 'solutions?*') {
            return [pscustomobject]@{ solutionid = $solutionId; uniquename = $script:Manifest.solution.uniqueName; version = $script:Manifest.solution.version }
        }
        if ($Path -like 'appmodules?*') {
            return [pscustomobject]@{ appmoduleid = $appId; uniquename = 'srapp'; statecode = if ($script:postMutation -eq 'app') { 1 } else { 0 } }
        }
        throw 'Unexpected synthetic read'
    }
    function Get-DevelopmentMembershipFingerprint {
        param([string]$SolutionId)
        [pscustomobject]@{
            Count = 1
            Fingerprint = if ($script:postMutation -eq 'membership') { 'e' * 64 } else { 'd' * 64 }
            Lines = @("1|$componentId|0")
        }
    }
    $snapshot = [pscustomobject]@{ ProtectCandidateCoreStepCount = 50 }
    Assert-ProductionPostPatchBaseline -Snapshot $snapshot
    Assert-Test $true 'PROD post-patch validates the target app, solution, guards, and complete membership'
    foreach ($mutation in @('app', 'membership', 'guards')) {
        $script:postMutation = $mutation
        $snapshot.ProtectCandidateCoreStepCount = if ($mutation -eq 'guards') { 49 } else { 50 }
        $failure = $null
        try { Assert-ProductionPostPatchBaseline -Snapshot $snapshot } catch { $failure = $_.Exception.Message }
        Assert-Test ($failure -ceq 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED') "PROD post-patch rejects $mutation drift"
    }
}
$script:Manifest = $savedManifest
$TargetProfile = 'DEV'
$DevelopmentSourceAheadOfFrozenRelease = $true

$expectedPaginationMembership = @(
    '10036|33333333-3333-4333-8333-333333333333|0',
    '10036|44444444-4444-4444-8444-444444444444|0',
    '10036|55555555-5555-4555-8555-555555555555|0',
    '10038|66666666-6666-4666-8666-666666666666|0',
    '10038|77777777-7777-4777-8777-777777777777|0'
)
Assert-Test (Test-ApprovedDevelopmentMembershipDelta `
    -BaselineLines $baselineMembershipLines `
    -CurrentLines @($baselineMembershipLines + $expectedPaginationMembership) `
    -ExpectedAddedLines $expectedPaginationMembership) `
    'Pagination deployment accepts only the exact pinned five-component membership delta'
Assert-Test (-not (Test-ApprovedDevelopmentMembershipDelta `
    -BaselineLines $baselineMembershipLines `
    -CurrentLines @($baselineMembershipLines + $expectedPaginationMembership + '10036|88888888-8888-4888-8888-888888888888|0') `
    -ExpectedAddedLines $expectedPaginationMembership) -and
    -not (Test-ApprovedDevelopmentMembershipDelta `
        -BaselineLines $baselineMembershipLines `
        -CurrentLines @($baselineMembershipLines + $expectedPaginationMembership[0..3]) `
        -ExpectedAddedLines $expectedPaginationMembership)) `
    'Pagination deployment rejects extra and missing planned memberships'

$script:Manifest | Add-Member -NotePropertyName securityPreservingUpdate -NotePropertyValue (
    [pscustomobject]@{
        operation = 'EXISTING_PACKAGE_WITH_ADDITIVE_API_METADATA'
        securityBaselineSha256 = 'a' * 64
    }
) -Force
Assert-Test (Test-SecurityPreservingDevelopmentUpdate) `
    'Pinned additive metadata release selects the unchanged-security verification path'
$script:Manifest.securityPreservingUpdate.operation = 'UNAPPROVED_OPERATION'
Assert-Test (-not (Test-SecurityPreservingDevelopmentUpdate)) `
    'Unknown release security-preserving operation fails closed'
$script:Manifest.securityPreservingUpdate.operation = 'EXISTING_PACKAGE_WITH_ADDITIVE_API_METADATA'
Assert-UnchangedPatchSecurity -Snapshot $patchSecurity -ExpectedSha256 ('a' * 64)
$failure = $null
try { Assert-UnchangedPatchSecurity -Snapshot $patchSecurity -ExpectedSha256 ('c' * 64) }
catch { $failure = $_.Exception.Message }
Assert-Test ($failure -ceq 'PACKAGE_SECURITY_BASELINE_CHANGED') `
    'Security-preserving package updates require the exact pinned role and assignment fingerprint'

$metadataPath = Join-Path $root 'scripts\Deploy-BsoRsCandidatePaginationApiMetadata.ps1'
$metadataTokens = $null
$metadataErrors = $null
$metadataAst = [System.Management.Automation.Language.Parser]::ParseFile(
    $metadataPath, [ref]$metadataTokens, [ref]$metadataErrors
)
$malformedEntitySetVariables = @($metadataAst.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.VariableExpressionAst] -and
        $node.VariablePath.UserPath -ceq 'entitySet?'
}, $true))
Assert-Test ($metadataErrors.Count -eq 0 -and $malformedEntitySetVariables.Count -eq 0) `
    'Metadata duplicate checks do not interpolate the query delimiter into the entity-set variable'
$readbackFunction = @($metadataAst.EndBlock.Statements | Where-Object {
    $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $_.Name -ceq 'Assert-WriteReadback'
})
Assert-Test ($readbackFunction.Count -eq 1) 'Metadata readback function is uniquely defined'
. ([scriptblock]::Create($readbackFunction[0].Extent.Text))
$script:Plan = [pscustomobject]@{
    ApiId = '11111111-1111-4111-8111-111111111111'
    SolutionId = '22222222-2222-4222-8222-222222222222'
}
$script:metadataReadbackPaths = [Collections.Generic.List[string]]::new()
$script:metadataTestWrite = $null
$script:metadataReadbackMutation = ''
function Get-Rows {
    param([string]$Path)
    $script:metadataReadbackPaths.Add($Path)
    $write = $script:metadataTestWrite
    if ($Path -like 'solutioncomponents?*') {
        return [pscustomobject]@{
            objectid = $write.Id
            componenttype = $write.ComponentType
            rootcomponentbehavior = 0
        }
    }
    $row = @{
        uniquename = $write.Name
        name = $write.Body.name
        displayname = $write.Body.displayname
        type = $write.Type
        _customapiid_value = $script:Plan.ApiId
    }
    if ($write.Kind -ceq 'CustomApiRequestParameter') {
        $row.customapirequestparameterid = $write.Id
        $row.isoptional = $true
    } else {
        $row.customapiresponsepropertyid = $write.Id
    }
    switch ($script:metadataReadbackMutation) {
        'id' {
            $idField = if ($write.Kind -ceq 'CustomApiRequestParameter') {
                'customapirequestparameterid'
            } else { 'customapiresponsepropertyid' }
            $row[$idField] = [Guid]::NewGuid().ToString('D')
        }
        'type' { $row.type = 7 }
        'binding' { $row._customapiid_value = [Guid]::NewGuid().ToString('D') }
        'required' { $row.isoptional = $false }
    }
    [pscustomobject]$row
}
foreach ($kind in @('CustomApiRequestParameter', 'CustomApiResponseProperty')) {
    $isRequest = $kind -ceq 'CustomApiRequestParameter'
    $script:metadataTestWrite = [pscustomobject]@{
        Kind = $kind
        Id = '33333333-3333-4333-8333-333333333333'
        Name = 'TestParameter'
        UniqueName = 'os_sr_cact.TestParameter'
        Path = if ($isRequest) { 'customapirequestparameters' } else { 'customapiresponseproperties' }
        Type = 10
        IsOptional = if ($isRequest) { $true } else { $null }
        ComponentType = if ($isRequest) { 10037 } else { 10038 }
        Body = [pscustomobject]@{ name = 'os_sr_cact.TestParameter'; displayname = 'Test' }
    }
    $script:metadataReadbackPaths.Clear()
    Assert-WriteReadback -Write $script:metadataTestWrite
    Assert-Test (($script:metadataReadbackPaths[0] -match ',isoptional,') -eq $isRequest) `
        "$kind readback selects isoptional only where supported"
    $mutations = @('id', 'type', 'binding')
    if ($isRequest) { $mutations += 'required' }
    foreach ($mutation in $mutations) {
        $script:metadataReadbackMutation = $mutation
        $failure = $null
        try { Assert-WriteReadback -Write $script:metadataTestWrite }
        catch { $failure = $_.Exception.Message }
        Assert-Test ([bool]$failure) "$kind readback fails closed on changed $mutation"
    }
    $script:metadataReadbackMutation = ''
}

foreach ($functionName in @('Assert-PartialJournal', 'Assert-PreservedComponentVersions', 'Get-Sha256', 'Get-Api', 'Save-Json')) {
    $definition = @($metadataAst.EndBlock.Statements | Where-Object {
        $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -ceq $functionName
    })
    . ([scriptblock]::Create($definition[0].Extent.Text))
}
$ExpectedPlanSha256 = 'a' * 64
$names = @('CandidateSearchText', 'CandidateStatusFilter', 'CandidatePageNumber', 'ScopedHasNextPage', 'ScopedTotalCount')
$script:Plan = [pscustomobject]@{
    Writes = @(foreach ($index in 0..4) {
        [pscustomobject]@{
            Id = [Guid]::NewGuid().ToString('D'); Name = $names[$index]
            Kind = if ($index -lt 3) { 'CustomApiRequestParameter' } else { 'CustomApiResponseProperty' }
            Path = if ($index -lt 3) { 'customapirequestparameters' } else { 'customapiresponseproperties' }
            Body = [pscustomobject]@{ uniquename = $names[$index] }
        }
    })
}
$partialJournal = [pscustomobject]@{
    PlanSha256 = $ExpectedPlanSha256; ApiUniqueName = 'os_sr_cact'
    Outcome = 'STOPPED_WITHOUT_RETRY'; AutomaticRetries = 0; MaximumPostDispatches = 5
    RequestCounters = [pscustomobject]@{ POST = 4 }
    Writes = @(foreach ($index in 0..4) {
        [pscustomobject]@{
            Name = $names[$index]; Kind = $script:Plan.Writes[$index].Kind; Id = $script:Plan.Writes[$index].Id
            State = if ($index -lt 3) { 'GET_RECONCILED' } elseif ($index -eq 3) { 'ACKNOWLEDGED' } else { 'PLANNED' }
            HttpStatus = if ($index -lt 4) { 204 } else { $null }
        }
    })
}
Assert-PartialJournal -PriorJournal $partialJournal -OriginalPlan $script:Plan
Assert-Test $true 'Continuation accepts the exact four-dispatch partial journal'
foreach ($mutation in @('plan', 'id', 'state', 'missing-dispatched', 'dispatch-count')) {
    $altered = $partialJournal | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    switch ($mutation) {
        'plan' { $altered.PlanSha256 = 'b' * 64 }
        'id' { $altered.Writes[0].Id = [Guid]::NewGuid().ToString('D') }
        'state' { $altered.Writes[3].State = 'PLANNED' }
        'missing-dispatched' { $altered.Writes[4].HttpStatus = 204 }
        'dispatch-count' { $altered.RequestCounters.POST = 5 }
    }
    $failure = $null
    try { Assert-PartialJournal -PriorJournal $altered -OriginalPlan $script:Plan }
    catch { $failure = $_.Exception.Message }
    Assert-Test ([bool]$failure) "Continuation rejects prior journal mutation: $mutation"
}
$claim = Join-Path $temporaryRoot 'continuation-claim.json'
Save-Json -Path $claim -Value @{ ContinuationId = 'synthetic' } -CreateNew
$claimHash = (Get-FileHash -LiteralPath $claim -Algorithm SHA256).Hash
$failure = $null
try { Save-Json -Path $claim -Value @{ ContinuationId = 'replacement' } -CreateNew }
catch { $failure = $_.Exception.Message }
Assert-Test ([bool]$failure -and (Get-FileHash -LiteralPath $claim -Algorithm SHA256).Hash -ceq $claimHash) `
    'Continuation claim cannot overwrite or reset a consumed identity'

Remove-Variable -Name Mode
$Mode = 'ContinuePartial'
$script:OrganizationUrl = 'https://test.invalid'
$script:ApiRoot = 'https://test.invalid/api/data/v9.2/'
$script:AccessToken = 'synthetic-not-a-token'
$script:SolutionUniqueName = 'synthetic'
$script:RequestCounts = @{ GET = 0; POST = 0 }
$script:MaximumReads = 160
$script:WriteIndex = 0
$script:Journal = [pscustomobject]@{ Writes = @($script:Plan.Writes | ForEach-Object {
    [pscustomobject]@{ State = 'DISPATCH_RESERVED' }
}) }
$script:webRequests = 0
function Invoke-WebRequest {
    param($Uri, $Method, $Headers, $MaximumRetryCount, $MaximumRedirection, $TimeoutSec,
        $SkipHttpErrorCheck, $Body, $ContentType)
    $script:webRequests++
    [pscustomobject]@{ StatusCode = 204; Content = '' }
}
foreach ($index in 0..3) {
    $script:WriteIndex = $index
    $failure = $null
    try { $null = Get-Api -Method POST -Path $script:Plan.Writes[$index].Path -Body $script:Plan.Writes[$index].Body }
    catch { $failure = $_.Exception.Message }
    Assert-Test ([bool]$failure -and $script:webRequests -eq 0) "Continuation cannot replay prior metadata index $index"
}
$script:WriteIndex = 4
$last = $script:Plan.Writes[4]
$last | Add-Member -NotePropertyName PayloadSha256 -NotePropertyValue (
    Get-Sha256 -Bytes ([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $last.Body -Compress))))
$null = Get-Api -Method POST -Path $last.Path -Body $last.Body
Assert-Test ($script:webRequests -eq 1 -and $script:RequestCounts.POST -eq 1) `
    'Continuation dispatches only the original fifth payload exactly once'
$failure = $null
try { $null = Get-Api -Method POST -Path $last.Path -Body $last.Body }
catch { $failure = $_.Exception.Message }
Assert-Test ([bool]$failure -and $script:webRequests -eq 1) 'Continuation cannot resend an acknowledged or ambiguous dispatch'

function Get-Api {
    param($Method, $Path)
    [pscustomobject]@{ versionnumber = '42'; '@odata.etag' = 'W/"42"' }
}
$component = [pscustomobject]@{ Id = $script:Plan.Writes[0].Id; Name = $names[0]; Version = '42'; ETag = 'W/"42"' }
Assert-PreservedComponentVersions -Components @($component)
$component.Version = '43'
$failure = $null
try { Assert-PreservedComponentVersions -Components @($component) } catch { $failure = $_.Exception.Message }
Assert-Test ([bool]$failure) 'Continuation readback rejects a changed prior component version'

"BsoRsCandidatePackageUpdater.Tests.ps1: $passed assertions passed."
} finally {
    if (Test-Path -LiteralPath $temporaryRoot -PathType Container) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
