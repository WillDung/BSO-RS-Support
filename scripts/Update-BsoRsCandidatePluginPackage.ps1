#requires -Version 7.4
[CmdletBinding()]
param(
    [ValidateSet('Plan', 'Preflight', 'Apply', 'Reconcile', 'ContinueConfiguration', 'Recover')][string]$Mode = 'Plan',
    [ValidateSet('DEV', 'TEST', 'PROD')][string]$TargetProfile,
    [string]$OrganizationUrl,
    [string]$ExpectedEnvironmentDisplayName,
    [string]$ExpectedEnvironmentId,
    [string]$ExpectedOrganizationId,
    [string]$ArtifactPath,
    [string]$ExpectedPackageSha256,
    [string]$ExpectedAssemblySha256,
    [string]$ReleaseManifestPath,
    [string]$RollbackArtifactPath,
    [string]$ExpectedPackageUniqueName,
    [string]$ExpectedHandlerTypeName,
    [string]$ExpectedSolutionUniqueName = 'os_sr_bso_rs_support',
    [Alias('ExpectedTargetBaselinePath')][string]$ExpectedDevelopmentBaselinePath,
    [string]$ExpectedDevelopmentApiPlanPath,
    [string]$ExpectedDevelopmentApiPlanSha256,
    [string]$JournalPath,
    [string]$ApprovalEvidencePath,
    [string]$ReconciliationOutputPath,
    [string]$ReconciliationEvidencePath,
    [string]$ExpectedReconciliationEvidenceSha256,
    [string]$SourceJournalPath,
    [string]$ManagedSolutionArtifactPath,
    [string]$NormalBusinessPolicyPath,
    [string]$RecoverySourceJournalPath,
    [switch]$DevelopmentSourceAheadOfFrozenRelease,
    [switch]$AssemblyOnlyPatch,
    [string]$PacPath = 'pac'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:Root = Split-Path $PSScriptRoot -Parent
$script:ManifestPath = if ([string]::IsNullOrWhiteSpace($ReleaseManifestPath)) {
    Join-Path $script:Root 'docs\RELEASE_INPUT_MANIFEST.json'
} else {
    [IO.Path]::GetFullPath($ReleaseManifestPath)
}
$script:Manifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
$script:ApiRoot = $null
$script:AccessToken = $null
$script:ReadRequestCount = 0
$script:DispatchCount = 0
$script:ConfigurationDispatchCount = 0
$script:PacIdentityCheckCount = 0
$script:PacVersionCheckCount = 0
$script:PriorDispatchCount = 0

function Stop-PackageUpdater {
    param([Parameter(Mandatory)][string]$FailureCode)
    throw [InvalidOperationException]::new($FailureCode)
}

function Get-ManifestArtifactPackageVersion {
    if ($script:Manifest.candidateCore.PSObject.Properties['artifactPackageVersion']) {
        return [string]$script:Manifest.candidateCore.artifactPackageVersion
    }
    [string]$script:Manifest.candidateCore.packageVersion
}

function Get-ManifestRegisteredPackageVersion {
    if ($script:Manifest.candidateCore.PSObject.Properties['registeredPackageRecordVersion']) {
        return [string]$script:Manifest.candidateCore.registeredPackageRecordVersion
    }
    [string]$script:Manifest.candidateCore.packageVersion
}

function Get-ManifestAssemblyVersion {
    if ($script:Manifest.candidateCore.PSObject.Properties['assemblyVersion']) {
        return [string]$script:Manifest.candidateCore.assemblyVersion
    }
    '1.0.0.0'
}

function Get-ManifestFileVersion {
    if ($script:Manifest.candidateCore.PSObject.Properties['fileVersion']) {
        return [string]$script:Manifest.candidateCore.fileVersion
    }
    Get-ManifestAssemblyVersion
}

function Get-ManifestProductVersion {
    if ($script:Manifest.candidateCore.PSObject.Properties['productVersion']) {
        return [string]$script:Manifest.candidateCore.productVersion
    }
    ''
}

function Get-ManifestExpectedPluginTypes {
    if ($script:Manifest.candidateCore.PSObject.Properties['expectedPluginTypes']) {
        return @($script:Manifest.candidateCore.expectedPluginTypes | ForEach-Object { [string]$_ })
    }
    @(
        [string]$script:Manifest.candidateCore.customApiHandlerTypeName,
        ([string]$script:Manifest.candidateCore.embeddedAssemblyTypeName -replace
            '\.ApplyCandidateAction$', '.ProtectCandidateCore')
    )
}

function Test-ManifestApiNoChange {
    $script:Manifest.PSObject.Properties['customApi'] -and
        $script:Manifest.customApi.PSObject.Properties['changeDecision'] -and
        [string]$script:Manifest.customApi.changeDecision.action -ceq 'NO_CHANGE'
}

function Test-SecurityPreservingDevelopmentUpdate {
    $script:Manifest.PSObject.Properties['securityPreservingUpdate'] -and
        $script:Manifest.securityPreservingUpdate.PSObject.Properties['operation'] -and
        [string]$script:Manifest.securityPreservingUpdate.operation -ceq
            'EXISTING_PACKAGE_WITH_ADDITIVE_API_METADATA'
}

function Get-Sha256FromBytes {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function ConvertTo-NormalizedOrganizationUrl {
    param([Parameter(Mandatory)][string]$Value)
    $uri = $null
    if (-not [Uri]::TryCreate($Value, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -cne 'https' -or
        -not [string]::IsNullOrEmpty($uri.UserInfo) -or
        $uri.AbsolutePath -notin @('', '/') -or
        -not [string]::IsNullOrEmpty($uri.Query) -or
        -not [string]::IsNullOrEmpty($uri.Fragment)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $uri.GetLeftPart([UriPartial]::Authority).TrimEnd('/')
}

function ConvertTo-CanonicalGuid {
    param([Parameter(Mandatory)][string]$Value)
    $parsed = [Guid]::Empty
    if (-not [Guid]::TryParse($Value, [ref]$parsed) -or $parsed -eq [Guid]::Empty) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $parsed.ToString('D').ToLowerInvariant()
}

function Test-PackageModifiedOnMatchesBaseline {
    param(
        [Parameter(Mandatory)][object]$CurrentModifiedOn,
        [Parameter(Mandatory)][object]$BaselineModifiedOn,
        [switch]$SerializedUtcBaseline
    )
    if ($SerializedUtcBaseline -and $BaselineModifiedOn -is [string] -and
        $BaselineModifiedOn -cmatch '^\d{2}/\d{2}/\d{4} \d{2}:\d{2}:\d{2}$') {
        # The original pagination runner serialized a UTC DateTime without its offset.
        $BaselineModifiedOn = [DateTimeOffset]::ParseExact(
            $BaselineModifiedOn, 'MM/dd/yyyy HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal)
    }
    ([DateTimeOffset]$CurrentModifiedOn).ToUniversalTime() -eq
        ([DateTimeOffset]$BaselineModifiedOn).ToUniversalTime()
}

function Assert-UpdaterInputs {
    param([Parameter(Mandatory)][string]$RequestedMode)
    $required = @(
        $TargetProfile, $OrganizationUrl, $ExpectedEnvironmentId, $ExpectedOrganizationId,
        $ArtifactPath, $ExpectedPackageSha256, $ExpectedPackageUniqueName,
        $ExpectedHandlerTypeName, $ExpectedSolutionUniqueName, $JournalPath
    )
    if (@($required | Where-Object { [string]::IsNullOrWhiteSpace([string]$_) }).Count -gt 0) {
        Stop-PackageUpdater 'PACKAGE_REQUIRED_INPUT_MISSING'
    }
    if ($RequestedMode -ceq 'Recover' -and $TargetProfile -cne 'PROD') {
        Stop-PackageUpdater 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED'
    }
    if ($RequestedMode -in @('Apply', 'Reconcile', 'ContinueConfiguration', 'Recover') -and
        $TargetProfile -ceq 'PROD' -and [string]::IsNullOrWhiteSpace($ApprovalEvidencePath)) {
        Stop-PackageUpdater 'PRODUCTION_APPROVAL_REQUIRED'
    }
    if ($RequestedMode -in @('Preflight', 'Apply', 'Reconcile') -and
        $TargetProfile -ceq 'TEST' -and
        ([string]::IsNullOrWhiteSpace($ApprovalEvidencePath) -or
            [string]::IsNullOrWhiteSpace($ManagedSolutionArtifactPath))) {
        Stop-PackageUpdater 'TEST_TARGET_APPROVAL_REQUIRED'
    }
    if (($TargetProfile -ceq 'DEV') -ne [bool]$DevelopmentSourceAheadOfFrozenRelease -or
        ($RequestedMode -eq 'Preflight' -and $TargetProfile -ceq 'TEST') -or
        ($TargetProfile -ceq 'DEV' -and
            ([string]::IsNullOrWhiteSpace($ExpectedEnvironmentDisplayName) -or
                $ExpectedEnvironmentDisplayName -cne 'VN LMV IT' -or
                $ExpectedAssemblySha256 -cnotmatch '^[0-9a-f]{64}$' -or
                $ExpectedPackageSha256 -cnotmatch '^[0-9a-f]{64}$')) -or
        (($TargetProfile -ceq 'DEV' -or ($TargetProfile -ceq 'PROD' -and $AssemblyOnlyPatch)) -and
           $RequestedMode -in @('Preflight', 'Apply', 'Reconcile', 'ContinueConfiguration', 'Recover') -and
            [string]::IsNullOrWhiteSpace($ExpectedDevelopmentBaselinePath)) -or
        ($TargetProfile -ceq 'DEV' -and $RequestedMode -in @('Preflight', 'Apply') -and
            -not (Test-ManifestApiNoChange) -and
            ([string]::IsNullOrWhiteSpace($ExpectedDevelopmentApiPlanPath) -or
                $ExpectedDevelopmentApiPlanSha256 -cnotmatch '^[0-9a-f]{64}$'))) {
        Stop-PackageUpdater 'PACKAGE_DEVELOPMENT_SOURCE_AUTHORIZATION_REQUIRED'
    }
    $rollback = if ($script:Manifest.candidateCore.PSObject.Properties['rollbackArtifact']) {
        $script:Manifest.candidateCore.rollbackArtifact
    } else { $null }
    $isRollbackArtifact = ($RequestedMode -ceq 'Recover' -and $null -ne $rollback) -or
        ($RequestedMode -ceq 'Reconcile' -and $null -ne $rollback -and
            $ExpectedPackageSha256 -ceq [string]$rollback.packageSha256)
    $expectedPackageSha256 = if ($isRollbackArtifact) {
        [string]$rollback.packageSha256
    } else { [string]$script:Manifest.candidateCore.packageSha256 }
    if ($ExpectedPackageSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        $ExpectedPackageSha256 -ine $expectedPackageSha256 -or
        $ExpectedPackageUniqueName -cne [string]$script:Manifest.candidateCore.packageUniqueName -or
        $ExpectedHandlerTypeName -cne [string]$script:Manifest.candidateCore.customApiHandlerTypeName -or
        $ExpectedSolutionUniqueName -cne [string]$script:Manifest.solution.uniqueName) {
        Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
    }
    if ($AssemblyOnlyPatch) {
        if ($TargetProfile -cnotin @('DEV', 'PROD') -or
            [string]::IsNullOrWhiteSpace($ReleaseManifestPath) -or
            -not (Test-ManifestApiNoChange) -or
            -not $script:Manifest.PSObject.Properties['patchDeployment']) {
            Stop-PackageUpdater 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED'
        }
        $patch = $script:Manifest.patchDeployment
        $requiredPatchProperties = @('operation', 'securityMetadataWrites', 'allowedMutations', 'securityBaselineSha256')
        if (@($requiredPatchProperties | Where-Object { -not $patch.PSObject.Properties[$_] }).Count -gt 0 -or
            [string]$patch.operation -cne 'EXISTING_PLUGINPACKAGE_ASSEMBLY_REPLACEMENT' -or
            [int]$patch.securityMetadataWrites -ne 0 -or
            @($patch.allowedMutations).Count -ne 1 -or
            [string]$patch.allowedMutations[0] -cne 'EXISTING_PLUGINPACKAGE_CONTENT' -or
            [string]$patch.securityBaselineSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]::IsNullOrWhiteSpace($RollbackArtifactPath)) {
            Stop-PackageUpdater 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED'
        }
    }
    if ($TargetProfile -ceq 'PROD' -and $RequestedMode -in @('Preflight', 'Apply', 'Reconcile', 'ContinueConfiguration', 'Recover') -and
        -not $AssemblyOnlyPatch) {
        Stop-PackageUpdater 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED'
    }
    if ($TargetProfile -ceq 'PROD' -and
        $RequestedMode -in @('Apply', 'Reconcile', 'ContinueConfiguration') -and
        ([string]::IsNullOrWhiteSpace($NormalBusinessPolicyPath) -or
            [string]::IsNullOrWhiteSpace($RollbackArtifactPath))) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_INPUT_REQUIRED'
    }
    if ($TargetProfile -ceq 'PROD' -and $RequestedMode -ceq 'Recover' -and
        ([string]::IsNullOrWhiteSpace($RecoverySourceJournalPath) -or
            [string]::IsNullOrWhiteSpace($RollbackArtifactPath) -or
            [IO.Path]::GetFullPath($ArtifactPath) -cne [IO.Path]::GetFullPath($RollbackArtifactPath))) {
        Stop-PackageUpdater 'PACKAGE_ROLLBACK_ARTIFACT_REQUIRED'
    }
    if ($TargetProfile -ceq 'PROD' -and $RequestedMode -ceq 'Reconcile' -and
        [string]::IsNullOrWhiteSpace($ReconciliationOutputPath)) {
        Stop-PackageUpdater 'PACKAGE_RECONCILIATION_OUTPUT_REQUIRED'
    }
    if ($TargetProfile -ceq 'PROD' -and $RequestedMode -ceq 'ContinueConfiguration' -and
        ([string]::IsNullOrWhiteSpace($NormalBusinessPolicyPath) -or
            [string]::IsNullOrWhiteSpace($ReconciliationEvidencePath) -or
            $ExpectedReconciliationEvidenceSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]::IsNullOrWhiteSpace($SourceJournalPath) -or
            [string]::IsNullOrWhiteSpace($ApprovalEvidencePath) -or
            [string]::IsNullOrWhiteSpace($RollbackArtifactPath))) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_REQUIRED'
    }
    if ($RequestedMode -ceq 'Reconcile' -and
        [IO.Path]::GetFullPath($JournalPath) -ceq [IO.Path]::GetFullPath($ReconciliationOutputPath)) {
        Stop-PackageUpdater 'PACKAGE_RECONCILIATION_OUTPUT_MUST_BE_SEPARATE'
    }
    if ($TargetProfile -ceq 'PROD' -and $RequestedMode -ceq 'ContinueConfiguration' -and
        ([IO.Path]::GetFullPath($JournalPath) -cin @(
            [IO.Path]::GetFullPath($SourceJournalPath),
            [IO.Path]::GetFullPath($ReconciliationEvidencePath)
        ))) {
        Stop-PackageUpdater 'PACKAGE_RECONCILIATION_OUTPUT_MUST_BE_SEPARATE'
    }
    foreach ($path in @(
        $JournalPath,
        $(if ($RequestedMode -ceq 'Reconcile') { $ReconciliationOutputPath } else { $null }),
        $(if ($RequestedMode -ceq 'ContinueConfiguration') { $SourceJournalPath } else { $null }),
        $(if ($RequestedMode -ceq 'ContinueConfiguration') { $ReconciliationEvidencePath } else { $null }),
        $(if ($RequestedMode -in @('Apply', 'Reconcile', 'ContinueConfiguration')) { $NormalBusinessPolicyPath } else { $null }),
        $(if ($RequestedMode -ceq 'ContinueConfiguration') { $ApprovalEvidencePath } else { $null })
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }) {
        Assert-ExternalInputPath -Path ([string]$path) | Out-Null
    }
    if ($TargetProfile -ceq 'PROD' -and $AssemblyOnlyPatch) {
        if (-not $script:Manifest.PSObject.Properties['releaseCandidate'] -or
            -not $script:Manifest.releaseCandidate.PSObject.Properties['target'] -or
            -not $script:Manifest.releaseCandidate.PSObject.Properties['componentIdentityFingerprints'] -or
            -not $script:Manifest.candidateCore.PSObject.Properties['rollbackArtifact'] -or
            -not $script:Manifest.solution.PSObject.Properties['membershipCount'] -or
            -not $script:Manifest.solution.PSObject.Properties['membershipSha256']) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
        $releaseCandidate = $script:Manifest.releaseCandidate
        $targetProperties = @('environmentName', 'environmentIdentitySha256', 'organizationIdentitySha256')
        $componentProperties = @('packageRecord', 'assembly', 'handlerType', 'customApi')
        if ($null -eq $releaseCandidate.target -or
            $null -eq $releaseCandidate.componentIdentityFingerprints -or
            @($targetProperties | Where-Object { -not $releaseCandidate.target.PSObject.Properties[$_] }).Count -gt 0 -or
            @($componentProperties | Where-Object { -not $releaseCandidate.componentIdentityFingerprints.PSObject.Properties[$_] }).Count -gt 0) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
        $fingerprints = @(
            $releaseCandidate.target.environmentIdentitySha256,
            $releaseCandidate.target.organizationIdentitySha256,
            $releaseCandidate.componentIdentityFingerprints.packageRecord,
            $releaseCandidate.componentIdentityFingerprints.assembly,
            $releaseCandidate.componentIdentityFingerprints.handlerType,
            $releaseCandidate.componentIdentityFingerprints.customApi,
            $script:Manifest.solution.membershipSha256
        )
        if ([string]::IsNullOrWhiteSpace([string]$releaseCandidate.target.environmentName) -or
            [int]$script:Manifest.solution.membershipCount -lt 1 -or
            @($fingerprints | Where-Object { [string]$_ -cnotmatch '^[0-9a-f]{64}$' }).Count -gt 0) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
    }
    if (Test-SecurityPreservingDevelopmentUpdate) {
        $securityUpdate = $script:Manifest.securityPreservingUpdate
        $allowedMutations = @($securityUpdate.allowedMutations | ForEach-Object { [string]$_ } |
            Sort-Object -CaseSensitive)
        if ($TargetProfile -cne 'DEV' -or
            [string]$script:Manifest.customApi.changeDecision.action -cne
                'APPROVED_ADDITIVE_METADATA' -or
            [int]$securityUpdate.securityMetadataWrites -ne 0 -or
            [string]$securityUpdate.securityBaselineSha256 -cnotmatch '^[0-9a-f]{64}$' -or
            [string]::Join('|', $allowedMutations) -cne
                'CUSTOM_API_ADDITIVE_METADATA|EXISTING_PLUGINPACKAGE_CONTENT') {
            Stop-PackageUpdater 'PACKAGE_ASSEMBLY_ONLY_AUTHORIZATION_REQUIRED'
        }
    }
    if ($TargetProfile -ceq 'DEV' -or ($TargetProfile -ceq 'PROD' -and $AssemblyOnlyPatch)) {
        $candidate = $script:Manifest.candidateCore
        if ($RequestedMode -in @('Preflight', 'Apply') -and
            $candidate.PSObject.Properties['rollbackArtifact'] -and
            [string]::IsNullOrWhiteSpace($RollbackArtifactPath)) {
            Stop-PackageUpdater 'PACKAGE_ROLLBACK_ARTIFACT_REQUIRED'
        }
        $expectedAssemblySha256 = if ($isRollbackArtifact) {
            [string]$candidate.rollbackArtifact.embeddedAssemblySha256
        } else { [string]$candidate.embeddedAssemblySha256 }
        if ($ExpectedAssemblySha256 -cnotmatch '^[0-9a-f]{64}$' -or
            $ExpectedAssemblySha256 -ine $expectedAssemblySha256) {
            Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
        }
        if ($script:Manifest.PSObject.Properties['releaseCandidate'] -and
            $script:Manifest.releaseCandidate.PSObject.Properties['target']) {
            $target = $script:Manifest.releaseCandidate.target
            if (($TargetProfile -ceq 'DEV' -and $ExpectedEnvironmentDisplayName -cne [string]$target.environmentName) -or
                (Get-TargetIdentityFingerprint -Identifier $ExpectedEnvironmentId) -cne
                    [string]$target.environmentIdentitySha256 -or
                (Get-TargetIdentityFingerprint -Identifier $ExpectedOrganizationId) -cne
                    [string]$target.organizationIdentitySha256) {
                Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
            }
        }
    }
    $null = ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl
    $null = ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId
    $null = ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId
}

function Read-ZipEntryBytes {
    param(
        [Parameter(Mandatory)][IO.Compression.ZipArchive]$Archive,
        [Parameter(Mandatory)][string]$EntryName
    )
    $entry = $Archive.GetEntry($EntryName)
    if ($null -eq $entry) { Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED' }
    $input = $entry.Open()
    $memory = [IO.MemoryStream]::new()
    try {
        $input.CopyTo($memory)
        return ,$memory.ToArray()
    } finally {
        $memory.Dispose()
        $input.Dispose()
    }
}

function Test-PackageEntryContract {
    param([Parameter(Mandatory)][string[]]$Entries)
    $requiredEntries = @(
        '[Content_Types].xml',
        '_rels/.rels',
        'lib/net462/os_sr_cact.dll',
        'os_sr_cact_pkg.nuspec'
    )
    $corePropertiesEntries = @($Entries | Where-Object {
        $_ -cmatch '^package/services/metadata/core-properties/(?:nuget|[0-9a-f]{32})\.psmdcp$'
    })
    $missingEntries = @($requiredEntries | Where-Object { $_ -cnotin $Entries })
    $unexpectedEntries = @($Entries | Where-Object {
        $_ -cnotin $requiredEntries -and $_ -cnotin $corePropertiesEntries
    })
    return $Entries.Count -eq 5 -and $missingEntries.Count -eq 0 -and
        $corePropertiesEntries.Count -eq 1 -and $unexpectedEntries.Count -eq 0
}

function Get-PackageArtifactEvidence {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ExpectedSha256,
        [string]$ExpectedAssemblySha256,
        [Parameter(Mandatory)][string]$ExpectedUniqueName,
        [Parameter(Mandatory)][string]$ExpectedHandler,
        [string]$ExpectedPackageVersion = '',
        [string]$ExpectedAssemblyVersion = '',
        [string]$ExpectedFileVersion = '',
        [string]$ExpectedProductVersion = '',
        [string[]]$ExpectedPluginTypes
    )
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf) -or
            [IO.Path]::GetExtension($Path) -cne '.nupkg') {
            Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
        }
        $fullPath = [IO.Path]::GetFullPath($Path)
        $packageBytes = [IO.File]::ReadAllBytes($fullPath)
        $packageHash = Get-Sha256FromBytes -Bytes $packageBytes
        if ($packageHash -cne $ExpectedSha256) {
            Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
        }
        if ([string]::IsNullOrWhiteSpace($ExpectedPackageVersion)) {
            $ExpectedPackageVersion = Get-ManifestArtifactPackageVersion
        }
        if ([string]::IsNullOrWhiteSpace($ExpectedAssemblyVersion)) {
            $ExpectedAssemblyVersion = Get-ManifestAssemblyVersion
        }
        if ([string]::IsNullOrWhiteSpace($ExpectedFileVersion)) {
            $ExpectedFileVersion = Get-ManifestFileVersion
        }
        if ([string]::IsNullOrWhiteSpace($ExpectedProductVersion)) {
            $ExpectedProductVersion = Get-ManifestProductVersion
        }
        if ($null -eq $ExpectedPluginTypes -or $ExpectedPluginTypes.Count -eq 0) {
            $ExpectedPluginTypes = Get-ManifestExpectedPluginTypes
        }
        if ([string]::IsNullOrWhiteSpace($ExpectedAssemblySha256)) {
            $ExpectedAssemblySha256 = [string]$script:Manifest.candidateCore.embeddedAssemblySha256
        }

        $archive = [IO.Compression.ZipArchive]::new(
            [IO.MemoryStream]::new($packageBytes),
            [IO.Compression.ZipArchiveMode]::Read,
            $false
        )
        try {
            $actualEntries = @($archive.Entries | ForEach-Object FullName | Sort-Object)
            if (-not (Test-PackageEntryContract -Entries $actualEntries) -or
                @($archive.Entries | Where-Object { $_.FullName -match '\.(pdb|snk|pfx|key)$' }).Count -gt 0) {
                Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
            }

            $nuspecBytes = Read-ZipEntryBytes -Archive $archive -EntryName 'os_sr_cact_pkg.nuspec'
            $nuspec = [xml]::new()
            $nuspec.Load([IO.MemoryStream]::new([byte[]]$nuspecBytes))
            $packageId = $nuspec.SelectSingleNode('/*[local-name()="package"]/*[local-name()="metadata"]/*[local-name()="id"]')
            $packageVersion = $nuspec.SelectSingleNode('/*[local-name()="package"]/*[local-name()="metadata"]/*[local-name()="version"]')
            if ($null -eq $packageId -or $null -eq $packageVersion -or
                $packageId.InnerText -cne $ExpectedUniqueName -or
                $packageVersion.InnerText -cne $ExpectedPackageVersion) {
                Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
            }

            Add-Type -AssemblyName System.Reflection.Metadata -ErrorAction Stop
            $dllBytes = Read-ZipEntryBytes -Archive $archive -EntryName 'lib/net462/os_sr_cact.dll'
            $dllHash = Get-Sha256FromBytes -Bytes $dllBytes
            if ($dllHash -cne $ExpectedAssemblySha256) {
                Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
            }
            $temporaryDllPath = Join-Path ([IO.Path]::GetTempPath()) (
                'bso-candidate-core-{0}.dll' -f [Guid]::NewGuid().ToString('N')
            )
            try {
                [IO.File]::WriteAllBytes($temporaryDllPath, $dllBytes)
                $fileVersionInfo = [Diagnostics.FileVersionInfo]::GetVersionInfo($temporaryDllPath)
                $fileVersion = [string]$fileVersionInfo.FileVersion
                $productVersion = [string]$fileVersionInfo.ProductVersion
            } finally {
                if (Test-Path -LiteralPath $temporaryDllPath) {
                    Remove-Item -LiteralPath $temporaryDllPath -Force
                }
            }
            if ($fileVersion -cne $ExpectedFileVersion -or
                (-not [string]::IsNullOrWhiteSpace($ExpectedProductVersion) -and
                    $productVersion -cne $ExpectedProductVersion)) {
                Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
            }
            $dllStream = [IO.MemoryStream]::new($dllBytes)
            $peReader = [System.Reflection.PortableExecutable.PEReader]::new($dllStream)
            try {
                $metadata = [System.Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($peReader)
                $assembly = $metadata.GetAssemblyDefinition()
                $assemblyName = $metadata.GetString($assembly.Name)
                $assemblyVersion = $assembly.Version.ToString()
                $publicKey = $metadata.GetBlobBytes($assembly.PublicKey)
                $typeNames = @(
                    foreach ($handle in $metadata.TypeDefinitions) {
                        $type = $metadata.GetTypeDefinition($handle)
                        '{0}.{1}' -f $metadata.GetString($type.Namespace), $metadata.GetString($type.Name)
                    }
                )
                if ($assemblyName -cne 'os_sr_cact' -or
                    $assemblyVersion -cne $ExpectedAssemblyVersion -or
                    $publicKey.Length -ne 0 -or $ExpectedHandler -notin $typeNames -or
                    @($ExpectedPluginTypes | Where-Object { $_ -notin $typeNames }).Count -gt 0 -or
                    [string]$script:Manifest.candidateCore.publicKeyToken -ne '') {
                    Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
                }
            } finally {
                $peReader.Dispose()
                $dllStream.Dispose()
            }
        } finally {
            $archive.Dispose()
        }
        [pscustomobject]@{
            FullPath = $fullPath
            FileName = [IO.Path]::GetFileName($fullPath)
            Sha256 = $packageHash
            DllSha256 = $dllHash
            UniqueName = $packageId.InnerText
            Version = $packageVersion.InnerText
            AssemblyVersion = $assemblyVersion
            FileVersion = $fileVersion
            ProductVersion = $productVersion
            HandlerTypeName = $ExpectedHandler
        }
    } catch {
        Stop-PackageUpdater 'PACKAGE_ARTIFACT_VALIDATION_FAILED'
    }
}

function New-PacPluginPushArguments {
    param(
        [Parameter(Mandatory)][string]$NormalizedOrganizationUrl,
        [Parameter(Mandatory)][string]$ExistingPackageId,
        [Parameter(Mandatory)][string]$PackageFile
    )
    [string[]]@(
        'plugin', 'push',
        '--environment', $NormalizedOrganizationUrl,
        '--pluginId', $ExistingPackageId,
        '--pluginFile', [IO.Path]::GetFullPath($PackageFile),
        '--type', 'Nuget',
        '--configuration', 'Release'
    )
}

function Resolve-PackageMatch {
    param(
        [Parameter(Mandatory)][object[]]$Rows,
        [Parameter(Mandatory)][string]$UniqueName
    )
    if ($Rows.Count -eq 0) { Stop-PackageUpdater 'PACKAGE_NOT_FOUND' }
    if ($Rows.Count -ne 1) { Stop-PackageUpdater 'PACKAGE_IDENTITY_AMBIGUOUS' }
    $row = $Rows[0]
    $packageId = [Guid]::Empty
    if ([string]$row.uniquename -cne $UniqueName -or
        [string]$row.name -cne $UniqueName -or
        [string]$row.version -cne (Get-ManifestRegisteredPackageVersion) -or
        -not [Guid]::TryParse([string]$row.pluginpackageid, [ref]$packageId) -or
        $packageId -eq [Guid]::Empty) {
        Stop-PackageUpdater 'PACKAGE_IDENTITY_AMBIGUOUS'
    }
    $row
}

function Get-PackageIdFingerprint {
    param([Parameter(Mandatory)][string]$PackageId)
    Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($PackageId.ToLowerInvariant()))
}

function Get-TargetIdentityFingerprint {
    param([Parameter(Mandatory)][string]$Identifier)
    $canonical = ConvertTo-CanonicalGuid -Value $Identifier
    Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($canonical))
}

function Get-ExpectedNormalCreateGateValue {
    if (-not $script:Manifest.PSObject.Properties['release'] -or
        -not $script:Manifest.release.PSObject.Properties['reportedBaseline'] -or
        $script:Manifest.release.reportedBaseline.normalCreateEnabled -isnot [bool]) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $enabled = [string]([bool]$script:Manifest.release.reportedBaseline.normalCreateEnabled).ToString().ToLowerInvariant()
    "v1|enabled=$enabled|organizationId=$ExpectedOrganizationId"
}

function Assert-ReconcileJournal {
    param([Parameter(Mandatory)][object]$Journal)
    if ($null -eq $Journal) { Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE' }
    $requiredProperties = @(
        'schemaVersion', 'dispatchState', 'dispatchCount', 'retryCount', 'targetProfile',
        'targetEnvironmentIdentitySha256', 'targetOrganizationIdentitySha256',
        'packageIdentity', 'packageUniqueName', 'packageRecordIdentitySha256',
        'artifactSha256', 'preflightTopology'
    )
    if (@($requiredProperties | Where-Object { -not $Journal.PSObject.Properties[$_] }).Count -gt 0 -or
        $null -eq $Journal.preflightTopology) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    $topologyProperties = @(
        'packageRecordIdentitySha256', 'packageAssemblyIdentitySha256',
        'handlerTypeIdentitySha256', 'apiMetadataSha256',
        'legacyAssemblyIdentitySha256', 'legacyAssemblySha256', 'packageCount'
    )
    if (@($topologyProperties | Where-Object {
        -not $Journal.preflightTopology.PSObject.Properties[$_]
    }).Count -gt 0) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    $journalIsPatch = $Journal.PSObject.Properties['assemblyOnlyPatch'] -and [bool]$Journal.assemblyOnlyPatch
    $journalIsSecurityPreserving = $Journal.PSObject.Properties['securityPreservingUpdate'] -and
        [bool]$Journal.securityPreservingUpdate
    $securityPreservingUpdate = [bool](Test-SecurityPreservingDevelopmentUpdate)
    $expectedSecurityHash = if ($securityPreservingUpdate) {
        [string]$script:Manifest.securityPreservingUpdate.securityBaselineSha256
    } elseif ($AssemblyOnlyPatch -and $script:Manifest.PSObject.Properties['patchDeployment']) {
        [string]$script:Manifest.patchDeployment.securityBaselineSha256
    } else { '' }
    $securityBaselineMismatch = ($AssemblyOnlyPatch -or $securityPreservingUpdate) -and
        (-not $Journal.preflightTopology.PSObject.Properties['securityBaselineSha256'] -or
            [string]$Journal.preflightTopology.securityBaselineSha256 -cne $expectedSecurityHash)
    $normalCreateGateMismatch = $securityPreservingUpdate -and
        (-not $Journal.preflightTopology.PSObject.Properties['normalCreateGate'] -or
            [string]$Journal.preflightTopology.normalCreateGate -cne
                (Get-ExpectedNormalCreateGateValue))
    if ([bool]$AssemblyOnlyPatch -ne [bool]$journalIsPatch -or
        $securityPreservingUpdate -ne [bool]$journalIsSecurityPreserving -or
        $securityBaselineMismatch -or $normalCreateGateMismatch) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    $fingerprints = @(
        $Journal.targetEnvironmentIdentitySha256,
        $Journal.targetOrganizationIdentitySha256,
        $Journal.packageRecordIdentitySha256,
        $Journal.preflightTopology.packageRecordIdentitySha256,
        $Journal.preflightTopology.packageAssemblyIdentitySha256,
        $Journal.preflightTopology.handlerTypeIdentitySha256,
        $Journal.preflightTopology.apiMetadataSha256,
        $Journal.preflightTopology.legacyAssemblyIdentitySha256,
        $Journal.preflightTopology.legacyAssemblySha256
    )
    $packageCount = 0
    if (-not [int]::TryParse([string]$Journal.preflightTopology.packageCount, [ref]$packageCount) -or
        $packageCount -lt 1) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    $expectedJournalArtifactSha256 = if ($TargetProfile -ceq 'DEV' -and
        $DevelopmentSourceAheadOfFrozenRelease) {
        $ExpectedPackageSha256
    } else { $ExpectedPackageSha256 }
    $configurationSection = $Journal.PSObject.Properties['normalBusinessConfiguration']
    $activationState = if ($null -ne $configurationSection -and $null -ne $configurationSection.Value) {
        [string]$configurationSection.Value.activationState
    } else { '' }
    $recoveryState = if ($null -ne $configurationSection -and $null -ne $configurationSection.Value) {
        [string]$configurationSection.Value.recoveryState
    } else { '' }
    $configurationReconciliation = $Journal.dispatchState -ceq 'RECONCILED' -and
        ($activationState -in @('OUTCOME_AMBIGUOUS', 'ETAG_CONFLICT') -or
            $recoveryState -in @('OUTCOME_AMBIGUOUS', 'ETAG_CONFLICT'))
    $dispatchReconciliation = $Journal.PSObject.Properties['reconciliation']
    $dispatchPredicates = if ($null -eq $dispatchReconciliation) { $null } else { $dispatchReconciliation.Value }
    $requiredDispatchPredicates = @(
        'oneExistingPackage', 'expectedPluginTypeSetExact', 'packageAssemblyLinked',
        'expectedHandlerPackageBacked', 'customApiMetadataUnchanged', 'legacyAssemblyUntouched',
        'allProtectCandidateCoreStepsInactive', 'noActiveLegacyHandlers',
        'noActiveCandidateCoreProfilerWrappers', 'pluginTraceLogOff', 'noNewPluginPackage',
        'registeredPackageVersionUnchanged', 'assemblyVersionUpdated', 'modifiedOnAdvanced',
        'securityBaselineUnchanged', 'securityBaselineSha256'
    )
    $dispatchReconciliationComplete = $null -ne $dispatchPredicates -and
        @($requiredDispatchPredicates | Where-Object {
            -not $dispatchPredicates.PSObject.Properties[$_] -or
            ([string]$_ -ne 'securityBaselineSha256' -and
                $dispatchPredicates.PSObject.Properties[$_].Value -isnot [bool]) -or
            ([string]$_ -ne 'securityBaselineSha256' -and
                -not [bool]$dispatchPredicates.PSObject.Properties[$_].Value)
        }).Count -eq 0 -and
        [string]$dispatchPredicates.securityBaselineSha256 -ceq $expectedSecurityHash
    $packageConfirmedWithoutConfigurationEvidence =
        $TargetProfile -ceq 'PROD' -and
        [bool]$AssemblyOnlyPatch -and
        $Journal.dispatchState -ceq 'RECONCILED' -and
        $Journal.PSObject.Properties['finalClassification'] -and
        [string]$Journal.finalClassification -ceq 'DEPLOYMENT_CONFIRMED' -and
        $Journal.PSObject.Properties['pacExitClassification'] -and
        [string]$Journal.pacExitClassification -ceq 'PAC_SUCCESS_REPORTED' -and
        $dispatchReconciliationComplete -and
        ($null -eq $configurationSection -or $null -eq $configurationSection.Value)
    if ($Journal.schemaVersion -ne 1 -or
        ($Journal.dispatchState -cnotin @('OUTCOME_AMBIGUOUS', 'DISPATCH_RESERVED') -and
            -not $configurationReconciliation -and
            -not $packageConfirmedWithoutConfigurationEvidence) -or
        [int]$Journal.dispatchCount -ne 1 -or
        [int]$Journal.retryCount -ne 0 -or
        $Journal.targetProfile -cne $TargetProfile -or
        [bool]$Journal.developmentSourceAheadOfFrozenRelease -ne
            [bool]$DevelopmentSourceAheadOfFrozenRelease -or
        $Journal.packageUniqueName -cne $ExpectedPackageUniqueName -or
        [string]$Journal.packageIdentity -cne 'EXISTING_PLUGINPACKAGE_UNIQUE_MATCH' -or
        $Journal.targetEnvironmentIdentitySha256 -cne
            (Get-TargetIdentityFingerprint -Identifier $ExpectedEnvironmentId) -or
        $Journal.targetOrganizationIdentitySha256 -cne
            (Get-TargetIdentityFingerprint -Identifier $ExpectedOrganizationId) -or
        $Journal.artifactSha256 -cne $expectedJournalArtifactSha256 -or
        $Journal.artifactSha256 -cne $ExpectedPackageSha256 -or
        $Journal.packageRecordIdentitySha256 -notmatch '^[0-9a-f]{64}$' -or
        $Journal.preflightTopology.packageRecordIdentitySha256 -cne $Journal.packageRecordIdentitySha256 -or
        @($fingerprints | Where-Object { [string]$_ -notmatch '^[0-9a-f]{64}$' }).Count -gt 0) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
}

function New-PackageUpdaterJournal {
    param(
        [Parameter(Mandatory)][string]$Profile,
        [Parameter(Mandatory)][string]$UniqueName,
        [Parameter(Mandatory)][string]$ArtifactSha256,
        [Parameter(Mandatory)][string]$EnvironmentId,
        [Parameter(Mandatory)][string]$OrganizationId,
        [bool]$DevelopmentSourceAheadOfFrozenRelease = $false
    )
    [ordered]@{
        schemaVersion = 1
        createdAtUtc = [DateTime]::UtcNow.ToString('o')
        runId = [Guid]::NewGuid().ToString('D')
        targetProfile = $Profile
        developmentSourceAheadOfFrozenRelease = $DevelopmentSourceAheadOfFrozenRelease
        securityPreservingUpdate = [bool](Test-SecurityPreservingDevelopmentUpdate)
        targetEnvironmentIdentitySha256 = Get-TargetIdentityFingerprint -Identifier $EnvironmentId
        targetOrganizationIdentitySha256 = Get-TargetIdentityFingerprint -Identifier $OrganizationId
        packageIdentity = 'EXISTING_PLUGINPACKAGE_UNIQUE_MATCH'
        packageUniqueName = $UniqueName
        packageRecordIdentitySha256 = $null
        artifactSha256 = $ArtifactSha256
        rollbackArtifactSha256 = $null
        rollbackAssemblySha256 = $null
        dispatchState = 'PREFLIGHT_COMPLETE'
        dispatchCount = 0
        retryCount = 0
        pacExitClassification = 'NOT_RUN'
        preflightTopology = $null
        finalClassification = 'DEPLOYMENT_NOT_DISPATCHED'
        reconciliation = $null
    }
}

function Test-JournalCanReserveDispatch {
    param([Parameter(Mandatory)][object]$Journal)
    $Journal.dispatchCount -eq 0 -and
        $Journal.retryCount -eq 0 -and
        $Journal.dispatchState -ceq 'PREFLIGHT_COMPLETE' -and
        $Journal.finalClassification -ceq 'DEPLOYMENT_NOT_DISPATCHED'
}

function Set-JournalReserved {
    param([Parameter(Mandatory)][object]$Journal)
    if (-not (Test-JournalCanReserveDispatch -Journal $Journal)) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_CONSUMED'
    }
    $Journal.dispatchState = 'DISPATCH_RESERVED'
    $Journal.dispatchCount = 1
    $Journal.retryCount = 0
}

function Get-PacPushClassification {
    param(
        [Parameter(Mandatory)][bool]$ProcessStarted,
        [Parameter(Mandatory)][int]$ExitCode,
        [AllowEmptyString()][string]$StandardOutput,
        [AllowEmptyString()][string]$StandardError
    )
    if (-not $ProcessStarted) {
        return 'NOT_DISPATCHED'
    }
    $text = "$StandardOutput`n$StandardError"
    if ($ExitCode -eq 0 -and
        $text -match '(?is)(plugin\s*package|pluginpackage|plug-in\s*package).{0,100}(successfully|succeeded|updated|pushed)|(successfully|succeeded).{0,100}(plugin\s*package|pluginpackage|plug-in\s*package)') {
        return 'PAC_SUCCESS_REPORTED'
    }
    if ($ExitCode -ne 0 -and
        $text -match '(?im)^\s*(?:error|fatal):\s*(?:unknown command|missing required option|invalid value for option|could not find file|file not found)\b') {
        return 'PAC_CLEAR_COMMAND_REJECTION'
    }
    'PAC_RESULT_AMBIGUOUS'
}

function Get-PacExecutablePath {
    param([Parameter(Mandatory)][string]$Executable)
    $resolved = Get-Command -Name $Executable -ErrorAction SilentlyContinue
    if ($null -eq $resolved -or $resolved.CommandType -ne 'Application') {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $path = [IO.Path]::GetFullPath([string]$resolved.Source)
    if ([IO.Path]::GetFileNameWithoutExtension($path) -ine 'pac') {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $path
}

function Assert-PacCliVersion {
    param([Parameter(Mandatory)][string]$ExecutablePath)
    try {
        $script:PacVersionCheckCount++
        $output = @(& $ExecutablePath help 2>&1 | ForEach-Object { [string]$_ })
    } catch {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    if ($LASTEXITCODE -ne 0 -or
        ($output -join "`n") -notmatch [regex]::Escape([string]$script:Manifest.releaseTooling.pacCliVersion)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
}

function Write-NewJournal {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object]$Journal
    )
    $fullPath = [IO.Path]::GetFullPath($Path)
    $parent = Split-Path -Parent $fullPath
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
        Stop-PackageUpdater 'PACKAGE_JOURNAL_PATH_INVALID'
    }
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $Journal -Depth 20)
    )
    try {
        $stream = [IO.File]::Open($fullPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try { $stream.Write($bytes, 0, $bytes.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
    } catch {
        if (Test-Path -LiteralPath $fullPath) {
            Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS'
        }
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_WRITE_FAILED'
    }
}

function Save-ExistingJournal {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object]$Journal
    )
    $fullPath = [IO.Path]::GetFullPath($Path)
    $temporaryPath = "$fullPath.$([Guid]::NewGuid().ToString('N')).tmp"
    try {
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-Json -InputObject $Journal -Depth 20))
        $stream = [IO.File]::Open($temporaryPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        [IO.File]::Move($temporaryPath, $fullPath, $true)
    } catch {
        if (Test-Path -LiteralPath $temporaryPath -PathType Leaf) {
            try { [IO.File]::Delete($temporaryPath) }
            catch { Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_TEMP_CLEANUP_FAILED' }
        }
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_WRITE_FAILED'
    }
}

function Invoke-OneShotDispatchStateMachine {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][object]$Journal,
        [Parameter(Mandatory)][scriptblock]$Dispatch,
        [Parameter(Mandatory)][scriptblock]$Reconcile,
        [string]$ExpectedAssemblyVersion,
        [string]$ExpectedPackageVersion
    )
    if (Test-Path -LiteralPath $Path) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS'
    }
    Set-JournalReserved -Journal $Journal
    Write-NewJournal -Path $Path -Journal $Journal

    $dispatchResult = $null
    try { $dispatchResult = & $Dispatch }
    catch {
        $Journal.dispatchState = 'OUTCOME_AMBIGUOUS'
        $Journal.pacExitClassification = 'PROCESS_OR_OUTPUT_UNCERTAIN'
        $Journal.finalClassification = 'DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        Save-ExistingJournal -Path $Path -Journal $Journal
        return [pscustomobject]@{
            Result = $Journal.finalClassification
            DispatchCount = 1
            RetryCount = 0
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            PacIdentityCheckCount = $script:PacIdentityCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount + 1
            JournalCreated = $true
        }
    }

    $Journal.pacExitClassification = [string]$dispatchResult.Classification
    if ($dispatchResult.Classification -ceq 'NOT_DISPATCHED') {
        $Journal.dispatchState = 'PROCESS_NOT_STARTED'
        $Journal.dispatchCount = 0
        $Journal.finalClassification = 'DEPLOYMENT_NOT_DISPATCHED'
        Save-ExistingJournal -Path $Path -Journal $Journal
        return [pscustomobject]@{
            Result = $Journal.finalClassification
            DispatchCount = 0
            RetryCount = 0
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            PacIdentityCheckCount = $script:PacIdentityCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount
            JournalCreated = $true
        }
    }
    if ($dispatchResult.Classification -ceq 'PAC_CLEAR_COMMAND_REJECTION') {
        $Journal.dispatchState = 'PAC_REJECTED'
        $Journal.finalClassification = 'PACKAGE_UPDATE_REJECTED'
        Save-ExistingJournal -Path $Path -Journal $Journal
        return [pscustomobject]@{
            Result = $Journal.finalClassification
            DispatchCount = 1
            RetryCount = 0
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            PacIdentityChecks = $script:PacIdentityCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount + $script:DispatchCount
            JournalCreated = $true
        }
    }
    if ($dispatchResult.Classification -cne 'PAC_SUCCESS_REPORTED') {
        $Journal.dispatchState = 'OUTCOME_AMBIGUOUS'
        $Journal.finalClassification = 'DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        Save-ExistingJournal -Path $Path -Journal $Journal
        return [pscustomobject]@{
            Result = $Journal.finalClassification
            DispatchCount = 1
            RetryCount = 0
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount + $script:DispatchCount
            JournalCreated = $true
        }
    }

    try {
        $after = & $Reconcile
        $same = Test-SnapshotEquivalent -Before $Journal.preflightTopology -After $after `
            -ExpectedAssemblyVersion $ExpectedAssemblyVersion -ExpectedPackageVersion $ExpectedPackageVersion
        $Journal.reconciliation = Get-SanitizedTopologyPredicates -Snapshot $after
        if (-not $same) {
            throw [InvalidOperationException]::new('TOPOLOGY_RECONCILIATION_FAILED')
        }
        $Journal.dispatchState = 'RECONCILED'
        $Journal.finalClassification = 'DEPLOYMENT_CONFIRMED'
    } catch {
        $Journal.dispatchState = 'OUTCOME_AMBIGUOUS'
        $Journal.finalClassification = 'DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
    }
    Save-ExistingJournal -Path $Path -Journal $Journal
    [pscustomobject]@{
        Result = $Journal.finalClassification
        DispatchCount = 1
        RetryCount = 0
        ReadOnlyRequestCount = $script:ReadRequestCount
        PacVersionCheckCount = $script:PacVersionCheckCount
        PacIdentityCheckCount = $script:PacIdentityCheckCount
        NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount + $script:DispatchCount
        JournalCreated = $true
    }
}

function Get-SanitizedTopologyPredicates {
    param([Parameter(Mandatory)][object]$Snapshot)
    $predicates = [ordered]@{
        oneExistingPackage = [bool]$Snapshot.OneExistingPackage
        expectedPluginTypeSetExact = [bool]$Snapshot.ExpectedPluginTypeSetExact
        packageAssemblyLinked = [bool]$Snapshot.PackageAssemblyLinked
        expectedHandlerPackageBacked = [bool]$Snapshot.ExpectedHandlerPackageBacked
        customApiMetadataUnchanged = [bool]$Snapshot.CustomApiMetadataUnchanged
        legacyAssemblyUntouched = [bool]$Snapshot.LegacyAssemblyUntouched
        allProtectCandidateCoreStepsInactive = [bool]$Snapshot.AllProtectCandidateCoreStepsInactive
        noActiveLegacyHandlers = [bool]$Snapshot.NoActiveLegacyHandlers
        noActiveCandidateCoreProfilerWrappers = [bool]$Snapshot.NoActiveCandidateCoreProfilerWrappers
        pluginTraceLogOff = [bool]$Snapshot.PluginTraceLogOff
        noNewPluginPackage = [bool]$Snapshot.NoNewPluginPackage
        registeredPackageVersionUnchanged = [bool]$Snapshot.RegisteredPackageVersionUnchanged
        assemblyVersionUpdated = [bool]$Snapshot.AssemblyVersionUpdated
        modifiedOnAdvanced = [bool]$Snapshot.ModifiedOnAdvanced
        serverPackageBytesAvailable = [bool]$Snapshot.ServerPackageBytesAvailable
    }
    if ($AssemblyOnlyPatch -or (Test-SecurityPreservingDevelopmentUpdate)) {
        $predicates.securityBaselineUnchanged = [bool]$Snapshot.SecurityBaselineUnchanged
        $predicates.securityBaselineSha256 = [string]$Snapshot.SecurityBaselineSha256
    }
    if (Test-SecurityPreservingDevelopmentUpdate) {
        $predicates.normalCreateGateUnchanged = [string]$Snapshot.NormalCreateGate -ceq
            (Get-ExpectedNormalCreateGateValue)
    }
    $predicates
}

function Test-SnapshotEquivalent {
    param(
        [Parameter(Mandatory)][object]$Before,
        [Parameter(Mandatory)][object]$After,
        [string]$ExpectedAssemblyVersion = (Get-ManifestAssemblyVersion),
        [string]$ExpectedPackageVersion = (Get-ManifestRegisteredPackageVersion)
    )
    if ([string]::IsNullOrWhiteSpace($ExpectedAssemblyVersion)) {
        $ExpectedAssemblyVersion = Get-ManifestAssemblyVersion
    }
    if ([string]::IsNullOrWhiteSpace($ExpectedPackageVersion)) {
        $ExpectedPackageVersion = Get-ManifestRegisteredPackageVersion
    }
    $packageFingerprint = if ($Before.PSObject.Properties['PackageIdFingerprint']) {
        [string]$Before.PackageIdFingerprint
    } else { [string]$Before.packageRecordIdentitySha256 }
    $assemblyFingerprint = if ($Before.PSObject.Properties['AssemblyId']) {
        Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$Before.AssemblyId).ToLowerInvariant()))
    } else { [string]$Before.packageAssemblyIdentitySha256 }
    $handlerFingerprint = if ($Before.PSObject.Properties['HandlerTypeId']) {
        Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$Before.HandlerTypeId).ToLowerInvariant()))
    } else { [string]$Before.handlerTypeIdentitySha256 }
    $legacyFingerprint = if ($Before.PSObject.Properties['LegacyAssemblyId']) {
        Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$Before.LegacyAssemblyId).ToLowerInvariant()))
    } else { [string]$Before.legacyAssemblyIdentitySha256 }
    $packageCount = if ($Before.PSObject.Properties['PackageCount']) {
        [int]$Before.PackageCount
    } else { [int]$Before.packageCount }
    $apiMetadataFingerprint = if ($Before.PSObject.Properties['ApiMetadataSha256']) {
        [string]$Before.ApiMetadataSha256
    } else { [string]$Before.apiMetadataSha256 }
    $legacyAssemblyHash = if ($Before.PSObject.Properties['LegacyAssemblySha256']) {
        [string]$Before.LegacyAssemblySha256
    } else { [string]$Before.legacyAssemblySha256 }
    $versionValid = $true
    if ($After.PSObject.Properties['AssemblyVersion']) {
        $versionValid = [string]$After.AssemblyVersion -ceq $ExpectedAssemblyVersion -and
            [string]$After.PackageVersion -ceq $ExpectedPackageVersion
    }
    $identityValid = [string]$After.PackageIdFingerprint -ceq $packageFingerprint -and
        (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$After.AssemblyId).ToLowerInvariant()))) -ceq $assemblyFingerprint -and
        (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$After.HandlerTypeId).ToLowerInvariant()))) -ceq $handlerFingerprint -and
        (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$After.LegacyAssemblyId).ToLowerInvariant()))) -ceq $legacyFingerprint -and
        [int]$After.PackageCount -eq $packageCount -and
        [string]$After.ApiMetadataSha256 -ceq $apiMetadataFingerprint -and
        [string]$After.LegacyAssemblySha256 -ceq $legacyAssemblyHash -and
        $versionValid
    $requiredPredicates = @(
        'OneExistingPackage', 'ExpectedPluginTypeSetExact', 'SamePackageRecord', 'PackageAssemblyLinked',
        'SamePackageAssembly', 'ExpectedHandlerPackageBacked', 'SameHandlerType',
        'CustomApiMetadataUnchanged', 'LegacyAssemblyUntouched',
        'AllProtectCandidateCoreStepsInactive', 'NoActiveLegacyHandlers', 'NoActiveCandidateCoreProfilerWrappers',
        'PluginTraceLogOff', 'NoNewPluginPackage', 'RegisteredPackageVersionUnchanged'
    )
    $predicatesValid = @($requiredPredicates | Where-Object { -not [bool]$After.$_ }).Count -eq 0
    $assemblyVersionMatches = if ($ExpectedAssemblyVersion -ceq (Get-ManifestAssemblyVersion)) {
        [bool]$After.AssemblyVersionUpdated
    } else { [string]$After.AssemblyVersion -ceq $ExpectedAssemblyVersion }
    $predicatesValid = $predicatesValid -and $assemblyVersionMatches
    if ($AssemblyOnlyPatch -or (Test-SecurityPreservingDevelopmentUpdate)) {
        $predicatesValid = $predicatesValid -and [bool]$After.SecurityBaselineUnchanged -and
            [string]$After.SecurityBaselineSha256 -ceq [string]$Before.securityBaselineSha256
    }
    if (Test-SecurityPreservingDevelopmentUpdate) {
        $predicatesValid = $predicatesValid -and
            [string]$Before.NormalCreateGate -ceq
                (Get-ExpectedNormalCreateGateValue) -and
            [string]$After.NormalCreateGate -ceq [string]$Before.NormalCreateGate
    }
    $identityValid -and $predicatesValid
}

function Get-PacTargetIdentity {
    param([Parameter(Mandatory)][string]$Executable)
    $executablePath = Get-PacExecutablePath -Executable $Executable
    Assert-PacCliVersion -ExecutablePath $executablePath
    try {
        $script:PacIdentityCheckCount++
        $output = @(& $executablePath env who 2>&1 | ForEach-Object { [string]$_ })
    }
    catch { Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH' }
    if ($LASTEXITCODE -ne 0) { Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH' }
    $text = $output -join "`n"
    $url = [regex]::Match($text, '(?m)^\s*Org URL:\s*(\S+)')
    $orgId = [regex]::Match($text, '(?m)^\s*Org ID:\s*([0-9a-fA-F-]{36})')
    $environmentId = [regex]::Match($text, '(?m)^\s*Environment ID:\s*([0-9a-fA-F-]{36})')
    $userId = [regex]::Match($text, '(?m)^\s*User ID:\s*([0-9a-fA-F-]{36})')
    $email = [regex]::Match($text, '(?m)^\s*User Email:\s*(\S+)')
    $name = [regex]::Match($text, '(?m)^\s*Friendly Name:\s*(.+?)\s*$')
    if (-not ($url.Success -and $orgId.Success -and $environmentId.Success -and
        $userId.Success -and $email.Success -and $name.Success)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    [pscustomobject]@{
        OrganizationUrl = ConvertTo-NormalizedOrganizationUrl -Value $url.Groups[1].Value
        OrganizationId = ConvertTo-CanonicalGuid -Value $orgId.Groups[1].Value
        EnvironmentId = ConvertTo-CanonicalGuid -Value $environmentId.Groups[1].Value
        UserId = ConvertTo-CanonicalGuid -Value $userId.Groups[1].Value
        UserEmail = $email.Groups[1].Value
        EnvironmentName = $name.Groups[1].Value
    }
}

function Get-ValidatedDataverseToken {
    param(
        [Parameter(Mandatory)][string]$TargetUrl,
        [Parameter(Mandatory)][string]$PacUserEmail
    )
    try {
        if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
        Import-Module Az.Accounts -ErrorAction Stop
        $context = Get-AzContext -ErrorAction Stop
        if ($null -eq $context -or $context.Account.Type -ne 'User' -or
            $context.Account.Id -ine $PacUserEmail) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
        $result = Get-AzAccessToken -ResourceUrl $TargetUrl -AsSecureString -ErrorAction Stop
        if ($result.Token -isnot [Security.SecureString]) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
        $token = ConvertFrom-SecureString -SecureString $result.Token -AsPlainText
        $parts = $token.Split('.')
        if ($parts.Count -ne 3) { Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH' }
        $payload = $parts[1].Replace('-', '+').Replace('_', '/')
        switch ($payload.Length % 4) { 2 { $payload += '==' } 3 { $payload += '=' } }
        $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
        $audience = [Uri]([string]$claims.aud)
        if ($claims.tid -ine $context.Tenant.Id -or $audience.Authority -ine ([Uri]$TargetUrl).Authority -or
            'user_impersonation' -notin @(([string]$claims.scp) -split '\s+') -or
            [DateTimeOffset]::FromUnixTimeSeconds([long]$claims.exp) -le [DateTimeOffset]::UtcNow) {
            Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
        }
        $token
    } catch {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
}

function Invoke-DataverseGet {
    param([Parameter(Mandatory)][string]$Path)
    $uri = [Uri]($script:ApiRoot + $Path)
    Invoke-DataverseUriGet -Uri $uri
}

function Invoke-DataverseUriGet {
    param([Parameter(Mandatory)][Uri]$Uri)
    $uri = $Uri
    if ($uri.Scheme -cne 'https' -or $uri.Authority -ine ([Uri]$OrganizationUrl).Authority -or
        $uri.AbsolutePath -notmatch '^/api/data/v9\.2/' -or
        -not [string]::IsNullOrEmpty($uri.UserInfo) -or
        -not [string]::IsNullOrEmpty($uri.Fragment)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    try {
        $script:ReadRequestCount++
        Invoke-RestMethod -Uri $uri -Method GET -Headers @{
            Authorization = "Bearer $script:AccessToken"
            Accept = 'application/json'
            'OData-Version' = '4.0'
            'OData-MaxVersion' = '4.0'
            Consistency = 'Strong'
        } -MaximumRetryCount 0 -MaximumRedirection 0 -TimeoutSec 120 -ErrorAction Stop
    } catch {
        Stop-PackageUpdater 'PACKAGE_READ_ONLY_PREFLIGHT_FAILED'
    }
}

function Get-DataverseRows {
    param([Parameter(Mandatory)][string]$Path)
    $next = [Uri]($script:ApiRoot + $Path)
    $rows = [Collections.Generic.List[object]]::new()
    while ($next) {
        $page = Invoke-DataverseUriGet -Uri $next
        if ($null -eq $page -or $null -eq $page.PSObject.Properties['value']) {
            Stop-PackageUpdater 'PACKAGE_READ_ONLY_PREFLIGHT_FAILED'
        }
        foreach ($row in @($page.value)) { $rows.Add($row) }
        $nextLinkProperty = $page.PSObject.Properties['@odata.nextLink']
        $nextLink = if ($null -eq $nextLinkProperty) { '' } else { [string]$nextLinkProperty.Value }
        if ($nextLink) { $next = [Uri]$nextLink } else { $next = $null }
    }
    $rows.ToArray()
}

function Assert-ExternalInputPath {
    param([Parameter(Mandatory)][string]$Path)
    $fullPath = [IO.Path]::GetFullPath($Path)
    $relativePath = [IO.Path]::GetRelativePath($script:Root, $fullPath)
    if ($relativePath -eq '.' -or
        (-not [IO.Path]::IsPathRooted($relativePath) -and $relativePath -notmatch '^\.\.(\\|$)')) {
        Stop-PackageUpdater 'PACKAGE_PROTECTED_INPUT_PATH_REQUIRED'
    }
    $fullPath
}

function Get-NormalBusinessConfiguration {
    $definitions = @(Get-PagedRows -Path "environmentvariabledefinitions?`$select=environmentvariabledefinitionid,schemaname,statecode&`$filter=schemaname eq 'os_sr_ncrcfg'")
    if ($definitions.Count -ne 1 -or [int]$definitions[0].statecode -ne 0) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
    }
    $definitionId = ConvertTo-CanonicalGuid -Value ([string]$definitions[0].environmentvariabledefinitionid)
    $values = @(Get-PagedRows -Path "environmentvariablevalues?`$select=environmentvariablevalueid,value,statecode,_environmentvariabledefinitionid_value&`$filter=_environmentvariabledefinitionid_value eq $definitionId")
    if ($values.Count -ne 1 -or [int]$values[0].statecode -ne 0 -or
        (ConvertTo-CanonicalGuid -Value ([string]$values[0]._environmentvariabledefinitionid_value)) -cne $definitionId) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
    }
    $valueId = ConvertTo-CanonicalGuid -Value ([string]$values[0].environmentvariablevalueid)
    $row = Invoke-DataverseGet -Path "environmentvariablevalues($valueId)?`$select=environmentvariablevalueid,value,statecode,_environmentvariabledefinitionid_value"
    $value = [string]$row.value
    $etag = [string]$row.'@odata.etag'
    if ((ConvertTo-CanonicalGuid -Value ([string]$row.environmentvariablevalueid)) -cne $valueId -or
        (ConvertTo-CanonicalGuid -Value ([string]$row._environmentvariabledefinitionid_value)) -cne $definitionId -or
        [int]$row.statecode -ne 0 -or [string]::IsNullOrWhiteSpace($value)) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
    }
    [pscustomobject]@{
        DefinitionId = $definitionId
        ValueRecordId = $valueId
        Value = $value
        ValueSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($value))
        ETag = $etag
        Version = ($value -split '\|', 2)[0]
    }
}

function Test-NormalBusinessConfiguration {
    param(
        [Parameter(Mandatory)][string]$Value,
        [Parameter(Mandatory)][ValidateSet('v1', 'v2')][string]$Version
    )
    $fields = $Value.Split('|')
    if ($Version -ceq 'v1') {
        if ($fields.Count -ne 3 -or $fields[0] -cne 'v1' -or
            $fields[1] -cnotmatch '^enabled=(true|false)$' -or
            $fields[2] -cnotmatch '^organizationId=[0-9a-fA-F-]{36}$') { return $false }
        $organization = [Guid]::Empty
        return [Guid]::TryParseExact($fields[2].Substring('organizationId='.Length), 'D', [ref]$organization) -and
            $organization -ne [Guid]::Empty -and
            $organization.ToString('D') -ceq (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId)
    }
    if ($fields.Count -ne 5 -or $fields[0] -cne 'v2' -or
        $fields[1] -cne 'enabled=true' -or
        $fields[2] -cnotmatch '^organizationId=[0-9a-fA-F-]{36}$' -or
        $fields[3] -cnotmatch '^firstActor=[0-9a-fA-F-]{36}$' -or
        $fields[4] -cnotmatch '^secondActor=[0-9a-fA-F-]{36}$') { return $false }
    $organization = [Guid]::Empty
    $firstActor = [Guid]::Empty
    $secondActor = [Guid]::Empty
    [Guid]::TryParseExact($fields[2].Substring('organizationId='.Length), 'D', [ref]$organization) -and
        [Guid]::TryParseExact($fields[3].Substring('firstActor='.Length), 'D', [ref]$firstActor) -and
        [Guid]::TryParseExact($fields[4].Substring('secondActor='.Length), 'D', [ref]$secondActor) -and
        $organization -ne [Guid]::Empty -and $firstActor -ne [Guid]::Empty -and
        $secondActor -ne [Guid]::Empty -and $firstActor -ne $secondActor -and
        $organization.ToString('D') -ceq (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId)
}

function Test-ExactBaselineNormalBusinessConfiguration {
    param(
        [Parameter(Mandatory)][string]$BaselineValue,
        [Parameter(Mandatory)][string]$CurrentValue
    )
    if ($BaselineValue -cne $CurrentValue) { return $false }
    $version = ($CurrentValue -split '\|', 2)[0]
    if ($version -notin @('v1', 'v2')) { return $false }
    Test-NormalBusinessConfiguration -Value $CurrentValue -Version $version
}

function Get-NormalBusinessPolicyEvidence {
    param([Parameter(Mandatory)][string]$Path)
    $fullPath = Assert-ExternalInputPath -Path $Path
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_INPUT_REQUIRED'
    }
    $bytes = [IO.File]::ReadAllBytes($fullPath)
    $value = [Text.UTF8Encoding]::new($false, $true).GetString($bytes).TrimEnd("`r", "`n")
    if ($value.Contains("`r") -or $value.Contains("`n") -or
        -not (Test-NormalBusinessConfiguration -Value $value -Version 'v2')) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_INPUT_INVALID'
    }
    [pscustomobject]@{
        Value = $value
        Sha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($value))
    }
}

function Protect-LocalConfigurationValue {
    param([Parameter(Mandatory)][string]$Value)
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        Stop-PackageUpdater 'PACKAGE_PROTECTED_INPUT_PATH_REQUIRED'
    }
    ConvertFrom-SecureString -SecureString (ConvertTo-SecureString -String $Value -AsPlainText -Force)
}

function Unprotect-LocalConfigurationValue {
    param([Parameter(Mandatory)][string]$ProtectedValue)
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        Stop-PackageUpdater 'PACKAGE_PROTECTED_INPUT_PATH_REQUIRED'
    }
    $secure = ConvertTo-SecureString -String $ProtectedValue
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
}

function Get-HttpStatusCode {
    param([Parameter(Mandatory)][object]$ErrorRecord)
    $responseProperty = $ErrorRecord.Exception.PSObject.Properties['Response']
    if ($null -eq $responseProperty -or $null -eq $responseProperty.Value) { return 0 }
    $statusProperty = $responseProperty.Value.PSObject.Properties['StatusCode']
    if ($null -eq $statusProperty -or $null -eq $statusProperty.Value) { return 0 }
    [int]$statusProperty.Value
}

function Invoke-DataverseConditionalPatch {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ETag,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Body
    )
    if ([string]::IsNullOrWhiteSpace($ETag) -or $ETag -ceq '*' -or
        $Path -notmatch '^environmentvariablevalues\([0-9a-fA-F-]{36}\)$' -or
        $Body.Count -ne 1 -or -not $Body.Contains('value')) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_WRITE_REJECTED'
    }
    $uri = [Uri]($script:ApiRoot + $Path)
    if ($uri.Scheme -cne 'https' -or $uri.Authority -ine ([Uri]$OrganizationUrl).Authority) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    try {
        $script:ConfigurationDispatchCount++
        Invoke-RestMethod -Uri $uri -Method PATCH -Headers @{
            Authorization = "Bearer $script:AccessToken"
            Accept = 'application/json'
            'OData-Version' = '4.0'
            'OData-MaxVersion' = '4.0'
            'If-Match' = $ETag
        } -ContentType 'application/json; charset=utf-8' `
            -Body (ConvertTo-Json -InputObject $Body -Compress) `
            -MaximumRetryCount 0 -MaximumRedirection 0 -TimeoutSec 120 -ErrorAction Stop | Out-Null
        'PATCH_ACCEPTED'
    } catch {
        if ((Get-HttpStatusCode -ErrorRecord $_) -eq 412) { return 'ETAG_CONFLICT' }
        throw [InvalidOperationException]::new('PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS')
    }
}

function Assert-ProductionApprovalEvidence {
    param(
        [Parameter(Mandatory)][ValidateSet('DEPLOY', 'RECOVER', 'RECONCILE', 'CONTINUE_CONFIGURATION')][string]$Operation,
        [string]$NormalBusinessPolicySha256,
        [string]$ReconciliationEvidenceSha256,
        [string]$SourceJournalSha256
    )
    if ([string]::IsNullOrWhiteSpace($ApprovalEvidencePath)) {
        Stop-PackageUpdater 'PRODUCTION_APPROVAL_REQUIRED'
    }
    $path = Assert-ExternalInputPath -Path $ApprovalEvidencePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Stop-PackageUpdater 'PRODUCTION_APPROVAL_REQUIRED'
    }
    try { $approval = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json }
    catch { Stop-PackageUpdater 'PRODUCTION_APPROVAL_REQUIRED' }
    $requiredProperties = @(
        'schemaVersion', 'operation', 'environmentName', 'organizationUrl',
        'environmentId', 'organizationId', 'ownerApproved', 'approvalReference',
        'backupRecoveryConfirmed', 'rollbackPlanConfirmed', 'packageSha256',
        'rollbackPackageSha256', 'normalBusinessPolicySha256'
    )
    if ($Operation -ceq 'RECONCILE') {
        $requiredProperties += 'sourceJournalSha256'
    }
    $expectedOperation = switch ($Operation) {
        'DEPLOY' { 'CORE_1_0_16_ASSEMBLY_AND_V2_CONFIGURATION' }
        'RECOVER' { 'CORE_1_0_13_AND_V1_CONFIGURATION_RECOVERY' }
        'RECONCILE' { 'CORE_PACKAGE_CONFIGURATION_READ_ONLY_RECONCILIATION' }
        'CONTINUE_CONFIGURATION' { 'CORE_1_0_16_CONFIGURATION_ONLY_CONTINUATION' }
    }
    $reconciliationEvidenceMatches = $Operation -cne 'CONTINUE_CONFIGURATION' -or
        ($approval.PSObject.Properties['reconciliationEvidenceSha256'] -and
            [string]$approval.reconciliationEvidenceSha256 -ceq $ReconciliationEvidenceSha256)
    $sourceJournalMatches = $Operation -cne 'RECONCILE' -or
        ($approval.PSObject.Properties['sourceJournalSha256'] -and
            [string]$approval.sourceJournalSha256 -ceq $SourceJournalSha256)
    if (@($requiredProperties | Where-Object { -not $approval.PSObject.Properties[$_] }).Count -gt 0 -or
        [int]$approval.schemaVersion -ne 1 -or
        [string]$approval.operation -cne $expectedOperation -or
        [string]$approval.environmentName -cne [string]$script:Manifest.releaseCandidate.target.environmentName -or
        (ConvertTo-NormalizedOrganizationUrl -Value ([string]$approval.organizationUrl)) -cne
            (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        (ConvertTo-CanonicalGuid -Value ([string]$approval.environmentId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$approval.organizationId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId) -or
        $approval.ownerApproved -isnot [bool] -or -not $approval.ownerApproved -or
        [string]::IsNullOrWhiteSpace([string]$approval.approvalReference) -or
        $approval.backupRecoveryConfirmed -isnot [bool] -or -not $approval.backupRecoveryConfirmed -or
        $approval.rollbackPlanConfirmed -isnot [bool] -or -not $approval.rollbackPlanConfirmed -or
        [string]$approval.packageSha256 -cne [string]$script:Manifest.candidateCore.packageSha256 -or
        [string]$approval.rollbackPackageSha256 -cne
            [string]$script:Manifest.candidateCore.rollbackArtifact.packageSha256 -or
        [string]$approval.normalBusinessPolicySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        (-not [string]::IsNullOrWhiteSpace($NormalBusinessPolicySha256) -and
            [string]$approval.normalBusinessPolicySha256 -cne $NormalBusinessPolicySha256) -or
        -not $reconciliationEvidenceMatches -or -not $sourceJournalMatches) {
        Stop-PackageUpdater 'PRODUCTION_APPROVAL_REQUIRED'
    }
    $approval
}

function Read-ProductionRecoverySource {
    param([Parameter(Mandatory)][string]$Path)
    $fullPath = Assert-ExternalInputPath -Path $Path
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        Stop-PackageUpdater 'PACKAGE_RECOVERY_SOURCE_JOURNAL_REQUIRED'
    }
    try { $source = Get-Content -LiteralPath $fullPath -Raw | ConvertFrom-Json }
    catch { Stop-PackageUpdater 'PACKAGE_RECOVERY_SOURCE_JOURNAL_INVALID' }
    $configurationProperty = $source.PSObject.Properties['normalBusinessConfiguration']
    $configuration = if ($null -eq $configurationProperty) { $null } else { $configurationProperty.Value }
    if ($source.schemaVersion -ne 1 -or $source.targetProfile -cne 'PROD' -or
        $source.artifactSha256 -cne [string]$script:Manifest.candidateCore.packageSha256 -or
        -not $source.PSObject.Properties['assemblyOnlyPatch'] -or -not [bool]$source.assemblyOnlyPatch -or
        [int]$source.dispatchCount -ne 1 -or
        $source.packageIdentity -cne 'EXISTING_PLUGINPACKAGE_UNIQUE_MATCH' -or
        [string]$source.packageRecordIdentitySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        $null -eq $source.preflightTopology -or
        [string]$source.preflightTopology.packageRecordIdentitySha256 -cne
            [string]$source.packageRecordIdentitySha256 -or
        $source.targetEnvironmentIdentitySha256 -cne (Get-TargetIdentityFingerprint -Identifier $ExpectedEnvironmentId) -or
        $source.targetOrganizationIdentitySha256 -cne (Get-TargetIdentityFingerprint -Identifier $ExpectedOrganizationId) -or
        $null -eq $configuration -or
        [string]$configuration.previousValueProtected -ceq '' -or
        [string]$configuration.previousValueSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$configuration.valueRecordIdentitySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$configuration.definitionIdentitySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$configuration.policySha256 -cnotmatch '^[0-9a-f]{64}$') {
        Stop-PackageUpdater 'PACKAGE_RECOVERY_SOURCE_JOURNAL_INVALID'
    }
    try { $previousValue = Unprotect-LocalConfigurationValue -ProtectedValue ([string]$configuration.previousValueProtected) }
    catch { Stop-PackageUpdater 'PACKAGE_RECOVERY_SOURCE_JOURNAL_INVALID' }
    if ((Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($previousValue))) -cne
        [string]$configuration.previousValueSha256 -or
        -not (Test-NormalBusinessConfiguration -Value $previousValue -Version 'v1')) {
        Stop-PackageUpdater 'PACKAGE_RECOVERY_SOURCE_JOURNAL_INVALID'
    }
    [pscustomobject]@{
        Journal = $source
        PreviousValue = $previousValue
        Configuration = $configuration
    }
}

function Assert-ApprovedTargetEvidence {
    param([Parameter(Mandatory)][string]$Profile)
    if ($Profile -cne 'TEST') {
        Stop-PackageUpdater 'TEST_TARGET_APPROVAL_REQUIRED'
    }
    if (-not (Test-Path -LiteralPath $ApprovalEvidencePath -PathType Leaf) -or
        -not (Test-Path -LiteralPath $ManagedSolutionArtifactPath -PathType Leaf)) {
        Stop-PackageUpdater 'TEST_TARGET_APPROVAL_REQUIRED'
    }
    try {
        $approval = Get-Content -LiteralPath $ApprovalEvidencePath -Raw | ConvertFrom-Json
    } catch {
        Stop-PackageUpdater 'TEST_TARGET_APPROVAL_REQUIRED'
    }
    if ($approval.mode -cne $Profile -or
        (ConvertTo-NormalizedOrganizationUrl -Value ([string]$approval.organizationUrl)) -cne
            (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        (ConvertTo-CanonicalGuid -Value ([string]$approval.environmentId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$approval.organizationId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $gate = & (Join-Path $script:Root 'scripts\Test-BsoRsTestRehearsalGate.ps1') `
        -TestApprovalEvidencePath $ApprovalEvidencePath `
        -ManagedArtifactPath $ManagedSolutionArtifactPath
    if ($gate.Result -cne 'TEST_REHEARSAL_PREFLIGHT_READY_NOT_EXECUTED') {
        Stop-PackageUpdater 'TEST_TARGET_APPROVAL_REQUIRED'
    }
    if ([string]$approval.solutionUniqueName -cne $ExpectedSolutionUniqueName -or
        [string]$approval.solutionVersion -cne [string]$script:Manifest.solution.version) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $approval
}

function Get-PagedRows {
    param([Parameter(Mandatory)][string]$Path)
    Get-DataverseRows -Path $Path
}

function Get-ExactNormalCreateGate {
    $definitions = @(Get-PagedRows -Path "environmentvariabledefinitions?`$select=environmentvariabledefinitionid,schemaname,statecode&`$filter=schemaname eq 'os_sr_ncrcfg'")
    if ($definitions.Count -ne 1 -or [int]$definitions[0].statecode -ne 0) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $values = @(Get-PagedRows -Path "environmentvariablevalues?`$select=value,statecode,_environmentvariabledefinitionid_value&`$filter=_environmentvariabledefinitionid_value eq $($definitions[0].environmentvariabledefinitionid) and statecode eq 0")
    $expected = Get-ExpectedNormalCreateGateValue
    if ($values.Count -ne 1 -or [string]$values[0].value -cne $expected) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    [string]$values[0].value
}

function Get-ApiMetadataSnapshot {
    param([Parameter(Mandatory)][string]$UniqueName)
    $apis = @(Get-PagedRows -Path "customapis?`$select=customapiid,uniquename,name,displayname,description,executeprivilegename,bindingtype,isfunction,isprivate,allowedcustomprocessingsteptype,_plugintypeid_value&`$filter=uniquename eq '$UniqueName'")
    if ($apis.Count -ne 1 -or $apis[0].uniquename -cne $UniqueName) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $api = $apis[0]
    $inputs = @(Get-PagedRows -Path "customapirequestparameters?`$filter=_customapiid_value eq $($api.customapiid)")
    $outputs = @(Get-PagedRows -Path "customapiresponseproperties?`$filter=_customapiid_value eq $($api.customapiid)")
    $canonical = [ordered]@{
        customapiid = [string]$api.customapiid
        uniquename = [string]$api.uniquename
        name = [string]$api.name
        displayname = [string]$api.displayname
        description = [string]$api.description
        executeprivilegename = [string]$api.executeprivilegename
        bindingtype = [int]$api.bindingtype
        isfunction = [bool]$api.isfunction
        isprivate = [bool]$api.isprivate
        allowedcustomprocessingsteptype = [int]$api.allowedcustomprocessingsteptype
        handlerTypeId = [string]$api._plugintypeid_value
        inputs = @($inputs | Sort-Object uniquename | ForEach-Object {
            [ordered]@{ uniquename = [string]$_.uniquename; type = [int]$_.type; isoptional = [bool]$_.isoptional; logicalentityname = [string]$_.logicalentityname }
        })
        outputs = @($outputs | Sort-Object uniquename | ForEach-Object {
            [ordered]@{ uniquename = [string]$_.uniquename; type = [int]$_.type }
        })
    }
    [pscustomobject]@{
        Api = $api
        InputNames = @($inputs | ForEach-Object { [string]$_.uniquename } | Sort-Object -CaseSensitive)
        InputDetails = @($inputs | ForEach-Object {
            [pscustomobject]@{
                Id = [string]$_.customapirequestparameterid
                Name = [string]$_.uniquename
                Type = [int]$_.type
                IsOptional = [bool]$_.isoptional
                ApiId = [string]$_._customapiid_value
            }
        })
        OutputNames = @($outputs | ForEach-Object { [string]$_.uniquename } | Sort-Object -CaseSensitive)
        OutputDetails = @($outputs | ForEach-Object {
            [pscustomobject]@{
                Id = [string]$_.customapiresponsepropertyid
                Name = [string]$_.uniquename
                Type = [int]$_.type
                ApiId = [string]$_._customapiid_value
            }
        })
        Hash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
            (ConvertTo-Json -InputObject $canonical -Depth 15 -Compress)
        ))
    }
}

function Test-HasFileStoreSourceLabel {
    param([Parameter(Mandatory)][string[]]$Labels)
    @($Labels | Where-Object { $_ -match '(?i)^file\s*store$' } | Sort-Object -Unique).Count -eq 1
}

function Test-IsCandidateCoreProfilerStep {
    param(
        [Parameter(Mandatory)][object]$Step,
        [Parameter(Mandatory)][string[]]$ProfilerTypeIds
    )
    $candidateCoreName = [string]$Step.name -match '(?i)(os_sr_cact|ApplyCandidateAction|ProtectCandidateCore)'
    $profilerStep = [string]$Step.name -match '(?i)profiler'
    $profilerHandler = [string]$Step._eventhandler_value -in $ProfilerTypeIds
    $candidateCoreName -and ($profilerStep -or $profilerHandler)
}

function Get-TopologySnapshot {
    param(
        [Parameter(Mandatory)][object]$PackageRow,
        [Parameter(Mandatory)][int]$PackageCountBefore,
        [AllowNull()][object]$Before
    )
    $relationshipRows = @(Get-PagedRows -Path "EntityDefinitions(LogicalName='pluginassembly')/ManyToOneRelationships?`$select=ReferencingAttribute,ReferencedEntity,ReferencingEntityNavigationPropertyName")
    $packageRelationships = @($relationshipRows | Where-Object { $_.ReferencedEntity -ceq 'pluginpackage' })
    if ($packageRelationships.Count -ne 1 -or
        [string]::IsNullOrWhiteSpace([string]$packageRelationships[0].ReferencingAttribute)) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $packageLookup = "_$([string]$packageRelationships[0].ReferencingAttribute)_value"
    $assemblies = @(Get-PagedRows -Path "pluginassemblies?`$select=pluginassemblyid,name,version,publickeytoken,sourcetype,$packageLookup&`$filter=$packageLookup eq $($PackageRow.pluginpackageid)")
    if ($assemblies.Count -ne 1) { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
    $assembly = $assemblies[0]
    $sourceMetadata = Invoke-DataverseGet -Path "EntityDefinitions(LogicalName='pluginassembly')/Attributes(LogicalName='sourcetype')/Microsoft.Dynamics.CRM.PicklistAttributeMetadata?`$select=LogicalName&`$expand=OptionSet"
    $sourceOptions = @($sourceMetadata.OptionSet.Options | Where-Object { [int]$_.Value -eq [int]$assembly.sourcetype })
    $sourceLabels = @($sourceOptions | ForEach-Object {
        @($_.Label.LocalizedLabels | ForEach-Object Label) + [string]$_.Label.UserLocalizedLabel.Label
    } | Where-Object { $_ })
    $types = @(Get-PagedRows -Path "plugintypes?`$select=plugintypeid,typename,_pluginassemblyid_value&`$filter=_pluginassemblyid_value eq $($assembly.pluginassemblyid)")
    $handlerTypes = @($types | Where-Object typename -CEQ $ExpectedHandlerTypeName)
    if ($handlerTypes.Count -ne 1) { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
    $guardName = [string]$script:Manifest.candidateCore.embeddedAssemblyTypeName -replace '\.ApplyCandidateAction$', '.ProtectCandidateCore'
    $expectedPluginTypes = @(Get-ManifestExpectedPluginTypes | Sort-Object -CaseSensitive)
    $actualPluginTypes = @($types | ForEach-Object { [string]$_.typename } | Sort-Object -CaseSensitive)
    $guardTypes = @(Get-PagedRows -Path "plugintypes?`$select=plugintypeid,typename,_pluginassemblyid_value&`$filter=typename eq '$guardName'")
    $legacyAssemblies = @(Get-PagedRows -Path "pluginassemblies?`$select=pluginassemblyid,name,version,publickeytoken,sourcetype,content&`$filter=name eq 'os_sr_cact'")
    $legacyRows = @($legacyAssemblies | Where-Object { [string]$_.pluginassemblyid -ine [string]$assembly.pluginassemblyid })
    if ($legacyRows.Count -ne 1 -or [string]$legacyRows[0].publickeytoken -cne
        [string]((Get-Content -LiteralPath (Join-Path $script:Root 'docs\ROLLBACK_MANIFEST.json') -Raw | ConvertFrom-Json).publicKeyToken)) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $legacyAssembly = $legacyRows[0]
    $legacyContentHash = Get-Sha256FromBytes -Bytes ([Convert]::FromBase64String([string]$legacyAssembly.content))
    $rollback = Get-Content -LiteralPath (Join-Path $script:Root 'docs\ROLLBACK_MANIFEST.json') -Raw | ConvertFrom-Json
    $legacyHashMatches = $legacyContentHash -ceq [string]$rollback.sha256

    $allGuardTypeIds = @($guardTypes | ForEach-Object { [string]$_.plugintypeid } | Sort-Object -Unique)
    $guardSteps = @()
    if ($allGuardTypeIds.Count -gt 0) {
        $guardFilter = [string]::Join(' or ', @($allGuardTypeIds | ForEach-Object { "_eventhandler_value eq $_" }))
        $guardSteps = @(Get-PagedRows -Path "sdkmessageprocessingsteps?`$select=sdkmessageprocessingstepid,name,statecode,_eventhandler_value&`$filter=($guardFilter)")
    }
    $allGuardInactive = @($guardSteps | Where-Object { [int]$_.statecode -ne 1 }).Count -eq 0

    $allTypes = @(Get-PagedRows -Path 'plugintypes?$select=plugintypeid,typename')
    $profilerTypeIds = @($allTypes | Where-Object { [string]$_.typename -match '(?i)profiler' } |
        ForEach-Object { [string]$_.plugintypeid })
    $activeSteps = @(Get-PagedRows -Path 'sdkmessageprocessingsteps?$select=sdkmessageprocessingstepid,name,statecode,_eventhandler_value&$filter=statecode eq 0')
    $activeProfiler = @($activeSteps | Where-Object {
        Test-IsCandidateCoreProfilerStep -Step $_ -ProfilerTypeIds $profilerTypeIds
    })
    $legacyTypeRows = @(Get-PagedRows -Path "plugintypes?`$select=plugintypeid,typename,_pluginassemblyid_value&`$filter=_pluginassemblyid_value eq $($legacyAssembly.pluginassemblyid)")
    $legacyTypeIds = @($legacyTypeRows | ForEach-Object { [string]$_.plugintypeid })
    $activeLegacyHandlers = @($activeSteps | Where-Object {
        [string]$_._eventhandler_value -in $legacyTypeIds
    })

    $organizationAttributes = @(Get-PagedRows -Path "EntityDefinitions(LogicalName='organization')/Attributes?`$select=LogicalName&`$filter=LogicalName eq 'plugintracelogsetting'")
    if (@($organizationAttributes | Where-Object LogicalName -CEQ 'plugintracelogsetting').Count -ne 1) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $organization = Invoke-DataverseGet -Path "organizations($ExpectedOrganizationId)?`$select=organizationid,plugintracelogsetting"
    $traceOff = [string]$organization.organizationid -ieq $ExpectedOrganizationId -and
        [int]$organization.plugintracelogsetting -eq 0

    $apiSnapshot = Get-ApiMetadataSnapshot -UniqueName 'os_sr_cact'
    $normalCreateGate = if (Test-SecurityPreservingDevelopmentUpdate) {
        Get-ExactNormalCreateGate
    } else { $null }
    $packageTypesExact = $types.Count -eq $expectedPluginTypes.Count -and
        [string]::Join('|', $actualPluginTypes) -ceq [string]::Join('|', $expectedPluginTypes) -and
        @($types | Where-Object typename -CEQ $guardName).Count -eq 1 -and
        @($types | Where-Object { [string]$_._pluginassemblyid_value -ine [string]$assembly.pluginassemblyid }).Count -eq 0
    $packageLinked = [string]$assembly.$packageLookup -ieq [string]$PackageRow.pluginpackageid
    $handlerBacked = $packageTypesExact -and
        [string]$apiSnapshot.Api._plugintypeid_value -ieq [string]$handlerTypes[0].plugintypeid
    $allPackageRows = @(Get-PagedRows -Path 'pluginpackages?$select=pluginpackageid')
    $packageCountMatches = $allPackageRows.Count -eq $PackageCountBefore
    $modifiedAdvanced = $false
    $beforeModifiedOn = if ($null -ne $Before -and $Before.PSObject.Properties['ModifiedOn']) {
        $Before.ModifiedOn
    } else { $null }
    if ($null -ne $PackageRow.modifiedon -and $null -ne $beforeModifiedOn) {
        $modifiedAdvanced = [DateTimeOffset]$PackageRow.modifiedon -gt [DateTimeOffset]$beforeModifiedOn
    }
    $beforePackageFingerprint = if ($null -eq $Before) { $null }
        elseif ($Before.PSObject.Properties['PackageIdFingerprint']) { [string]$Before.PackageIdFingerprint }
        else { [string]$Before.packageRecordIdentitySha256 }
    $beforeAssemblyFingerprint = if ($null -eq $Before) { $null }
        elseif ($Before.PSObject.Properties['AssemblyId']) {
            Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$Before.AssemblyId).ToLowerInvariant()))
        } else { [string]$Before.packageAssemblyIdentitySha256 }
    $beforeHandlerFingerprint = if ($null -eq $Before) { $null }
        elseif ($Before.PSObject.Properties['HandlerTypeId']) {
            Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$Before.HandlerTypeId).ToLowerInvariant()))
        } else { [string]$Before.handlerTypeIdentitySha256 }
    $samePackage = $null -eq $Before -or
        $beforePackageFingerprint -ceq (Get-PackageIdFingerprint -PackageId ([string]$PackageRow.pluginpackageid))
    $sameAssembly = $null -eq $Before -or
        $beforeAssemblyFingerprint -ceq (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$assembly.pluginassemblyid).ToLowerInvariant())))
    $sameHandler = $null -eq $Before -or
        $beforeHandlerFingerprint -ceq (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$handlerTypes[0].plugintypeid).ToLowerInvariant())))
    $apiUnchanged = $null -eq $Before -or
        [string]$Before.ApiMetadataSha256 -ceq [string]$apiSnapshot.Hash
    $beforeLegacyFingerprint = if ($null -eq $Before) { $null }
        elseif ($Before.PSObject.Properties['LegacyAssemblyId']) {
            Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$Before.LegacyAssemblyId).ToLowerInvariant()))
        } else { [string]$Before.legacyAssemblyIdentitySha256 }
    $legacyUnchanged = $null -eq $Before -or
        ($beforeLegacyFingerprint -ceq
            (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(([string]$legacyAssembly.pluginassemblyid).ToLowerInvariant()))) -and
            [string]$Before.LegacyAssemblySha256 -ceq $legacyContentHash)

    [pscustomobject]@{
        PackageId = [string]$PackageRow.pluginpackageid
        PackageIdFingerprint = Get-PackageIdFingerprint -PackageId ([string]$PackageRow.pluginpackageid)
        PackageName = [string]$PackageRow.uniquename
        PackageVersion = [string]$PackageRow.version
        ModifiedOn = $PackageRow.modifiedon
        AssemblyId = [string]$assembly.pluginassemblyid
        AssemblyVersion = [string]$assembly.version
        HandlerTypeId = [string]$handlerTypes[0].plugintypeid
        PluginTypeNames = @($actualPluginTypes)
        ExpectedPluginTypeSetExact = $packageTypesExact
        ApiMetadataSha256 = [string]$apiSnapshot.Hash
        ApiId = [string]$apiSnapshot.Api.customapiid
        ApiUniqueName = [string]$apiSnapshot.Api.uniquename
        ApiIsPrivate = [bool]$apiSnapshot.Api.isprivate
        ApiIsFunction = [bool]$apiSnapshot.Api.isfunction
        ApiInputCount = $apiSnapshot.InputNames.Count
        ApiOutputCount = $apiSnapshot.OutputNames.Count
        ApiInputNames = @($apiSnapshot.InputNames)
        ApiInputDetails = @($apiSnapshot.InputDetails)
        ApiOutputNames = @($apiSnapshot.OutputNames)
        ApiOutputDetails = @($apiSnapshot.OutputDetails)
        NormalCreateGate = $normalCreateGate
        LegacyAssemblyId = [string]$legacyAssembly.pluginassemblyid
        LegacyAssemblySha256 = $legacyContentHash
        PackageCount = $allPackageRows.Count
        OneExistingPackage = $true
        SamePackageRecord = $samePackage
        PackageAssemblyLinked = $packageLinked -and
            (Test-HasFileStoreSourceLabel -Labels $sourceLabels)
        SamePackageAssembly = $sameAssembly
        ExpectedHandlerPackageBacked = $handlerBacked
        SameHandlerType = $sameHandler
        CustomApiMetadataUnchanged = $apiUnchanged
        LegacyAssemblyUntouched = $legacyHashMatches -and $legacyUnchanged
        AllProtectCandidateCoreStepsInactive = $allGuardInactive
        ProtectCandidateCoreStepCount = $guardSteps.Count
        NoActiveLegacyHandlers = $activeLegacyHandlers.Count -eq 0
        NoActiveCandidateCoreProfilerWrappers = $activeProfiler.Count -eq 0
        PluginTraceLogOff = $traceOff
        NoNewPluginPackage = $packageCountMatches
        RegisteredPackageVersionUnchanged =
            [string]$PackageRow.version -ceq (Get-ManifestRegisteredPackageVersion)
        AssemblyVersionUpdated = [string]$assembly.version -ceq (Get-ManifestAssemblyVersion)
        ModifiedOnAdvanced = $modifiedAdvanced
        ServerPackageBytesAvailable = $false
    }
}

function Assert-PreflightTopology {
    param([Parameter(Mandatory)][object]$Snapshot)
    $predicates = @(
        'OneExistingPackage', 'ExpectedPluginTypeSetExact', 'PackageAssemblyLinked',
        'RegisteredPackageVersionUnchanged', 'ExpectedHandlerPackageBacked',
        'CustomApiMetadataUnchanged', 'LegacyAssemblyUntouched',
        'AllProtectCandidateCoreStepsInactive', 'NoActiveLegacyHandlers', 'NoActiveCandidateCoreProfilerWrappers',
        'PluginTraceLogOff', 'NoNewPluginPackage'
    )
    if (@($predicates | Where-Object { -not [bool]$Snapshot.$_ }).Count -gt 0) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
}

function Get-RolePrivilegeMapFromXml {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ExpectedRoleName
    )
    $settings = [Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $reader = [Xml.XmlReader]::Create($Path, $settings)
    $document = [Xml.XmlDocument]::new()
    $document.XmlResolver = $null
    try { $document.Load($reader) }
    finally { $reader.Dispose() }
    if ($document.DocumentElement.GetAttribute('name') -cne $ExpectedRoleName) {
        Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
    }
    $privileges = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    foreach ($node in $document.SelectNodes('/*/RolePrivileges/RolePrivilege')) {
        $name = [string]$node.GetAttribute('name')
        $depth = [string]$node.GetAttribute('level')
        if ([string]::IsNullOrWhiteSpace($name) -or
            $depth -cnotin @('Basic', 'Local', 'Deep', 'Global') -or
            $privileges.ContainsKey($name)) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
        }
        $privileges.Add($name, $depth)
    }
    $privileges
}

function Get-LiveRolePrivilegeMap {
    param([Parameter(Mandatory)][string]$RoleId)
    $response = Invoke-DataverseGet -Path "RetrieveRolePrivilegesRole(RoleId=$RoleId)"
    $rolePrivileges = @($response.RolePrivileges)
    if ($rolePrivileges.Count -eq 0) {
        Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
    }
    $depthNames = @('Basic', 'Local', 'Deep', 'Global')
    $privileges = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    foreach ($privilege in $rolePrivileges) {
        $name = [string]$privilege.PrivilegeName
        $depthValue = [string]$privilege.Depth
        $depthName = if ($depthValue -cin @('Basic', 'Local', 'Deep', 'Global')) {
            $depthValue
        } else {
            $depthCode = -1
            if (-not [int]::TryParse($depthValue, [ref]$depthCode) -or
                $depthCode -lt 0 -or $depthCode -ge $depthNames.Count) {
                Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
            }
            $depthNames[$depthCode]
        }
        if ([string]::IsNullOrWhiteSpace($name) -or $privileges.ContainsKey($name)) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
        }
        $privileges.Add($name, $depthName)
    }
    $privileges
}

function Test-RolePrivilegeMapEqual {
    param(
        [Parameter(Mandatory)][Collections.Generic.Dictionary[string, string]]$Expected,
        [Parameter(Mandatory)][Collections.Generic.Dictionary[string, string]]$Actual
    )
    if ($Expected.Count -ne $Actual.Count) { return $false }
    foreach ($name in $Expected.Keys) {
        if (-not $Actual.ContainsKey($name) -or $Actual[$name] -cne $Expected[$name]) {
            return $false
        }
    }
    $true
}

function Get-DevRoleState {
    param([Parameter(Mandatory)][string]$RoleName)
    $escapedName = [Uri]::EscapeDataString($RoleName)
    $path = "roles?%24select=roleid,name&%24filter=name%20eq%20%27$escapedName%27&%24expand=systemuserroles_association(%24select=systemuserid),teamroles_association(%24select=teamid)"
    $roles = @(Get-PagedRows -Path $path)
    if ($roles.Count -ne 1 -or [string]$roles[0].name -cne $RoleName) {
        Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
    }
    [pscustomobject]@{
        RoleId = [string]$roles[0].roleid
        Privileges = Get-LiveRolePrivilegeMap -RoleId ([string]$roles[0].roleid)
        UserAssignmentCount = @($roles[0].systemuserroles_association).Count
        TeamAssignmentCount = @($roles[0].teamroles_association).Count
    }
}

function Get-UnchangedSecuritySnapshot {
    $roles = @(
        foreach ($name in @('BSO-RS Support - BSO', 'BSO-RS Support - Reference Admin')) {
            $state = Get-DevRoleState -RoleName $name
            $metadata = Invoke-DataverseGet -Path "roles($($state.RoleId))?`$select=roleid,name,modifiedon,versionnumber,ismanaged,iscustomizable,_businessunitid_value"
            $users = @(Get-PagedRows -Path "roles($($state.RoleId))/systemuserroles_association?`$select=systemuserid")
            $teams = @(Get-PagedRows -Path "roles($($state.RoleId))/teamroles_association?`$select=teamid")
            [pscustomobject]@{
                Name = $name
                State = $state
                Metadata = $metadata
                UserIds = @($users | ForEach-Object { ConvertTo-CanonicalGuid $_.systemuserid } | Sort-Object -CaseSensitive)
                TeamIds = @($teams | ForEach-Object { ConvertTo-CanonicalGuid $_.teamid } | Sort-Object -CaseSensitive)
            }
        }
    )
    $principalIds = @($roles | ForEach-Object UserIds | Sort-Object -Unique)
    $principals = @(
        foreach ($id in $principalIds) {
            $direct = @(Get-PagedRows -Path "systemusers($id)/systemuserroles_association?`$select=roleid")
            $teams = @(Get-PagedRows -Path "systemusers($id)/teammembership_association?`$select=teamid")
            [ordered]@{
                userId = $id
                directRoleIds = @($direct | ForEach-Object { ConvertTo-CanonicalGuid $_.roleid } | Sort-Object -CaseSensitive)
                teams = @(
                    foreach ($team in @($teams | Sort-Object teamid)) {
                        $teamId = ConvertTo-CanonicalGuid $team.teamid
                        $teamRoles = @(Get-PagedRows -Path "teams($teamId)/teamroles_association?`$select=roleid")
                        [ordered]@{
                            teamId = $teamId
                            roleIds = @($teamRoles | ForEach-Object { ConvertTo-CanonicalGuid $_.roleid } | Sort-Object -CaseSensitive)
                        }
                    }
                )
            }
        }
    )
    $canonical = [ordered]@{
        roles = @(
            foreach ($role in $roles) {
                [ordered]@{
                    roleId = $role.State.RoleId
                    name = $role.Name
                    etag = [string]$role.Metadata.'@odata.etag'
                    ismanaged = [bool]$role.Metadata.ismanaged
                    iscustomizable = $role.Metadata.iscustomizable
                    businessUnitId = [string]$role.Metadata._businessunitid_value
                    privileges = @($role.State.Privileges.Keys | Sort-Object -CaseSensitive | ForEach-Object {
                        '{0}|{1}' -f $_, $role.State.Privileges[$_]
                    })
                    userIds = $role.UserIds
                    teamIds = $role.TeamIds
                }
            }
        )
        principals = $principals
    }
    [pscustomobject]@{
        Sha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
            (ConvertTo-Json -InputObject $canonical -Depth 20 -Compress)))
        Roles = $roles
        Canonical = $canonical
    }
}

function Assert-UnchangedPatchSecurity {
    param(
        [Parameter(Mandatory)][object]$Snapshot,
        [string]$ExpectedSha256
    )
    if ([string]::IsNullOrWhiteSpace($ExpectedSha256)) {
        $ExpectedSha256 = if (Test-SecurityPreservingDevelopmentUpdate) {
            [string]$script:Manifest.securityPreservingUpdate.securityBaselineSha256
        } else {
            [string]$script:Manifest.patchDeployment.securityBaselineSha256
        }
    }
    if ([string]$Snapshot.Sha256 -cne $ExpectedSha256) {
        Stop-PackageUpdater 'PACKAGE_SECURITY_BASELINE_CHANGED'
    }
    $bso = $Snapshot.Roles[0].State.Privileges
    $expected = Get-RolePrivilegeMapFromXml `
        -Path (Join-Path $script:Root 'solutions\Roles\BSO-RS Support - BSO.xml') `
        -ExpectedRoleName 'BSO-RS Support - BSO'
    foreach ($name in @('prvCreateos_sr_avq', 'prvReados_sr_avq', 'prvAppendos_sr_avq')) {
        if ($bso.ContainsKey($name)) { $expected.Add($name, 'Basic') }
    }
    foreach ($name in @('prvAppendToos_sr_ta', 'prvAppendToos_sr_loc')) {
        if ($bso.ContainsKey($name)) { $expected.Add($name, 'Global') }
    }
    $referenceExpected = Get-RolePrivilegeMapFromXml `
        -Path (Join-Path $script:Root 'solutions\Roles\BSO-RS Support - Reference Admin.xml') `
        -ExpectedRoleName 'BSO-RS Support - Reference Admin'
    if (-not (Test-RolePrivilegeMapEqual -Expected $expected -Actual $bso) -or
        -not (Test-RolePrivilegeMapEqual -Expected $referenceExpected `
            -Actual $Snapshot.Roles[1].State.Privileges)) {
        Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
    }
    $contract = Get-Content -LiteralPath (Join-Path $script:Root 'docs\PHASE_3C_API_CONTRACT.json') -Raw |
        ConvertFrom-Json
    foreach ($table in $contract.protectedTables) {
        foreach ($verb in @('Create', 'Write', 'Delete', 'Assign', 'Share')) {
            if ($bso.ContainsKey("prv$verb$table")) {
                Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
            }
        }
    }
}

function Get-DevelopmentMembershipFingerprint {
    param([Parameter(Mandatory)][string]$SolutionId)
    $rows = @(Get-PagedRows -Path "solutioncomponents?%24select=componenttype,objectid,rootcomponentbehavior&%24filter=_solutionid_value%20eq%20$SolutionId")
    $lines = @($rows | ForEach-Object {
        '{0}|{1}|{2}' -f [int]$_.componenttype,
            ([string]$_.objectid).ToLowerInvariant(),
            [int]$_.rootcomponentbehavior
    } | Sort-Object -CaseSensitive)
    [pscustomobject]@{
        Count = $rows.Count
        Fingerprint = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes([string]::Join("`n", $lines)))
        Lines = @($lines)
    }
}

function Test-ApiContractMatchesReleaseManifest {
    param([Parameter(Mandatory)][object]$Snapshot)
    if (-not (Test-ManifestApiNoChange)) { return $false }
    $contract = $script:Manifest.customApi
    if ([int]$contract.changeDecision.metadataWrites -ne 0) { return $false }
    $expectedHash = [string]$contract.metadataSha256
    $actualHash = if ($Snapshot.PSObject.Properties['ApiMetadataSha256']) {
        [string]$Snapshot.ApiMetadataSha256
    } elseif ($Snapshot.PSObject.Properties['Hash']) {
        [string]$Snapshot.Hash
    } else {
        ''
    }
    $inputDetails = if ($Snapshot.PSObject.Properties['ApiInputDetails']) {
        @($Snapshot.ApiInputDetails)
    } elseif ($Snapshot.PSObject.Properties['InputDetails']) {
        @($Snapshot.InputDetails)
    } else {
        @()
    }
    $outputDetails = if ($Snapshot.PSObject.Properties['ApiOutputDetails']) {
        @($Snapshot.ApiOutputDetails)
    } elseif ($Snapshot.PSObject.Properties['OutputDetails']) {
        @($Snapshot.OutputDetails)
    } else {
        @()
    }
    $expectedInputs = @($contract.requestParameters | ForEach-Object {
        '{0}|{1}|{2}' -f [string]$_.name, [int]$_.type, [bool]$_.isOptional
    } | Sort-Object -CaseSensitive)
    $actualInputs = @($inputDetails | ForEach-Object {
        '{0}|{1}|{2}' -f [string]$_.Name, [int]$_.Type, [bool]$_.IsOptional
    } | Sort-Object -CaseSensitive)
    $expectedOutputs = @($contract.responseProperties | ForEach-Object {
        '{0}|{1}' -f [string]$_.name, [int]$_.type
    } | Sort-Object -CaseSensitive)
    $actualOutputs = @($outputDetails | ForEach-Object {
        '{0}|{1}' -f [string]$_.Name, [int]$_.Type
    } | Sort-Object -CaseSensitive)
    $maskInputs = @($inputDetails | Where-Object { [string]$_.Name -ceq 'ProfileFieldMask' })
    return $actualHash -ceq $expectedHash -and
        $expectedInputs.Count -gt 0 -and $expectedOutputs.Count -gt 0 -and
        [string]::Join('|', $actualInputs) -ceq [string]::Join('|', $expectedInputs) -and
        [string]::Join('|', $actualOutputs) -ceq [string]::Join('|', $expectedOutputs) -and
        $maskInputs.Count -eq 1 -and [int]$maskInputs[0].Type -eq 10 -and
        [bool]$maskInputs[0].IsOptional
}

function Get-ApprovedPaginationApiMetadataDelta {
    $components = @($script:Manifest.exactComponentDelta | Where-Object {
        [string]$_.kind -in @('CustomApiRequestParameter', 'CustomApiResponseProperty')
    })
    if ($components.Count -ne 5 -or
        [int]$script:Manifest.customApi.changeDecision.metadataWrites -ne 5 -or
        [string]$script:Manifest.customApi.changeDecision.action -cne 'APPROVED_ADDITIVE_METADATA') {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $validated = [Collections.Generic.List[object]]::new()
    foreach ($component in $components) {
        if ([string]$component.parentApiUniqueName -cne 'os_sr_cact') {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $sourcePath = [IO.Path]::GetFullPath((Join-Path (Split-Path $script:ManifestPath -Parent) `
            ([string]$component.sourceFile)))
        $apiSourceRoot = [IO.Path]::GetFullPath((Join-Path $script:Root 'solutions\customapis\os_sr_cact'))
        if (-not $sourcePath.StartsWith($apiSourceRoot + [IO.Path]::DirectorySeparatorChar,
                [StringComparison]::OrdinalIgnoreCase) -or
            (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash.ToLowerInvariant() -cne
                [string]$component.sourceSha256) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $settings = [Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [Xml.XmlReader]::Create($sourcePath, $settings)
        $document = [Xml.XmlDocument]::new()
        $document.XmlResolver = $null
        try { $document.Load($reader) } catch { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
        finally { $reader.Dispose() }
        $isRequest = [string]$component.kind -ceq 'CustomApiRequestParameter'
        $rootName = if ($isRequest) { 'customapirequestparameter' } else { 'customapiresponseproperty' }
        $name = [string]$component.uniqueName -replace '^os_sr_cact\.', ''
        $root = $document.DocumentElement
        $nameNode = $document.SelectSingleNode("/$rootName/name")
        $displayNode = $document.SelectSingleNode("/$rootName/displayname")
        $typeNode = $document.SelectSingleNode("/$rootName/type")
        $optionalNode = $document.SelectSingleNode("/$rootName/isoptional")
        if ($root.LocalName -cne $rootName -or $root.GetAttribute('uniquename') -cne $name -or
            $null -eq $nameNode -or [string]$nameNode.InnerText -cne [string]$component.uniqueName -or
            $null -eq $displayNode -or
            [string]::IsNullOrWhiteSpace([string]$displayNode.GetAttribute('default')) -or
            $null -eq $typeNode -or [int]$typeNode.InnerText -ne [int]$component.typeCode -or
            ($isRequest -and ([bool]$component.optional -ne $true -or
                $null -eq $optionalNode -or [string]$optionalNode.InnerText -cne '1')) -or
            (-not $isRequest -and ($component.PSObject.Properties['optional'] -or $null -ne $optionalNode))) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $validated.Add([pscustomobject]@{
            Kind = [string]$component.kind
            Name = $name
            UniqueName = [string]$component.uniqueName
            DisplayName = [string]$displayNode.GetAttribute('default')
            Type = [int]$component.typeCode
            IsOptional = if ($isRequest) { $true } else { $null }
            SourceSha256 = [string]$component.sourceSha256
        })
    }
    $requests = @($validated | Where-Object Kind -ceq 'CustomApiRequestParameter')
    $responses = @($validated | Where-Object Kind -ceq 'CustomApiResponseProperty')
    if ($requests.Count -ne 3 -or $responses.Count -ne 2 -or
        [string]::Join('|', @($requests | ForEach-Object Name | Sort-Object -CaseSensitive)) -cne
            'CandidatePageNumber|CandidateSearchText|CandidateStatusFilter' -or
        [string]::Join('|', @($responses | ForEach-Object Name | Sort-Object -CaseSensitive)) -cne
            'ScopedHasNextPage|ScopedTotalCount') {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    @($validated)
}

function Get-ExpectedPaginationBaselineApiContract {
    $prior = Get-Content -LiteralPath (Join-Path $script:Root 'docs\CANDIDATE_CORE_1.0.8_RELEASE_MANIFEST.json') -Raw |
        ConvertFrom-Json
    $normalRelease = Get-Content -LiteralPath (
        Join-Path $script:Root 'docs\CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json'
    ) -Raw | ConvertFrom-Json
    $requests = @($prior.customApi.requestParameters | ForEach-Object {
        '{0}|{1}|{2}' -f [string]$_.name, [int]$_.type, [bool]$_.isOptional
    } | Sort-Object -CaseSensitive)
    $responses = [Collections.Generic.List[string]]::new()
    foreach ($item in @($prior.customApi.responseProperties)) {
        $responses.Add(('{0}|{1}' -f [string]$item.name, [int]$item.type))
    }
    foreach ($component in @($normalRelease.exactComponentDelta | Where-Object {
        [string]$_.kind -ceq 'CustomApiResponseProperty'
    })) {
        $path = [IO.Path]::GetFullPath((Join-Path $script:Root (
            [string]$component.sourceFile -replace '^\.\./', ''
        )))
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() -cne
            [string]$component.sourceSha256) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $settings = [Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [Xml.XmlReader]::Create($path, $settings)
        $document = [Xml.XmlDocument]::new()
        $document.XmlResolver = $null
        try { $document.Load($reader) } catch { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
        finally { $reader.Dispose() }
        $responses.Add(('{0}|{1}' -f
            ([string]$component.uniqueName -replace '^os_sr_cact\.', ''),
            [int]$document.DocumentElement.SelectSingleNode('type').InnerText))
    }
    if ($requests.Count -ne 22 -or $responses.Count -ne 9) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    [pscustomobject]@{ Requests = @($requests); Responses = @($responses | Sort-Object -CaseSensitive) }
}

function Get-ApiMetadataNavigationProperty {
    param([Parameter(Mandatory)][string]$LogicalName)
    $rows = @(Get-PagedRows -Path "EntityDefinitions(LogicalName='$LogicalName')/ManyToOneRelationships?%24select=ReferencingAttribute,ReferencedEntity,ReferencingEntityNavigationPropertyName" |
        Where-Object {
            [string]$_.ReferencingAttribute -ceq 'customapiid' -and
            [string]$_.ReferencedEntity -ceq 'customapi'
        })
    if ($rows.Count -ne 1 -or
        [string]::IsNullOrWhiteSpace([string]$rows[0].ReferencingEntityNavigationPropertyName)) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    [string]$rows[0].ReferencingEntityNavigationPropertyName
}

function Get-ApiMetadataObjectTypeCode {
    param([Parameter(Mandatory)][string]$LogicalName)
    $metadata = Invoke-DataverseGet -Path "EntityDefinitions(LogicalName='$LogicalName')?%24select=ObjectTypeCode"
    if ($null -eq $metadata -or [int]$metadata.ObjectTypeCode -le 0) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    [int]$metadata.ObjectTypeCode
}

function Get-ApprovedDevelopmentApiParameterPlan {
    param([Parameter(Mandatory)][object]$Baseline)
    if (Test-ManifestApiNoChange) {
        if (-not (Test-ApiContractMatchesReleaseManifest -Snapshot $Baseline)) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        return [pscustomobject]@{
            Action = 'NO_CHANGE'
            ApiId = [string]$Baseline.Api.customapiid
            ExpectedMissingNames = @()
            AutomaticRetries = 0
            MaximumPostDispatches = 0
            Writes = @()
        }
    }
    if ($script:Manifest.PSObject.Properties['customApi'] -and
        $script:Manifest.customApi.PSObject.Properties['changeDecision'] -and
        [string]$script:Manifest.customApi.changeDecision.action -ceq 'APPROVED_ADDITIVE_METADATA') {
        if (-not (Test-Path -LiteralPath $ExpectedDevelopmentApiPlanPath -PathType Leaf) -or
            (Get-FileHash -LiteralPath $ExpectedDevelopmentApiPlanPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne
                $ExpectedDevelopmentApiPlanSha256) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        try {
            $plan = Get-Content -LiteralPath $ExpectedDevelopmentApiPlanPath -Raw | ConvertFrom-Json
        } catch { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
        $delta = @(Get-ApprovedPaginationApiMetadataDelta)
        $baseContract = Get-ExpectedPaginationBaselineApiContract
        $writes = @($plan.Writes)
        $requestBinding = Get-ApiMetadataNavigationProperty -LogicalName 'customapirequestparameter'
        $responseBinding = Get-ApiMetadataNavigationProperty -LogicalName 'customapiresponseproperty'
        $requestTypeCode = Get-ApiMetadataObjectTypeCode -LogicalName 'customapirequestparameter'
        $responseTypeCode = Get-ApiMetadataObjectTypeCode -LogicalName 'customapiresponseproperty'
        if ($null -eq $plan -or $writes.Count -ne 5 -or
            [string]$plan.EnvironmentName -cne 'VN LMV IT' -or
            (ConvertTo-NormalizedOrganizationUrl -Value ([string]$plan.OrganizationUrl)) -cne
                (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
            (ConvertTo-CanonicalGuid -Value ([string]$plan.ExpectedEnvironmentId)) -cne
                (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
            (ConvertTo-CanonicalGuid -Value ([string]$plan.ExpectedOrganizationId)) -cne
                (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId) -or
            [string]$plan.SolutionUniqueName -cne [string]$script:Manifest.solution.uniqueName -or
            [string]$plan.ApiUniqueName -cne 'os_sr_cact' -or
            [string]$plan.ReleaseManifestSha256 -cne
                (Get-FileHash -LiteralPath $script:ManifestPath -Algorithm SHA256).Hash.ToLowerInvariant() -or
            [string]$plan.ApiId -ine [string]$Baseline.Api.customapiid -or
            [string]$plan.BaselineApiMetadataSha256 -cne [string]$Baseline.ApiMetadataSha256 -or
            [string]$plan.ExpectedApiMetadataSha256 -cne [string]$script:Manifest.customApi.metadataSha256 -or
            [int]$plan.AutomaticRetries -ne 0 -or [int]$plan.MaximumPostDispatches -ne 5 -or
            [string]::Join('|', @($plan.ExpectedMissingNames | Sort-Object -CaseSensitive)) -cne
                [string]::Join('|', @($delta | ForEach-Object UniqueName | Sort-Object -CaseSensitive)) -or
            [string]::Join('|', @($plan.BaselineRequestParameters | ForEach-Object {
                '{0}|{1}|{2}' -f [string]$_.name, [int]$_.type, [bool]$_.isOptional
            } | Sort-Object -CaseSensitive)) -cne [string]::Join('|', $baseContract.Requests) -or
            [string]::Join('|', @($plan.BaselineResponseProperties | ForEach-Object {
                '{0}|{1}' -f [string]$_.name, [int]$_.type
            } | Sort-Object -CaseSensitive)) -cne [string]::Join('|', $baseContract.Responses) -or
            [string]$plan.BaselineApiMetadataSha256 -cne [string]$Baseline.ApiMetadataSha256) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        foreach ($component in $delta) {
            $matches = @($writes | Where-Object {
                [string]$_.UniqueName -ceq [string]$component.UniqueName -and
                [string]$_.Kind -ceq [string]$component.Kind
            })
            if ($matches.Count -ne 1) { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
            $write = $matches[0]
            $isRequest = [string]$component.Kind -ceq 'CustomApiRequestParameter'
            $binding = if ($isRequest) { $requestBinding } else { $responseBinding }
            $entityType = if ($isRequest) { $requestTypeCode } else { $responseTypeCode }
            $idField = if ($isRequest) { 'customapirequestparameterid' } else { 'customapiresponsepropertyid' }
            $expectedPath = if ($isRequest) { 'customapirequestparameters' } else { 'customapiresponseproperties' }
            $expectedBodyKeys = if ($isRequest) {
                @($idField, 'uniquename', 'name', 'displayname', 'type', 'isoptional', "$binding@odata.bind")
            } else {
                @($idField, 'uniquename', 'name', 'displayname', 'type', "$binding@odata.bind")
            }
            $writeId = $null
            try { $writeId = ConvertTo-CanonicalGuid -Value ([string]$write.Id) } catch {
                Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
            }
            $bodyKeys = @($write.Body.PSObject.Properties.Name | Sort-Object -CaseSensitive)
            $expectedKeys = @($expectedBodyKeys | Sort-Object -CaseSensitive)
            $bindingValue = [string]$write.Body."$binding@odata.bind"
            $payloadHash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
                (ConvertTo-Json -InputObject $write.Body -Depth 20 -Compress)
            ))
            $membershipLine = '{0}|{1}|0' -f $entityType, $writeId
            if ([string]$write.Name -cne [string]$component.Name -or
                [int]$write.Type -ne [int]$component.Type -or
                [string]$write.Path -cne $expectedPath -or
                [int]$write.ComponentType -ne $entityType -or
                [string]$write.BindingProperty -cne $binding -or
                [string]$write.UniqueName -cne [string]$component.UniqueName -or
                [string]$write.Body.$idField -ine $writeId -or
                [string]$write.Body.uniquename -cne [string]$component.Name -or
                [string]$write.Body.name -cne [string]$component.UniqueName -or
                [string]$write.Body.displayname -cne [string]$component.DisplayName -or
                [int]$write.Body.type -ne [int]$component.Type -or
                [string]$write.Body."$binding@odata.bind" -cne "/customapis($($plan.ApiId))" -or
                [string]$bindingValue -cne "/customapis($($plan.ApiId))" -or
                [string]::Join('|', $bodyKeys) -cne [string]::Join('|', $expectedKeys) -or
                ($isRequest -and
                    ([bool]$write.IsOptional -ne $true -or [bool]$write.Body.isoptional -ne $true)) -or
                (-not $isRequest -and $null -ne $write.IsOptional) -or
                [string]$write.PayloadSha256 -cne $payloadHash -or
                $membershipLine -notin @($plan.ExpectedAddedMembershipLines)) {
                Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
            }
        }
        $expectedRequests = @(
            @($baseContract.Requests) + @($delta | Where-Object {
                $_.Kind -ceq 'CustomApiRequestParameter'
            } | ForEach-Object { '{0}|{1}|True' -f $_.Name, [int]$_.Type })
        ) | Sort-Object -CaseSensitive
        $expectedResponses = @(
            @($baseContract.Responses) + @($delta | Where-Object {
                $_.Kind -ceq 'CustomApiResponseProperty'
            } | ForEach-Object { '{0}|{1}' -f $_.Name, [int]$_.Type })
        ) | Sort-Object -CaseSensitive
        $actualPlanRequests = @($plan.ExpectedRequestParameters | ForEach-Object {
            '{0}|{1}|{2}' -f [string]$_.name, [int]$_.type, [bool]$_.isOptional
        } | Sort-Object -CaseSensitive)
        $actualPlanResponses = @($plan.ExpectedResponseProperties | ForEach-Object {
            '{0}|{1}' -f [string]$_.name, [int]$_.type
        } | Sort-Object -CaseSensitive)
        if ([string]::Join('|', $actualPlanRequests) -cne [string]::Join('|', $expectedRequests) -or
            [string]::Join('|', $actualPlanResponses) -cne [string]::Join('|', $expectedResponses) -or
            [string]::Join('|', @($plan.ExpectedAddedMembershipLines | Sort-Object -CaseSensitive)) -cne
                [string]::Join('|', @($writes | ForEach-Object {
                    '{0}|{1}|0' -f [int]$_.ComponentType,
                        (ConvertTo-CanonicalGuid -Value ([string]$_.Id))
                } | Sort-Object -CaseSensitive))) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $baselineLines = @($plan.BaselineMembershipLines | Sort-Object -CaseSensitive)
        $addedLines = @($plan.ExpectedAddedMembershipLines | Sort-Object -CaseSensitive)
        $expectedMembershipLines = @($baselineLines + $addedLines | Sort-Object -CaseSensitive)
        $expectedMembershipHash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
            [string]::Join("`n", $expectedMembershipLines)
        ))
        $baselineMembershipHash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
            [string]::Join("`n", $baselineLines)
        ))
        if ($baselineLines.Count -ne @($plan.BaselineMembershipLines).Count -or
            $addedLines.Count -ne 5 -or
            $addedLines.Count -ne @($addedLines | Sort-Object -Unique -CaseSensitive).Count -or
            [string]$plan.BaselineMembershipSha256 -cne $baselineMembershipHash -or
            [string]$plan.ExpectedMembershipSha256 -cne $expectedMembershipHash) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $baselineSnapshotHash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes(
            (ConvertTo-Json -InputObject ([ordered]@{
                ApiMetadataSha256 = [string]$plan.BaselineApiMetadataSha256
                MembershipSha256 = [string]$plan.BaselineMembershipSha256
                PackageId = [string]$Baseline.Package.pluginpackageid
                PackageModifiedOn = [string]$Baseline.Package.modifiedon
                AssemblyId = [string]$Baseline.Assembly.pluginassemblyid
                AssemblyVersion = [string]$Baseline.Assembly.version
                HandlerId = [string]$Baseline.Handler.plugintypeid
                OrganizationId = (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId)
                Gate = [bool]$script:Manifest.release.reportedBaseline.normalCreateEnabled
            }) -Depth 10 -Compress)
        ))
        if ([string]$plan.BaselineSnapshotSha256 -cne $baselineSnapshotHash) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        return [pscustomobject]@{
            Action = 'PAGINATION_METADATA_PRESENT'
            ApiId = [string]$plan.ApiId
            Writes = $writes
            ExpectedRequestParameters = @($plan.ExpectedRequestParameters)
            ExpectedResponseProperties = @($plan.ExpectedResponseProperties)
            BaselineMembershipLines = @($plan.BaselineMembershipLines)
            BaselineMembershipSha256 = [string]$plan.BaselineMembershipSha256
            ExpectedAddedMembershipLines = @($plan.ExpectedAddedMembershipLines)
            ExpectedMembershipSha256 = [string]$plan.ExpectedMembershipSha256
            BaselineApiMetadataSha256 = [string]$plan.BaselineApiMetadataSha256
            ExpectedApiMetadataSha256 = [string]$plan.ExpectedApiMetadataSha256
            AutomaticRetries = 0
            MaximumPostDispatches = 5
        }
    }
    if (-not (Test-Path -LiteralPath $ExpectedDevelopmentApiPlanPath -PathType Leaf) -or
        (Get-FileHash -LiteralPath $ExpectedDevelopmentApiPlanPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne
            $ExpectedDevelopmentApiPlanSha256) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    try {
        $plan = Get-Content -LiteralPath $ExpectedDevelopmentApiPlanPath -Raw | ConvertFrom-Json
    } catch {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    if ($null -eq $plan) { Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED' }
    $contract = Get-Content -LiteralPath (Join-Path $script:Root 'docs\PHASE_3C_API_CONTRACT.json') -Raw |
        ConvertFrom-Json
    $maskInputs = @($contract.inputs | Where-Object { [string]$_.name -ceq 'ProfileFieldMask' })
    $writes = @($plan.Writes)
    if ($maskInputs.Count -ne 1 -or $writes.Count -ne 1) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $writeId = $null
    try { $writeId = ConvertTo-CanonicalGuid -Value ([string]$writes[0].Id) } catch {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    if (
        [string]$plan.EnvironmentName -cne 'VN LMV IT' -or
        (ConvertTo-NormalizedOrganizationUrl -Value ([string]$plan.OrganizationUrl)) -cne
            (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        (ConvertTo-CanonicalGuid -Value ([string]$plan.ExpectedEnvironmentId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$plan.ExpectedOrganizationId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId) -or
        [string]$plan.SolutionUniqueName -cne [string]$script:Manifest.solution.uniqueName -or
        [string]$plan.ApiUniqueName -cne 'os_sr_cact' -or
        [string]$plan.ApiId -ine [string]$Baseline.Api.customapiid -or
        [string]::Join('|', @($plan.ExpectedMissingNames)) -cne 'ProfileFieldMask' -or
        [int]$plan.AutomaticRetries -ne 0 -or [int]$plan.MaximumPostDispatches -ne 1 -or
        [string]$writes[0].Name -cne 'ProfileFieldMask' -or
        [int]$writes[0].Type -ne [int]$maskInputs[0].type -or
        [bool]$writes[0].IsOptional -ne [bool]$maskInputs[0].optional -or
        [string]$writes[0].Body.customapirequestparameterid -ine $writeId -or
        [string]$writes[0].Body.uniquename -cne 'ProfileFieldMask' -or
        [int]$writes[0].Body.type -ne [int]$maskInputs[0].type -or
        [bool]$writes[0].Body.isoptional -ne [bool]$maskInputs[0].optional) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $plan
}

function Test-ReleaseCandidateBaselineSnapshot {
    param(
        [Parameter(Mandatory)][object]$PackageSnapshot,
        [Parameter(Mandatory)][object]$Membership
    )
    if (-not $script:Manifest.PSObject.Properties['releaseCandidate']) { return $true }
    $core = $script:Manifest.candidateCore
    $identities = $script:Manifest.releaseCandidate.componentIdentityFingerprints
    $expectedTypes = @($core.expectedPluginTypes | ForEach-Object { [string]$_ } |
        Sort-Object -CaseSensitive)
    $actualTypes = @($PackageSnapshot.PluginTypeNames | ForEach-Object { [string]$_ } |
        Sort-Object -CaseSensitive)
    $apiIdFingerprint = Get-TargetIdentityFingerprint -Identifier ([string]$PackageSnapshot.ApiId)
    $assemblyIdFingerprint = Get-TargetIdentityFingerprint -Identifier ([string]$PackageSnapshot.AssemblyId)
    $handlerIdFingerprint = Get-TargetIdentityFingerprint -Identifier ([string]$PackageSnapshot.HandlerTypeId)
    return [string]$PackageSnapshot.PackageVersion -ceq
            [string]$core.registeredPackageRecordVersion -and
        [string]$PackageSnapshot.AssemblyVersion -ceq [string]$core.preDeploymentAssemblyVersion -and
        [string]$PackageSnapshot.PackageIdFingerprint -ceq
            [string]$identities.packageRecord -and
        $assemblyIdFingerprint -ceq [string]$identities.assembly -and
        $handlerIdFingerprint -ceq [string]$identities.handlerType -and
        $apiIdFingerprint -ceq [string]$identities.customApi -and
        [string]$PackageSnapshot.ApiMetadataSha256 -ceq
            [string]$script:Manifest.customApi.metadataSha256 -and
        [string]::Join('|', $actualTypes) -ceq [string]::Join('|', $expectedTypes) -and
        [int]$Membership.Count -eq [int]$script:Manifest.solution.membershipCount -and
        [string]$Membership.Fingerprint -ceq
            [string]$script:Manifest.solution.membershipSha256 -and
        [int]$PackageSnapshot.ProtectCandidateCoreStepCount -eq
            [int]$core.preDeploymentDisabledGuardStepCount -and
        [bool]$PackageSnapshot.AllProtectCandidateCoreStepsInactive
}

function Test-ApprovedDevelopmentMembershipDelta {
    param(
        [Parameter(Mandatory)][string[]]$BaselineLines,
        [Parameter(Mandatory)][string[]]$CurrentLines,
        [string]$ApiParameterId,
        [bool]$ApiParameterPresent,
        [string[]]$ExpectedAddedLines
    )
    $baselineSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $currentSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($line in $BaselineLines) {
        if (-not $baselineSet.Add($line)) { return $false }
    }
    foreach ($line in $CurrentLines) {
        if (-not $currentSet.Add($line)) { return $false }
    }
    $missing = @($BaselineLines | Where-Object { -not $currentSet.Contains($_) })
    $extra = @($CurrentLines | Where-Object { -not $baselineSet.Contains($_) })
    if ($missing.Count -ne 0) { return $false }
    if ($PSBoundParameters.ContainsKey('ExpectedAddedLines')) {
        $expectedSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($line in $ExpectedAddedLines) {
            if (-not $expectedSet.Add($line)) { return $false }
        }
        if ($extra.Count -ne $expectedSet.Count) { return $false }
        return @($extra | Where-Object { -not $expectedSet.Contains($_) }).Count -eq 0
    }
    if (-not $ApiParameterPresent) { return $extra.Count -eq 0 }
    if ($extra.Count -ne 1) { return $false }
    $parts = $extra[0].Split('|')
    return $parts.Count -eq 3 -and
        $parts[1] -ceq (ConvertTo-CanonicalGuid -Value $ApiParameterId).ToLowerInvariant()
}

function Assert-DevelopmentDeploymentBaseline {
    param([Parameter(Mandatory)][object]$PackageSnapshot)
    if (-not (Test-Path -LiteralPath $ExpectedDevelopmentBaselinePath -PathType Leaf)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    try {
        $baseline = Get-Content -LiteralPath $ExpectedDevelopmentBaselinePath -Raw | ConvertFrom-Json
    } catch {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $expectedClassification = if ($TargetProfile -ceq 'PROD') {
        'PRODUCTION'
    } else { 'OWNER_DEV_FUNCTIONAL_IDENTITY' }
    if ($null -eq $baseline -or
        $baseline.Classification -cne $expectedClassification -or
        (ConvertTo-NormalizedOrganizationUrl -Value ([string]$baseline.OrganizationUrl)) -cne
            (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        (ConvertTo-CanonicalGuid -Value ([string]$baseline.EnvironmentId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$baseline.OrganizationId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    if ($TargetProfile -ceq 'PROD') {
        $configuration = Get-NormalBusinessConfiguration
        if (-not $baseline.PSObject.Properties['NormalCreateGate'] -or
            -not (Test-ExactBaselineNormalBusinessConfiguration `
                -BaselineValue ([string]$baseline.NormalCreateGate) `
                -CurrentValue $configuration.Value)) {
            Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
        }
        $PackageSnapshot | Add-Member -NotePropertyName NormalBusinessConfiguration -NotePropertyValue ([ordered]@{
            ValueSha256 = $configuration.ValueSha256
            ValueRecordIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($configuration.ValueRecordId))
            DefinitionIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($configuration.DefinitionId))
        }) -Force
    }
    if (Test-SecurityPreservingDevelopmentUpdate) {
        $expectedGate = Get-ExpectedNormalCreateGateValue
        if ([string]$baseline.NormalCreateGate -cne $expectedGate -or
            [string]$PackageSnapshot.NormalCreateGate -cne $expectedGate) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
    }

    $solutionName = [string]$script:Manifest.solution.uniqueName
    $solutions = @(Get-PagedRows -Path "solutions?%24select=solutionid,uniquename,version&%24filter=uniquename%20eq%20%27$solutionName%27")
    $apps = @(Get-PagedRows -Path "appmodules?%24select=appmoduleid,uniquename,statecode&%24filter=uniquename%20eq%20%27srapp%27")
    if ($solutions.Count -ne 1 -or $solutions[0].uniquename -cne $solutionName -or
        [string]$solutions[0].version -cne [string]$script:Manifest.solution.version -or
        [string]$solutions[0].solutionid -ine [string]$baseline.Solution.solutionid -or
        $apps.Count -ne 1 -or $apps[0].uniquename -cne 'srapp' -or
        [string]$apps[0].appmoduleid -ine [string]$baseline.App.appmoduleid -or
        [int]$apps[0].statecode -ne 0 -or
        $PackageSnapshot.ApiUniqueName -cne 'os_sr_cact' -or
        -not $PackageSnapshot.ApiIsPrivate -or
        $PackageSnapshot.ApiIsFunction -or
        [string]$PackageSnapshot.ApiId -ine [string]$baseline.Api.customapiid -or
        [string]$PackageSnapshot.PackageId -ine [string]$baseline.Package.pluginpackageid -or
        [string]$PackageSnapshot.AssemblyId -ine [string]$baseline.Assembly.pluginassemblyid -or
        [string]$PackageSnapshot.AssemblyVersion -cne [string]$baseline.Assembly.version -or
        [string]$PackageSnapshot.HandlerTypeId -ine [string]$baseline.Handler.plugintypeid -or
        [int]$PackageSnapshot.ProtectCandidateCoreStepCount -ne [int]$baseline.Guards.LegacySteps -or
        [int]$baseline.Guards.ActiveLegacySteps -ne 0 -or
        [int]$baseline.Guards.DisabledLegacySteps -ne [int]$baseline.Guards.LegacySteps) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $modifiedOnMatches = Test-PackageModifiedOnMatchesBaseline `
        -CurrentModifiedOn $PackageSnapshot.ModifiedOn `
        -BaselineModifiedOn $baseline.Package.modifiedon `
        -SerializedUtcBaseline:($script:Manifest.PSObject.Properties['scope'] -and
            $script:Manifest.scope -ceq 'CANDIDATE_LIST_PAGINATION_AND_ANSWERED_TO_SCHEDULING' -and
            $ExpectedDevelopmentApiPlanSha256 -cmatch '^[0-9a-f]{64}$')
    $membership = Get-DevelopmentMembershipFingerprint -SolutionId ([string]$solutions[0].solutionid)
    $baselineMembershipLines = @($baseline.Memberships | ForEach-Object {
        '{0}|{1}|{2}' -f [int]$_.componenttype,
            ([string]$_.objectid).ToLowerInvariant(),
            [int]$_.rootcomponentbehavior
    } | Sort-Object -CaseSensitive)
    $apiPlan = Get-ApprovedDevelopmentApiParameterPlan -Baseline $baseline
    if (-not (Test-ReleaseCandidateBaselineSnapshot -PackageSnapshot $PackageSnapshot `
            -Membership $membership)) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $maskInputs = @($PackageSnapshot.ApiInputDetails | Where-Object {
        [string]$_.Name -ceq 'ProfileFieldMask'
    })
    $maskPresent = $maskInputs.Count -eq 1
    if ($apiPlan.Action -ceq 'NO_CHANGE') {
        $membershipMatchesApprovedPlan =
            [string]::Join("`n", $baselineMembershipLines) -ceq
                [string]::Join("`n", @($membership.Lines | Sort-Object -CaseSensitive))
    } elseif ($apiPlan.Action -ceq 'PAGINATION_METADATA_PRESENT') {
        $expectedBaselineMetadataMemberships = @($apiPlan.ExpectedAddedMembershipLines)
        $membershipMatchesApprovedPlan = Test-ApprovedDevelopmentMembershipDelta `
            -BaselineLines $baselineMembershipLines -CurrentLines $membership.Lines `
            -ExpectedAddedLines $expectedBaselineMetadataMemberships
    } else {
        $membershipMatchesApprovedPlan = Test-ApprovedDevelopmentMembershipDelta `
            -BaselineLines $baselineMembershipLines -CurrentLines $membership.Lines `
            -ApiParameterId ([string]$apiPlan.Writes[0].Id) -ApiParameterPresent $maskPresent
    }
    if (-not $modifiedOnMatches) {
        Stop-PackageUpdater 'PACKAGE_MODIFIED_SINCE_BASELINE'
    }
    if (-not $membershipMatchesApprovedPlan -or
        $PackageSnapshot.ProtectCandidateCoreStepCount -ne $baseline.Guards.DisabledLegacySteps) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }

    if ($apiPlan.Action -ceq 'NO_CHANGE') {
        if (-not $maskPresent -or
            -not (Test-ApiContractMatchesReleaseManifest -Snapshot $PackageSnapshot) -or
            [string]$PackageSnapshot.ApiMetadataSha256 -cne
                [string]$baseline.ApiMetadataSha256) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
    } elseif ($apiPlan.Action -ceq 'PAGINATION_METADATA_PRESENT') {
        $actualInputs = @($PackageSnapshot.ApiInputDetails | ForEach-Object {
            '{0}|{1}|{2}' -f [string]$_.Name, [int]$_.Type, [bool]$_.IsOptional
        } | Sort-Object -CaseSensitive)
        $expectedInputs = @($apiPlan.ExpectedRequestParameters | ForEach-Object {
            '{0}|{1}|{2}' -f [string]$_.name, [int]$_.type, [bool]$_.isOptional
        } | Sort-Object -CaseSensitive)
        $actualOutputs = @($PackageSnapshot.ApiOutputDetails | ForEach-Object {
            '{0}|{1}' -f [string]$_.Name, [int]$_.Type
        } | Sort-Object -CaseSensitive)
        $expectedOutputs = @($apiPlan.ExpectedResponseProperties | ForEach-Object {
            '{0}|{1}' -f [string]$_.name, [int]$_.type
        } | Sort-Object -CaseSensitive)
        $baselineLinesFromPlan = @($apiPlan.BaselineMembershipLines | Sort-Object -CaseSensitive)
        if ($PackageSnapshot.ApiInputCount -ne 25 -or
            $PackageSnapshot.ApiOutputCount -ne 11 -or
            [string]::Join('|', $actualInputs) -cne [string]::Join('|', $expectedInputs) -or
            [string]::Join('|', $actualOutputs) -cne [string]::Join('|', $expectedOutputs) -or
            [string]::Join('|', $baselineLinesFromPlan) -cne
                [string]::Join('|', $baselineMembershipLines) -or
            [string]$baseline.ApiMetadataSha256 -cne [string]$apiPlan.BaselineApiMetadataSha256 -or
            [string]$PackageSnapshot.ApiMetadataSha256 -cne
                [string]$apiPlan.ExpectedApiMetadataSha256 -or
            [string]$apiPlan.ExpectedApiMetadataSha256 -cne
                [string]$script:Manifest.customApi.metadataSha256) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
    } else {
        $contract = Get-Content -LiteralPath (Join-Path $script:Root 'docs\PHASE_3C_API_CONTRACT.json') -Raw |
            ConvertFrom-Json
        $expectedInputs = @($contract.inputs | Where-Object {
            $maskPresent -or [string]$_.name -cne 'ProfileFieldMask'
        } | ForEach-Object { [string]$_.name } | Sort-Object -CaseSensitive)
        $expectedOutputs = @($contract.outputs | ForEach-Object { [string]$_.name } |
            Sort-Object -CaseSensitive)
        $actualInputs = @($PackageSnapshot.ApiInputNames | Sort-Object -CaseSensitive)
        $actualOutputs = @($PackageSnapshot.ApiOutputNames | Sort-Object -CaseSensitive)
        $expectedInputCount = if ($maskPresent) { 21 } else { 20 }
        if ($maskInputs.Count -gt 1 -or $PackageSnapshot.ApiInputCount -ne $expectedInputCount -or
            $PackageSnapshot.ApiOutputCount -ne 5 -or
            [string]::Join('|', $actualInputs) -cne [string]::Join('|', $expectedInputs) -or
            [string]::Join('|', $actualOutputs) -cne [string]::Join('|', $expectedOutputs)) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
    }
    if ($apiPlan.Action -cne 'NO_CHANGE' -and
        $apiPlan.Action -cne 'PAGINATION_METADATA_PRESENT' -and $maskPresent -and
        ([string]$maskInputs[0].Id -ine [string]$apiPlan.Writes[0].Id -or
            [string]$maskInputs[0].ApiId -ine [string]$apiPlan.ApiId -or
            [int]$maskInputs[0].Type -ne [int]$apiPlan.Writes[0].Type -or
            [bool]$maskInputs[0].IsOptional -ne [bool]$apiPlan.Writes[0].IsOptional)) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }

    if ($AssemblyOnlyPatch) {
        $security = Get-UnchangedSecuritySnapshot
        Assert-UnchangedPatchSecurity -Snapshot $security
        if (-not $baseline.PSObject.Properties['SecurityBaselineSha256'] -or
            [string]$baseline.SecurityBaselineSha256 -cne [string]$security.Sha256) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_BASELINE_CHANGED'
        }
        $PackageSnapshot | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $security.Sha256 -Force
        $PackageSnapshot | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true -Force
    } elseif (Test-SecurityPreservingDevelopmentUpdate) {
        $security = Get-UnchangedSecuritySnapshot
        Assert-UnchangedPatchSecurity -Snapshot $security `
            -ExpectedSha256 ([string]$script:Manifest.securityPreservingUpdate.securityBaselineSha256)
        $PackageSnapshot | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $security.Sha256 -Force
        $PackageSnapshot | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true -Force
    } else {
        $bsoRoleName = 'BSO-RS Support - BSO'
        $bsoExpected = Get-RolePrivilegeMapFromXml `
            -Path (Join-Path $script:Root 'solutions\Roles\BSO-RS Support - BSO.xml') `
            -ExpectedRoleName $bsoRoleName
        $bsoActual = Get-DevRoleState -RoleName $bsoRoleName
        if (-not (Test-RolePrivilegeMapEqual -Expected $bsoExpected -Actual $bsoActual.Privileges)) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
        }
        $contract = Get-Content -LiteralPath (Join-Path $script:Root 'docs\PHASE_3C_API_CONTRACT.json') -Raw |
            ConvertFrom-Json
        $protectedWritePrivileges = @(
            foreach ($table in $contract.protectedTables) {
                "prvCreate$([string]$table)"
                "prvWrite$([string]$table)"
            }
        )
        if (@($bsoActual.Privileges.Keys | Where-Object { $_ -cin $protectedWritePrivileges }).Count -gt 0) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
        }
        $referenceRoleName = 'BSO-RS Support - Reference Admin'
        $referenceExpected = Get-RolePrivilegeMapFromXml `
            -Path (Join-Path $script:Root 'solutions\Roles\BSO-RS Support - Reference Admin.xml') `
            -ExpectedRoleName $referenceRoleName
        $referenceActual = Get-DevRoleState -RoleName $referenceRoleName
        if (-not (Test-RolePrivilegeMapEqual -Expected $referenceExpected -Actual $referenceActual.Privileges) -or
            $referenceActual.UserAssignmentCount -ne 0 -or
            $referenceActual.TeamAssignmentCount -ne 0) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_PREFLIGHT_FAILED'
        }
    }

    [pscustomobject]@{
        SolutionVersion = [string]$solutions[0].version
        ApplicationUniqueName = [string]$apps[0].uniquename
        PackageModifiedOnMatchesBaseline = $modifiedOnMatches
        SolutionMembershipCount = $membership.Count
        SolutionMembershipSha256 = $membership.Fingerprint
        SolutionMembershipMatchesApprovedPlan = $membershipMatchesApprovedPlan
        SecurityBaselineSha256 = if ($PackageSnapshot.PSObject.Properties['SecurityBaselineSha256']) {
            [string]$PackageSnapshot.SecurityBaselineSha256
        } else { $null }
        ApiInputCount = $PackageSnapshot.ApiInputCount
        ProfileFieldMaskParameterReconciled = $maskPresent
        ApiOutputCount = $PackageSnapshot.ApiOutputCount
        CustomApiMetadataDecision = switch ($apiPlan.Action) {
            'NO_CHANGE' { 'NO_CHANGE' }
            'PAGINATION_METADATA_PRESENT' { 'EXACT_ADDITIVE_PAGINATION_METADATA' }
            default { 'APPROVED_PARAMETER_PLAN' }
        }
        CustomApiMetadataWrites = switch ($apiPlan.Action) {
            'NO_CHANGE' { 0 }
            'PAGINATION_METADATA_PRESENT' { 5 }
            default { 1 }
        }
        ProtectCandidateCoreStepCount = $PackageSnapshot.ProtectCandidateCoreStepCount
        AllProtectCandidateCoreStepsInactive = [bool]$PackageSnapshot.AllProtectCandidateCoreStepsInactive
        NoActiveLegacyHandlers = [bool]$PackageSnapshot.NoActiveLegacyHandlers
        BsoRoleDefinitionUnchanged = $true
        BsoProtectedDirectCreateWriteAbsent = $true
        ReferenceAdminRoleDefinitionUnchanged = $true
        ReferenceAdminRoleUnassigned = if ($AssemblyOnlyPatch -or (Test-SecurityPreservingDevelopmentUpdate)) {
            $security.Roles[1].UserIds.Count -eq 0 -and $security.Roles[1].TeamIds.Count -eq 0
        } else { $true }
        SecurityBaselineUnchanged = $AssemblyOnlyPatch -or (Test-SecurityPreservingDevelopmentUpdate)
    }
}

function Assert-TargetAgreement {
    param([Parameter(Mandatory)][object]$PacIdentity)
    if ($PacIdentity.OrganizationUrl -cne (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        $PacIdentity.OrganizationId -cne (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId) -or
        $PacIdentity.EnvironmentId -cne (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $token = Get-ValidatedDataverseToken -TargetUrl $PacIdentity.OrganizationUrl -PacUserEmail $PacIdentity.UserEmail
    $script:AccessToken = $token
    $script:ApiRoot = $PacIdentity.OrganizationUrl.TrimEnd('/') + '/api/data/v9.2/'
    $who = Invoke-DataverseGet -Path 'WhoAmI'
    if ((ConvertTo-CanonicalGuid -Value ([string]$who.OrganizationId)) -cne
        (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$who.UserId)) -cne $PacIdentity.UserId) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
}

function Assert-ProductionPostPatchBaseline {
    param([Parameter(Mandatory)][object]$Snapshot)
    $baseline = Get-Content -LiteralPath $ExpectedDevelopmentBaselinePath -Raw | ConvertFrom-Json
    if ($baseline.Classification -cne 'PRODUCTION') {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $solutionName = [string]$script:Manifest.solution.uniqueName
    $solutions = @(Get-PagedRows -Path "solutions?%24select=solutionid,uniquename,version&%24filter=uniquename%20eq%20%27$solutionName%27")
    $apps = @(Get-PagedRows -Path "appmodules?%24select=appmoduleid,uniquename,statecode&%24filter=uniquename%20eq%20%27srapp%27")
    if ($solutions.Count -ne 1 -or $solutions[0].uniquename -cne $solutionName -or
        [string]$solutions[0].solutionid -ine [string]$baseline.Solution.solutionid -or
        [string]$solutions[0].version -cne [string]$script:Manifest.solution.version -or
        $apps.Count -ne 1 -or $apps[0].uniquename -cne 'srapp' -or
        [string]$apps[0].appmoduleid -ine [string]$baseline.App.appmoduleid -or
        [int]$apps[0].statecode -ne 0 -or
        [int]$Snapshot.ProtectCandidateCoreStepCount -ne [int]$baseline.Guards.DisabledLegacySteps) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
    $membership = Get-DevelopmentMembershipFingerprint -SolutionId ([string]$solutions[0].solutionid)
    $baselineLines = @($baseline.Memberships | ForEach-Object {
        '{0}|{1}|{2}' -f [int]$_.componenttype, ([string]$_.objectid).ToLowerInvariant(),
            [int]$_.rootcomponentbehavior
    } | Sort-Object -CaseSensitive)
    if ($membership.Count -ne [int]$script:Manifest.solution.membershipCount -or
        $membership.Fingerprint -cne [string]$script:Manifest.solution.membershipSha256 -or
        [string]::Join("`n", $baselineLines) -cne
            [string]::Join("`n", @($membership.Lines | Sort-Object -CaseSensitive))) {
        Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
    }
}

function Invoke-PacPluginPush {
    param(
        [Parameter(Mandatory)][string]$Executable,
        [Parameter(Mandatory)][string[]]$Arguments
    )
    if ($AssemblyOnlyPatch) {
        $packageId = (Get-Content -LiteralPath $ExpectedDevelopmentBaselinePath -Raw | ConvertFrom-Json).Package.pluginpackageid
        $allowed = New-PacPluginPushArguments `
            -NormalizedOrganizationUrl (ConvertTo-NormalizedOrganizationUrl $OrganizationUrl) `
            -ExistingPackageId $packageId -PackageFile $ArtifactPath
        if ($Arguments.Count -ne $allowed.Count -or
            @(
                for ($i = 0; $i -lt $allowed.Count; $i++) {
                    if ($Arguments[$i] -cne $allowed[$i]) { $i }
                }
            ).Count -gt 0) {
            Stop-PackageUpdater 'PACKAGE_SECURITY_METADATA_WRITE_PROHIBITED'
        }
    }
    $path = Get-PacExecutablePath -Executable $Executable
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $path
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $Arguments) { $null = $start.ArgumentList.Add($argument) }
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        $script:DispatchCount++
        if (-not $process.Start()) {
            $script:DispatchCount--
            return [pscustomobject]@{
                ProcessStarted = $false
                ExitCode = -1
                Classification = 'NOT_DISPATCHED'
            }
        }
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $stderr = $stderrTask.GetAwaiter().GetResult()
        $classification = Get-PacPushClassification -ProcessStarted $true `
            -ExitCode $process.ExitCode -StandardOutput $stdout -StandardError $stderr
        [pscustomobject]@{
            ProcessStarted = $true
            ExitCode = $process.ExitCode
            Classification = $classification
        }
    } catch {
        [pscustomobject]@{
            ProcessStarted = $true
            ExitCode = -1
            Classification = 'PAC_RESULT_AMBIGUOUS'
        }
    } finally {
        $process.Dispose()
    }
}

function Set-NormalBusinessConfiguration {
    param(
        [Parameter(Mandatory)][string]$TargetValue,
        [Parameter(Mandatory)][string]$ExpectedCurrentSha256,
        [Parameter(Mandatory)][ValidateSet('activation', 'continuation', 'recovery')][string]$Phase,
        [Parameter(Mandatory)][object]$Journal,
        [Parameter(Mandatory)][string]$JournalPath,
        [switch]$AllowAlreadyTarget
    )
    $section = $Journal.normalBusinessConfiguration
    $targetSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($TargetValue))
    $isActivation = $Phase -cin @('activation', 'continuation')
    $stateProperty = if ($isActivation) { 'activationState' } else { 'recoveryState' }
    $current = Get-NormalBusinessConfiguration
    if ((Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($current.ValueRecordId))) -cne
        [string]$section.valueRecordIdentitySha256 -or
        (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($current.DefinitionId))) -cne
        [string]$section.definitionIdentitySha256) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_IDENTITY_CHANGED'
    }
    if ($current.ValueSha256 -ceq $targetSha256) {
        if (-not $AllowAlreadyTarget) {
            $section[$stateProperty] = 'UNEXPECTED_TARGET_VALUE_REQUIRES_RECONCILIATION'
            $Journal.finalClassification = 'PACKAGE_CONFIGURATION_CONCURRENCY_CONFLICT'
            Save-ExistingJournal -Path $JournalPath -Journal $Journal
            return [pscustomobject]@{ Result = $Journal.finalClassification; DispatchCount = 0 }
        }
        $section[$stateProperty] = 'VERIFIED_ALREADY_TARGET'
        Save-ExistingJournal -Path $JournalPath -Journal $Journal
        return [pscustomobject]@{
            Result = if ($isActivation) { 'V2_CONFIGURATION_VERIFIED' } else { 'V1_CONFIGURATION_RESTORED' }
            DispatchCount = 0
            ValueSha256 = $current.ValueSha256
        }
    }
    if ($current.ValueSha256 -cne $ExpectedCurrentSha256 -or
        -not (Test-NormalBusinessConfiguration -Value $current.Value -Version $(if ($isActivation) { 'v1' } else { 'v2' })) -or
        [string]::IsNullOrWhiteSpace($current.ETag) -or $current.ETag -ceq '*') {
        $section[$stateProperty] = 'CURRENT_CONFIGURATION_CONFLICT'
        $Journal.finalClassification = 'PACKAGE_CONFIGURATION_CONCURRENCY_CONFLICT'
        Save-ExistingJournal -Path $JournalPath -Journal $Journal
        return [pscustomobject]@{ Result = $Journal.finalClassification; DispatchCount = 0 }
    }
    $section[$stateProperty] = 'DISPATCH_RESERVED'
    $section.lastObservedValueSha256 = $current.ValueSha256
    $section.lastObservedEtagSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($current.ETag))
    Save-ExistingJournal -Path $JournalPath -Journal $Journal
    $patchResult = $null
    try {
        $patchResult = Invoke-DataverseConditionalPatch `
            -Path "environmentvariablevalues($($current.ValueRecordId))" `
            -ETag $current.ETag -Body ([ordered]@{ value = $TargetValue })
    } catch {
        $section[$stateProperty] = 'OUTCOME_AMBIGUOUS'
        $Journal.finalClassification = 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        Save-ExistingJournal -Path $JournalPath -Journal $Journal
        return [pscustomobject]@{ Result = $Journal.finalClassification; DispatchCount = 1 }
    }
    if ($patchResult -ceq 'ETAG_CONFLICT') {
        $section[$stateProperty] = 'ETAG_CONFLICT'
        $Journal.finalClassification = 'PACKAGE_CONFIGURATION_CONCURRENCY_CONFLICT'
        Save-ExistingJournal -Path $JournalPath -Journal $Journal
        return [pscustomobject]@{ Result = $Journal.finalClassification; DispatchCount = 1 }
    }
    try { $readback = Get-NormalBusinessConfiguration }
    catch {
        $section[$stateProperty] = 'OUTCOME_AMBIGUOUS'
        $Journal.finalClassification = 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        Save-ExistingJournal -Path $JournalPath -Journal $Journal
        return [pscustomobject]@{ Result = $Journal.finalClassification; DispatchCount = 1 }
    }
    if ($readback.ValueRecordId -cne $current.ValueRecordId -or
        $readback.DefinitionId -cne $current.DefinitionId -or
        $readback.ValueSha256 -cne $targetSha256 -or
    $readback.Value -cne $TargetValue -or $readback.ETag -ceq $current.ETag) {
        $section[$stateProperty] = 'OUTCOME_AMBIGUOUS'
        $section.readbackValueSha256 = $readback.ValueSha256
        $Journal.finalClassification = 'PACKAGE_CONFIGURATION_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        Save-ExistingJournal -Path $JournalPath -Journal $Journal
        return [pscustomobject]@{ Result = $Journal.finalClassification; DispatchCount = 1 }
    }
    $section[$stateProperty] = 'VERIFIED'
    $section.readbackValueSha256 = $readback.ValueSha256
    $section.readbackEtagSha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($readback.ETag))
    $Journal.finalClassification = if ($isActivation) {
        'CORE_1_0_16_AND_V2_CONFIGURATION_CONFIRMED'
    } else { 'CORE_1_0_13_AND_V1_CONFIGURATION_CONFIRMED' }
    Save-ExistingJournal -Path $JournalPath -Journal $Journal
    [pscustomobject]@{
        Result = if ($isActivation) { 'V2_CONFIGURATION_VERIFIED' } else { 'V1_CONFIGURATION_RESTORED' }
        DispatchCount = 1
        ValueSha256 = $readback.ValueSha256
    }
}

function Get-ProductionConfigurationReconciliation {
    param([Parameter(Mandatory)][object]$JournalConfiguration)
    $current = Get-NormalBusinessConfiguration
    $valueRecordMatches = (Get-Sha256FromBytes -Bytes (
        [Text.Encoding]::UTF8.GetBytes($current.ValueRecordId)
    )) -ceq [string]$JournalConfiguration.valueRecordIdentitySha256
    $definitionMatches = (Get-Sha256FromBytes -Bytes (
        [Text.Encoding]::UTF8.GetBytes($current.DefinitionId)
    )) -ceq [string]$JournalConfiguration.definitionIdentitySha256
    if (-not $valueRecordMatches -or -not $definitionMatches) {
        return [pscustomobject]@{
            Classification = 'CONFIGURATION_IDENTITY_MISMATCH'
            ValueSha256 = $current.ValueSha256
            ValueRecordIdentityMatches = $valueRecordMatches
            DefinitionIdentityMatches = $definitionMatches
        }
    }
    $previousValue = $null
    try {
        $previousValue = Unprotect-LocalConfigurationValue `
            -ProtectedValue ([string]$JournalConfiguration.previousValueProtected)
    } catch {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    if ((Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($previousValue))) -cne
        [string]$JournalConfiguration.previousValueSha256 -or
        -not (Test-NormalBusinessConfiguration -Value $previousValue -Version 'v1')) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    $classification = if ($current.ValueSha256 -ceq [string]$JournalConfiguration.policySha256 -and
        (Test-NormalBusinessConfiguration -Value $current.Value -Version 'v2')) {
        'V2_CONFIGURATION_VERIFIED'
    } elseif ($current.ValueSha256 -ceq [string]$JournalConfiguration.previousValueSha256 -and
        $current.Value -ceq $previousValue) {
        'V1_CONFIGURATION_RESTORED'
    } else {
        'CONFIGURATION_VALUE_MISMATCH'
    }
    [pscustomobject]@{
        Classification = $classification
        ValueSha256 = $current.ValueSha256
        ValueRecordIdentityMatches = $true
        DefinitionIdentityMatches = $true
        RecoveryConfiguration = $JournalConfiguration
    }
}

function Get-ProductionConfigurationReconciliationWithoutJournal {
    param(
        [Parameter(Mandatory)][object]$Policy,
        [Parameter(Mandatory)][object]$Baseline
    )
    $previousValue = [string]$Baseline.NormalCreateGate
    if (-not (Test-NormalBusinessConfiguration -Value $previousValue -Version 'v1')) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
    }
    $current = Get-NormalBusinessConfiguration
    $previousHash = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($previousValue))
    $classification = if ($current.Value -ceq $previousValue -and
        $current.ValueSha256 -ceq $previousHash) {
        'V1_CONFIGURATION_REMAINS_ACTIVE'
    } elseif ($current.Value -ceq [string]$Policy.Value -and
        $current.ValueSha256 -ceq [string]$Policy.Sha256 -and
        (Test-NormalBusinessConfiguration -Value $current.Value -Version 'v2')) {
        'V2_CONFIGURATION_VERIFIED'
    } else {
        'CONFIGURATION_VALUE_MISMATCH'
    }
    $recoveryConfiguration = [ordered]@{
        previousValueProtected = Protect-LocalConfigurationValue -Value $previousValue
        previousValueSha256 = $previousHash
        valueRecordIdentitySha256 = Get-Sha256FromBytes -Bytes (
            [Text.Encoding]::UTF8.GetBytes($current.ValueRecordId)
        )
        definitionIdentitySha256 = Get-Sha256FromBytes -Bytes (
            [Text.Encoding]::UTF8.GetBytes($current.DefinitionId)
        )
        policySha256 = [string]$Policy.Sha256
        activationState = if ($classification -ceq 'V2_CONFIGURATION_VERIFIED') {
            'VERIFIED'
        } elseif ($classification -ceq 'V1_CONFIGURATION_REMAINS_ACTIVE') {
            'NOT_DISPATCHED'
        } else { 'OUTCOME_AMBIGUOUS' }
        recoveryState = 'NOT_DISPATCHED'
        evidenceSource = 'PROTECTED_BASELINE_AND_LIVE_CONFIGURATION_READ'
        sourceJournalConfigurationEvidence = 'MISSING'
        observedValueSha256 = $current.ValueSha256
        observedValueEtagSha256 = if ([string]::IsNullOrWhiteSpace($current.ETag)) {
            ''
        } else {
            Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($current.ETag))
        }
    }
    [pscustomobject]@{
        Classification = $classification
        ValueSha256 = $current.ValueSha256
        ValueRecordIdentityMatches = $true
        DefinitionIdentityMatches = $true
        RecoveryConfiguration = $recoveryConfiguration
    }
}

function Get-VerifiedProductionBaseline {
    if (-not (Test-Path -LiteralPath $ExpectedDevelopmentBaselinePath -PathType Leaf)) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    try {
        $baseline = Get-Content -LiteralPath $ExpectedDevelopmentBaselinePath -Raw | ConvertFrom-Json
    } catch {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    if ($null -eq $baseline -or $baseline.Classification -cne 'PRODUCTION' -or
        (ConvertTo-NormalizedOrganizationUrl -Value ([string]$baseline.OrganizationUrl)) -cne
            (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) -or
        (ConvertTo-CanonicalGuid -Value ([string]$baseline.EnvironmentId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedEnvironmentId) -or
        (ConvertTo-CanonicalGuid -Value ([string]$baseline.OrganizationId)) -cne
            (ConvertTo-CanonicalGuid -Value $ExpectedOrganizationId) -or
        -not $baseline.PSObject.Properties['NormalCreateGate'] -or
        -not (Test-NormalBusinessConfiguration -Value ([string]$baseline.NormalCreateGate) -Version 'v1')) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }
    $baseline
}

function Read-ProductionReconciliationEvidence {
    param([Parameter(Mandatory)][string]$SourcePath)
    $sourceFullPath = Assert-ExternalInputPath -Path $SourcePath
    $evidenceFullPath = Assert-ExternalInputPath -Path $ReconciliationEvidencePath
    if (-not (Test-Path -LiteralPath $sourceFullPath -PathType Leaf) -or
        -not (Test-Path -LiteralPath $evidenceFullPath -PathType Leaf)) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_REQUIRED'
    }
    $sourceBytes = [IO.File]::ReadAllBytes($sourceFullPath)
    $sourceHash = Get-Sha256FromBytes -Bytes $sourceBytes
    $evidenceBytes = [IO.File]::ReadAllBytes($evidenceFullPath)
    $evidenceHash = Get-Sha256FromBytes -Bytes $evidenceBytes
    if ($evidenceHash -cne $ExpectedReconciliationEvidenceSha256) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_INVALID'
    }
    try {
        $source = [Text.UTF8Encoding]::new($false, $true).GetString($sourceBytes) | ConvertFrom-Json
        $evidence = [Text.UTF8Encoding]::new($false, $true).GetString($evidenceBytes) | ConvertFrom-Json
    } catch {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_INVALID'
    }
    Assert-ReconcileJournal -Journal $source
    $required = @(
        'schemaVersion', 'evidenceKind', 'sourceJournalSha256', 'targetEnvironmentIdentitySha256',
        'targetOrganizationIdentitySha256', 'artifactSha256', 'packageRecordIdentitySha256',
        'packageInstallationEstablished', 'assemblyVersion', 'packageVersion',
        'serverPackageBytesAvailable', 'preflightTopology', 'packageTopologyPredicates',
        'securityBaselineSha256', 'protectedBaselineSha256', 'rollbackArtifactSha256', 'rollbackAssemblySha256',
        'configurationClassification', 'normalBusinessConfiguration'
    )
    if ($null -eq $evidence -or
        @($required | Where-Object { -not $evidence.PSObject.Properties[$_] }).Count -gt 0 -or
        [int]$evidence.schemaVersion -ne 1 -or
        [string]$evidence.evidenceKind -cne 'PROD_CORE_1_0_16_READ_ONLY_RECONCILIATION' -or
        [string]$evidence.sourceJournalSha256 -cne $sourceHash -or
        [string]$evidence.targetEnvironmentIdentitySha256 -cne
            (Get-TargetIdentityFingerprint -Identifier $ExpectedEnvironmentId) -or
        [string]$evidence.targetOrganizationIdentitySha256 -cne
            (Get-TargetIdentityFingerprint -Identifier $ExpectedOrganizationId) -or
        [string]$evidence.artifactSha256 -cne [string]$script:Manifest.candidateCore.packageSha256 -or
        [string]$evidence.packageRecordIdentitySha256 -cne [string]$source.packageRecordIdentitySha256 -or
        $evidence.packageInstallationEstablished -isnot [bool] -or
        -not $evidence.packageInstallationEstablished -or
        [string]$evidence.assemblyVersion -cne (Get-ManifestAssemblyVersion) -or
        [string]$evidence.packageVersion -cne (Get-ManifestRegisteredPackageVersion) -or
        $evidence.serverPackageBytesAvailable -isnot [bool] -or
        [string]$evidence.securityBaselineSha256 -cne
            [string]$script:Manifest.patchDeployment.securityBaselineSha256 -or
        [string]$evidence.protectedBaselineSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$evidence.rollbackArtifactSha256 -cne
            [string]$script:Manifest.candidateCore.rollbackArtifact.packageSha256 -or
        [string]$evidence.rollbackAssemblySha256 -cne
            [string]$script:Manifest.candidateCore.rollbackArtifact.embeddedAssemblySha256 -or
        [string]$evidence.configurationClassification -cne 'V1_CONFIGURATION_REMAINS_ACTIVE' -or
        $null -eq $evidence.preflightTopology -or
        $null -eq $evidence.normalBusinessConfiguration -or
        [string]$evidence.normalBusinessConfiguration.previousValueSha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$evidence.normalBusinessConfiguration.policySha256 -cnotmatch '^[0-9a-f]{64}$' -or
        [string]$evidence.normalBusinessConfiguration.activationState -cne 'NOT_DISPATCHED' -or
        [string]$evidence.normalBusinessConfiguration.sourceJournalConfigurationEvidence -cne 'MISSING') {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_INVALID'
    }
    [pscustomobject]@{
        Evidence = $evidence
        EvidenceSha256 = $evidenceHash
        Source = $source
        SourceJournalSha256 = $sourceHash
    }
}

function Invoke-ProductionConfigurationContinuation {
    param(
        [Parameter(Mandatory)][object]$Policy,
        [Parameter(Mandatory)][object]$Evidence
    )
    if (Test-Path -LiteralPath $JournalPath) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS'
    }
    $reconciliationEvidence = $Evidence.Evidence
    $previousValue = Unprotect-LocalConfigurationValue -ProtectedValue `
        ([string]$reconciliationEvidence.normalBusinessConfiguration.previousValueProtected)
    $previousValueHash = Get-Sha256FromBytes -Bytes (
        [Text.Encoding]::UTF8.GetBytes($previousValue)
    )
    if ([string]$reconciliationEvidence.normalBusinessConfiguration.policySha256 -cne [string]$Policy.Sha256 -or
        [string]$reconciliationEvidence.normalBusinessConfiguration.previousValueSha256 -cne $previousValueHash) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_INVALID'
    }
    $baseline = Get-VerifiedProductionBaseline
    if ([string]$reconciliationEvidence.protectedBaselineSha256 -cne
        (Get-FileHash -LiteralPath $ExpectedDevelopmentBaselinePath -Algorithm SHA256).Hash.ToLowerInvariant()) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_INVALID'
    }
    $packageRows = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
    $package = Resolve-PackageMatch -Rows $packageRows -UniqueName $ExpectedPackageUniqueName
    if ((Get-PackageIdFingerprint -PackageId ([string]$package.pluginpackageid)) -cne
        [string]$reconciliationEvidence.packageRecordIdentitySha256) {
        Stop-PackageUpdater 'PACKAGE_IDENTITY_AMBIGUOUS'
    }
    $snapshot = Get-TopologySnapshot -PackageRow $package `
        -PackageCountBefore ([int]$reconciliationEvidence.preflightTopology.packageCount) `
        -Before $reconciliationEvidence.preflightTopology
    Assert-PreflightTopology -Snapshot $snapshot
    Assert-ProductionPostPatchBaseline -Snapshot $snapshot
    $security = Get-UnchangedSecuritySnapshot
    Assert-UnchangedPatchSecurity -Snapshot $security
    $snapshot | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $security.Sha256 -Force
    $snapshot | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true -Force
    if (-not (Test-SnapshotEquivalent -Before $reconciliationEvidence.preflightTopology -After $snapshot `
            -ExpectedAssemblyVersion (Get-ManifestAssemblyVersion) `
            -ExpectedPackageVersion (Get-ManifestRegisteredPackageVersion))) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_CONTINUATION_EVIDENCE_INVALID'
    }
    $currentConfiguration = Get-NormalBusinessConfiguration
    if ($currentConfiguration.ValueSha256 -cne
            [string]$reconciliationEvidence.normalBusinessConfiguration.previousValueSha256 -or
        $currentConfiguration.Value -cne $baseline.NormalCreateGate -or
        -not (Test-NormalBusinessConfiguration -Value $currentConfiguration.Value -Version 'v1')) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
    }
    $journal = New-PackageUpdaterJournal -Profile 'PROD' `
        -UniqueName $ExpectedPackageUniqueName -ArtifactSha256 $artifact.Sha256 `
        -EnvironmentId $ExpectedEnvironmentId -OrganizationId $ExpectedOrganizationId
    $journal.packageRecordIdentitySha256 = $snapshot.PackageIdFingerprint
    $journal.assemblyOnlyPatch = $true
    $journal.packageDispatchCount = 0
    $journal.sourceApplyJournalSha256 = $Evidence.SourceJournalSha256
    $journal.reconciliationEvidenceSha256 = $Evidence.EvidenceSha256
    $journal.rollbackArtifactSha256 = [string]$reconciliationEvidence.rollbackArtifactSha256
    $journal.rollbackAssemblySha256 = [string]$reconciliationEvidence.rollbackAssemblySha256
    $journal.preflightTopology = $reconciliationEvidence.preflightTopology
    $journal.preflightTopology.securityBaselineSha256 = $security.Sha256
    $section = [ordered]@{}
    foreach ($property in $reconciliationEvidence.normalBusinessConfiguration.PSObject.Properties) {
        $section[$property.Name] = $property.Value
    }
    $section.activationState = 'NOT_DISPATCHED'
    $journal.normalBusinessConfiguration = $section
    $journal.finalClassification = 'CONFIGURATION_ONLY_CONTINUATION_READY'
    Write-NewJournal -Path $JournalPath -Journal $journal
    $state = Set-NormalBusinessConfiguration -TargetValue $Policy.Value `
        -ExpectedCurrentSha256 ([string]$section.previousValueSha256) `
        -Phase continuation -Journal $journal -JournalPath $JournalPath
    [pscustomobject]@{
        Result = if ($state.Result -ceq 'V2_CONFIGURATION_VERIFIED') {
            'CORE_1_0_16_AND_V2_CONFIGURATION_CONFIRMED'
        } else { $state.Result }
        PackageVersion = [string]$snapshot.PackageVersion
        AssemblyVersion = [string]$snapshot.AssemblyVersion
        PackageDispatchCount = 0
        ConfigurationDispatchCount = [int]$state.DispatchCount
        RetryCount = 0
        JournalWritten = $true
        ServerPackageBytesAvailable = [bool]$snapshot.ServerPackageBytesAvailable
        RawConfigurationLogged = $false
    }
}

function Invoke-ProductionRecovery {
    param(
        [Parameter(Mandatory)][object]$Source,
        [Parameter(Mandatory)][object]$RollbackArtifact
    )
    if (Test-Path -LiteralPath $JournalPath) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS'
    }
    $packageRows = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
    $package = Resolve-PackageMatch -Rows $packageRows -UniqueName $ExpectedPackageUniqueName
    $packageFingerprint = Get-PackageIdFingerprint -PackageId ([string]$package.pluginpackageid)
    if ($packageFingerprint -cne [string]$Source.Journal.packageRecordIdentitySha256) {
        Stop-PackageUpdater 'PACKAGE_IDENTITY_AMBIGUOUS'
    }
    $packageCount = @(Get-PagedRows -Path 'pluginpackages?$select=pluginpackageid').Count
    $before = Get-TopologySnapshot -PackageRow $package -PackageCountBefore $packageCount -Before $null
    Assert-PreflightTopology -Snapshot $before
    Assert-ProductionPostPatchBaseline -Snapshot $before
    $security = Get-UnchangedSecuritySnapshot
    Assert-UnchangedPatchSecurity -Snapshot $security
    $before | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $security.Sha256 -Force
    $before | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true -Force
    $rollback = $script:Manifest.candidateCore.rollbackArtifact
    if ([string]$before.AssemblyVersion -cnotin @(
        (Get-ManifestAssemblyVersion), [string]$rollback.assemblyVersion
    )) {
        Stop-PackageUpdater 'PACKAGE_RECOVERY_SOURCE_STATE_REJECTED'
    }
    $configuration = Get-NormalBusinessConfiguration
    $sourceConfiguration = $Source.Configuration
    if ((Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($configuration.ValueRecordId))) -cne
        [string]$sourceConfiguration.valueRecordIdentitySha256 -or
        (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($configuration.DefinitionId))) -cne
        [string]$sourceConfiguration.definitionIdentitySha256) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_IDENTITY_CHANGED'
    }
    $previousHash = [string]$sourceConfiguration.previousValueSha256
    $policyHash = [string]$sourceConfiguration.policySha256
    if (($configuration.ValueSha256 -cne $previousHash -and $configuration.ValueSha256 -cne $policyHash) -or
        ($configuration.ValueSha256 -ceq $previousHash -and
            -not (Test-NormalBusinessConfiguration -Value $configuration.Value -Version 'v1')) -or
        ($configuration.ValueSha256 -ceq $policyHash -and
            -not (Test-NormalBusinessConfiguration -Value $configuration.Value -Version 'v2'))) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
    }

    $journal = New-PackageUpdaterJournal -Profile 'PROD' `
        -UniqueName $ExpectedPackageUniqueName -ArtifactSha256 $RollbackArtifact.Sha256 `
        -EnvironmentId $ExpectedEnvironmentId -OrganizationId $ExpectedOrganizationId
    $journal.packageRecordIdentitySha256 = $before.PackageIdFingerprint
    $journal.assemblyOnlyPatch = $true
    $journal.recoverySourceJournalIdentitySha256 = Get-Sha256FromBytes -Bytes (
        [IO.File]::ReadAllBytes([IO.Path]::GetFullPath($RecoverySourceJournalPath))
    )
    $journal.normalBusinessConfiguration = [ordered]@{
        previousValueProtected = [string]$sourceConfiguration.previousValueProtected
        previousValueSha256 = $previousHash
        valueRecordIdentitySha256 = [string]$sourceConfiguration.valueRecordIdentitySha256
        definitionIdentitySha256 = [string]$sourceConfiguration.definitionIdentitySha256
        policySha256 = $policyHash
        activationState = 'NOT_APPLICABLE'
        recoveryState = 'NOT_DISPATCHED'
    }
    $journal.preflightTopology = [ordered]@{
        packageRecordIdentitySha256 = $before.PackageIdFingerprint
        packageVersion = [string]$before.PackageVersion
        assemblyVersion = [string]$before.AssemblyVersion
        modifiedOn = ([DateTimeOffset]$before.ModifiedOn).ToUniversalTime().ToString('o')
        packageAssemblyIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($before.AssemblyId.ToLowerInvariant()))
        handlerTypeIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($before.HandlerTypeId.ToLowerInvariant()))
        apiMetadataSha256 = $before.ApiMetadataSha256
        legacyAssemblyIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($before.LegacyAssemblyId.ToLowerInvariant()))
        legacyAssemblySha256 = $before.LegacyAssemblySha256
        packageCount = $before.PackageCount
        securityBaselineSha256 = $security.Sha256
        predicates = Get-SanitizedTopologyPredicates -Snapshot $before
    }
    if ([string]$before.AssemblyVersion -ceq (Get-ManifestAssemblyVersion)) {
        $fresh = Invoke-DataverseGet -Path "pluginpackages($($before.PackageId))?`$select=pluginpackageid,modifiedon"
        if (-not (Test-PackageModifiedOnMatchesBaseline -CurrentModifiedOn $fresh.modifiedon `
                -BaselineModifiedOn $before.ModifiedOn) -or
            (Get-FileHash -LiteralPath $RollbackArtifact.FullPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne
                [string]$RollbackArtifact.Sha256) {
            Stop-PackageUpdater 'PACKAGE_MODIFIED_SINCE_BASELINE'
        }
        $arguments = New-PacPluginPushArguments `
            -NormalizedOrganizationUrl (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) `
            -ExistingPackageId $before.PackageId -PackageFile $RollbackArtifact.FullPath
        $packageState = Invoke-OneShotDispatchStateMachine -Path $JournalPath -Journal $journal `
            -ExpectedAssemblyVersion ([string]$rollback.assemblyVersion) `
            -ExpectedPackageVersion (Get-ManifestRegisteredPackageVersion) `
            -Dispatch { Invoke-PacPluginPush -Executable $PacPath -Arguments $arguments } `
            -Reconcile {
                $afterRows = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
                $afterPackage = Resolve-PackageMatch -Rows $afterRows -UniqueName $ExpectedPackageUniqueName
                $after = Get-TopologySnapshot -PackageRow $afterPackage `
                    -PackageCountBefore $before.PackageCount -Before $before
                $afterSecurity = Get-UnchangedSecuritySnapshot
                Assert-UnchangedPatchSecurity -Snapshot $afterSecurity
                $after | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $afterSecurity.Sha256 -Force
                $after | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true -Force
                Assert-ProductionPostPatchBaseline -Snapshot $after
                $after
            }
        if ($packageState.Result -cne 'DEPLOYMENT_CONFIRMED') { return $packageState }
    } else {
        $journal.dispatchState = 'RECOVERY_ALREADY_ON_ROLLBACK'
        $journal.dispatchCount = 0
        $journal.finalClassification = 'ROLLBACK_PACKAGE_ALREADY_VERIFIED'
        Write-NewJournal -Path $JournalPath -Journal $journal
    }

    $recoveryValue = $Source.PreviousValue
    $currentConfiguration = Get-NormalBusinessConfiguration
    if ($currentConfiguration.ValueSha256 -cne $previousHash -and
        $currentConfiguration.ValueSha256 -cne $policyHash) {
        Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
    }
    $configurationState = Set-NormalBusinessConfiguration -TargetValue $recoveryValue `
        -ExpectedCurrentSha256 $policyHash -Phase recovery -Journal $journal `
        -JournalPath $JournalPath -AllowAlreadyTarget
    if ($configurationState.Result -cne 'V1_CONFIGURATION_RESTORED') {
        return [pscustomobject]@{
            Result = $configurationState.Result
            DispatchCount = [int]$journal.dispatchCount
            ConfigurationDispatchCount = [int]$configurationState.DispatchCount
            JournalWritten = $true
        }
    }
    [pscustomobject]@{
        Result = 'CORE_1_0_13_AND_V1_CONFIGURATION_CONFIRMED'
        PackageVersion = [string]$rollback.artifactPackageVersion
        AssemblyVersion = [string]$rollback.assemblyVersion
        PackageSha256 = [string]$RollbackArtifact.Sha256
        ConfigurationSha256 = $previousHash
        DispatchCount = [int]$journal.dispatchCount
        ConfigurationDispatchCount = [int]$configurationState.DispatchCount
        RetryCount = 0
        JournalWritten = $true
        RawConfigurationLogged = $false
    }
}

function New-PlanResult {
    param(
        [Parameter(Mandatory)][object]$Artifact,
        [AllowNull()][object]$RollbackArtifact
    )
    [pscustomobject]@{
        Result = 'PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED'
        TargetProfile = $TargetProfile
        PackageFileName = $Artifact.FileName
        PackageSha256 = $Artifact.Sha256
        PackageUniqueName = $Artifact.UniqueName
        ArtifactPackageVersion = $Artifact.Version
        RegisteredPackageVersion = Get-ManifestRegisteredPackageVersion
        AssemblyVersion = $Artifact.AssemblyVersion
        FileVersion = $Artifact.FileVersion
        ProductVersion = $Artifact.ProductVersion
        RollbackPackageSha256 = if ($null -eq $RollbackArtifact) { $null } else { $RollbackArtifact.Sha256 }
        RollbackAssemblyVersion = if ($null -eq $RollbackArtifact) { $null } else { $RollbackArtifact.AssemblyVersion }
        HandlerTypeName = $Artifact.HandlerTypeName
        PacCommand = 'pac plugin push'
        ArgumentContract = @(
            '--environment <approved-target-url>',
            '--pluginId <existing-pluginpackageid>',
            '--pluginFile <validated-package-file>',
            '--type Nuget',
            '--configuration Release'
        )
        MaximumDispatchCount = 1
        AutomaticRetries = 0
        NetworkOperations = 0
        JournalWritten = $false
        ReadOnlyRequestCount = 0
        PacVersionCheckCount = 0
        PacIdentityCheckCount = 0
        DispatchCount = 0
    }
}

function Invoke-PackageUpdaterMain {
    Assert-UpdaterInputs -RequestedMode $Mode
    $rollback = if ($script:Manifest.candidateCore.PSObject.Properties['rollbackArtifact']) {
        $script:Manifest.candidateCore.rollbackArtifact
    } else { $null }
    $isRollbackArtifact = $Mode -ceq 'Recover' -or
        ($Mode -ceq 'Reconcile' -and $ExpectedPackageSha256 -ceq [string]$rollback.packageSha256)
    $artifact = Get-PackageArtifactEvidence -Path $ArtifactPath `
        -ExpectedSha256 $ExpectedPackageSha256 `
        -ExpectedUniqueName $ExpectedPackageUniqueName `
        -ExpectedHandler $ExpectedHandlerTypeName `
        -ExpectedAssemblySha256 $ExpectedAssemblySha256 `
        -ExpectedPackageVersion $(if ($isRollbackArtifact) { [string]$rollback.artifactPackageVersion } else { Get-ManifestArtifactPackageVersion }) `
        -ExpectedAssemblyVersion $(if ($isRollbackArtifact) { [string]$rollback.assemblyVersion } else { Get-ManifestAssemblyVersion }) `
        -ExpectedFileVersion $(if ($isRollbackArtifact) { [string]$rollback.fileVersion } else { Get-ManifestFileVersion }) `
        -ExpectedProductVersion $(if ($isRollbackArtifact) { [string]$rollback.productVersion } else { Get-ManifestProductVersion }) `
        -ExpectedPluginTypes (Get-ManifestExpectedPluginTypes)
    $rollbackArtifact = $null
    if (-not [string]::IsNullOrWhiteSpace($RollbackArtifactPath) -and -not $isRollbackArtifact) {
        if ($null -eq $rollback) { Stop-PackageUpdater 'PACKAGE_ROLLBACK_ARTIFACT_VALIDATION_FAILED' }
        $rollbackArtifact = Get-PackageArtifactEvidence -Path $RollbackArtifactPath `
            -ExpectedSha256 ([string]$rollback.packageSha256) `
            -ExpectedAssemblySha256 ([string]$rollback.embeddedAssemblySha256) `
            -ExpectedUniqueName $ExpectedPackageUniqueName `
            -ExpectedHandler $ExpectedHandlerTypeName `
            -ExpectedPackageVersion ([string]$rollback.artifactPackageVersion) `
            -ExpectedAssemblyVersion ([string]$rollback.assemblyVersion) `
            -ExpectedFileVersion ([string]$rollback.fileVersion) `
            -ExpectedProductVersion ([string]$rollback.productVersion) `
            -ExpectedPluginTypes (Get-ManifestExpectedPluginTypes)
    }
    if ($Mode -ceq 'Plan') {
        return New-PlanResult -Artifact $artifact -RollbackArtifact $rollbackArtifact
    }

    if ($Mode -ceq 'Apply' -and (Test-Path -LiteralPath $JournalPath)) {
        Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS'
    }
    $journal = $null
    if ($Mode -ceq 'Reconcile') {
        if (-not (Test-Path -LiteralPath $JournalPath -PathType Leaf)) {
            Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_FOUND'
        }
        try {
            $sourceJournalBytes = [IO.File]::ReadAllBytes([IO.Path]::GetFullPath($JournalPath))
            $sourceJournalSha256 = Get-Sha256FromBytes -Bytes $sourceJournalBytes
            $journal = [Text.UTF8Encoding]::new($false, $true).GetString(
                $sourceJournalBytes
            ) | ConvertFrom-Json
        } catch {
            Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
        }
        if ($null -eq $journal) { Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE' }
        Assert-ReconcileJournal -Journal $journal
        $script:PriorDispatchCount = [int]$journal.dispatchCount
    }
    $normalPolicy = $null
    $recoverySource = $null
    $approval = $null
    $continuationEvidence = $null
    if ($TargetProfile -ceq 'TEST') {
        $approval = Assert-ApprovedTargetEvidence -Profile $TargetProfile
    } elseif ($TargetProfile -ceq 'PROD') {
        if ($Mode -ceq 'Apply') {
            $normalPolicy = Get-NormalBusinessPolicyEvidence -Path $NormalBusinessPolicyPath
            $approval = Assert-ProductionApprovalEvidence -Operation DEPLOY `
                -NormalBusinessPolicySha256 $normalPolicy.Sha256
        } elseif ($Mode -ceq 'Recover') {
            $recoverySource = Read-ProductionRecoverySource -Path $RecoverySourceJournalPath
            $approval = Assert-ProductionApprovalEvidence -Operation RECOVER `
                -NormalBusinessPolicySha256 ([string]$recoverySource.Configuration.policySha256)
        } elseif ($Mode -ceq 'Reconcile') {
            $normalPolicy = Get-NormalBusinessPolicyEvidence -Path $NormalBusinessPolicyPath
            $configurationSection = $journal.PSObject.Properties['normalBusinessConfiguration']
            if ($null -ne $configurationSection -and $null -ne $configurationSection.Value -and
                [string]$configurationSection.Value.policySha256 -cne [string]$normalPolicy.Sha256) {
                Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE'
            }
            $approval = Assert-ProductionApprovalEvidence -Operation RECONCILE `
                -NormalBusinessPolicySha256 $normalPolicy.Sha256 `
                -SourceJournalSha256 $sourceJournalSha256
        } elseif ($Mode -ceq 'ContinueConfiguration') {
            $normalPolicy = Get-NormalBusinessPolicyEvidence -Path $NormalBusinessPolicyPath
            $continuationEvidence = Read-ProductionReconciliationEvidence -SourcePath $SourceJournalPath
            $approval = Assert-ProductionApprovalEvidence -Operation CONTINUE_CONFIGURATION `
                -NormalBusinessPolicySha256 $normalPolicy.Sha256 `
                -ReconciliationEvidenceSha256 $continuationEvidence.EvidenceSha256
        }
    }
    $pacIdentity = Get-PacTargetIdentity -Executable $PacPath
    Assert-TargetAgreement -PacIdentity $pacIdentity
    $expectedEnvironmentName = if ($TargetProfile -ceq 'DEV') {
        $ExpectedEnvironmentDisplayName
    } elseif ($TargetProfile -ceq 'PROD') {
        [string]$script:Manifest.releaseCandidate.target.environmentName
    } else {
        [string]$approval.environmentName
    }
    if ($pacIdentity.EnvironmentName -cne $expectedEnvironmentName) {
        Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
    }

    if ($Mode -ceq 'Preflight') {
        $packages = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
        $package = Resolve-PackageMatch -Rows $packages -UniqueName $ExpectedPackageUniqueName
        $packageCount = @(Get-PagedRows -Path 'pluginpackages?$select=pluginpackageid').Count
        $snapshot = Get-TopologySnapshot -PackageRow $package -PackageCountBefore $packageCount -Before $null
        Assert-PreflightTopology -Snapshot $snapshot
        $baseline = Assert-DevelopmentDeploymentBaseline -PackageSnapshot $snapshot
        return [pscustomobject]@{
            Result = if ($TargetProfile -ceq 'PROD') { 'PROD_ASSEMBLY_PATCH_PREFLIGHT_READY_NOT_DISPATCHED' } else { 'P0_PROFILE_MASK_DEV_PREFLIGHT_READY_NOT_DISPATCHED' }
            Classification = if ($TargetProfile -ceq 'PROD') { 'PROD_ASSEMBLY_PATCH_PREFLIGHT_READY' } else { 'PROFILE_FIELD_MASK_DEV_DEPLOYMENT_PREFLIGHT_READY' }
            EnvironmentName = $pacIdentity.EnvironmentName
            PackageUniqueName = $snapshot.PackageName
            PackageVersion = $snapshot.PackageVersion
            Topology = $baseline
            DispatchCount = 0
            RetryCount = 0
            JournalWritten = $false
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            PacIdentityCheckCount = $script:PacIdentityCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount
            CredentialsLogged = $false
            RawFaultTextLogged = $false
        }
    }

    if ($Mode -ceq 'Recover') {
        if (Test-Path -LiteralPath $JournalPath) {
            Stop-PackageUpdater 'PACKAGE_DISPATCH_JOURNAL_ALREADY_EXISTS'
        }
        return Invoke-ProductionRecovery -Source $recoverySource -RollbackArtifact $artifact
    }

    if ($Mode -ceq 'ContinueConfiguration') {
        return Invoke-ProductionConfigurationContinuation -Policy $normalPolicy `
            -Evidence $continuationEvidence
    }

    if ($Mode -ceq 'Reconcile') {
        $packages = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
        $package = Resolve-PackageMatch -Rows $packages -UniqueName $ExpectedPackageUniqueName
        if ((Get-PackageIdFingerprint -PackageId ([string]$package.pluginpackageid)) -cne
            [string]$journal.packageRecordIdentitySha256) {
            Stop-PackageUpdater 'PACKAGE_IDENTITY_AMBIGUOUS'
        }
        $snapshot = Get-TopologySnapshot -PackageRow $package -PackageCountBefore ([int]$journal.preflightTopology.PackageCount) -Before $journal.preflightTopology
        if ($AssemblyOnlyPatch) {
            Assert-PreflightTopology -Snapshot $snapshot
        }
        if ($AssemblyOnlyPatch -or (Test-SecurityPreservingDevelopmentUpdate)) {
            $security = Get-UnchangedSecuritySnapshot
            Assert-UnchangedPatchSecurity -Snapshot $security
            $snapshot | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $security.Sha256
            $snapshot | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true
        }
        if ($TargetProfile -ceq 'PROD' -and $AssemblyOnlyPatch) {
            Assert-ProductionPostPatchBaseline -Snapshot $snapshot
        }
        if ($TargetProfile -ceq 'PROD' -and
            -not (Test-SnapshotEquivalent -Before $journal.preflightTopology -After $snapshot `
                -ExpectedAssemblyVersion (Get-ManifestAssemblyVersion) `
                -ExpectedPackageVersion (Get-ManifestRegisteredPackageVersion))) {
            Stop-PackageUpdater 'PACKAGE_TOPOLOGY_PREFLIGHT_FAILED'
        }
        $predicates = Get-SanitizedTopologyPredicates -Snapshot $snapshot
        if ($TargetProfile -ceq 'PROD') {
            $baseline = Get-VerifiedProductionBaseline
            $protectedBaselineHash = (Get-FileHash -LiteralPath $ExpectedDevelopmentBaselinePath `
                -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($journal.PSObject.Properties['protectedBaselineSha256'] -and
                [string]$journal.protectedBaselineSha256 -cne $protectedBaselineHash) {
                Stop-PackageUpdater 'PACKAGE_TARGET_IDENTITY_MISMATCH'
            }
            $configurationSection = $journal.PSObject.Properties['normalBusinessConfiguration']
            if ($null -ne $configurationSection -and $null -ne $configurationSection.Value) {
                $configurationReconciliation = Get-ProductionConfigurationReconciliation `
                    -JournalConfiguration $configurationSection.Value
            } else {
                $configurationReconciliation = Get-ProductionConfigurationReconciliationWithoutJournal `
                    -Policy $normalPolicy -Baseline $baseline
            }
            if (-not $configurationReconciliation.ValueRecordIdentityMatches -or
                -not $configurationReconciliation.DefinitionIdentityMatches) {
                Stop-PackageUpdater 'PACKAGE_CONFIGURATION_IDENTITY_CHANGED'
            }
            $predicates.normalBusinessConfiguration = $configurationReconciliation.Classification
            $predicates.normalBusinessConfigurationSha256 = $configurationReconciliation.ValueSha256
            $predicates.normalBusinessConfigurationValueRecordIdentityMatches = $true
            $predicates.normalBusinessConfigurationDefinitionIdentityMatches = $true
            $sourceDispatchReconciliation = $journal.PSObject.Properties['reconciliation']
            $sourceDispatchPredicates = if ($null -eq $sourceDispatchReconciliation) {
                $null
            } else { $sourceDispatchReconciliation.Value }
            $sourceDispatchConfirmed = $journal.dispatchState -ceq 'RECONCILED' -and
                $journal.pacExitClassification -ceq 'PAC_SUCCESS_REPORTED' -and
                [int]$journal.dispatchCount -eq 1 -and [int]$journal.retryCount -eq 0 -and
                $null -ne $sourceDispatchPredicates -and
                [bool]$sourceDispatchPredicates.assemblyVersionUpdated -and
                [bool]$sourceDispatchPredicates.modifiedOnAdvanced -and
                [bool]$sourceDispatchPredicates.securityBaselineUnchanged -and
                [string]$sourceDispatchPredicates.securityBaselineSha256 -ceq
                    [string]$script:Manifest.patchDeployment.securityBaselineSha256
            $packageInstallationEstablished = $sourceDispatchConfirmed -and
                [string]$snapshot.AssemblyVersion -ceq
                (Get-ManifestAssemblyVersion) -and
                [string]$snapshot.PackageVersion -ceq (Get-ManifestRegisteredPackageVersion) -and
                [bool]$snapshot.AssemblyVersionUpdated -and
                [bool]$snapshot.SecurityBaselineUnchanged
            $classification = if (-not $packageInstallationEstablished) {
                'CORE_1_0_16_INSTALLATION_NOT_ESTABLISHED'
            } elseif ($configurationReconciliation.Classification -ceq 'V2_CONFIGURATION_VERIFIED') {
                'CORE_1_0_16_AND_V2_CONFIGURATION_READBACK_CONFIRMED'
            } elseif ($configurationReconciliation.Classification -ceq 'V1_CONFIGURATION_REMAINS_ACTIVE') {
                'CORE_1_0_16_INSTALLED_V1_CONFIGURATION_REMAINS_ACTIVE'
            } else {
                'CORE_CONFIGURATION_STATE_REQUIRES_OWNER_REVIEW'
            }
            $reconciliation = [ordered]@{
                schemaVersion = 1
                evidenceKind = 'PROD_CORE_1_0_16_READ_ONLY_RECONCILIATION'
                createdAtUtc = [DateTime]::UtcNow.ToString('o')
                targetProfile = 'PROD'
                targetEnvironmentIdentitySha256 = Get-TargetIdentityFingerprint -Identifier $ExpectedEnvironmentId
                targetOrganizationIdentitySha256 = Get-TargetIdentityFingerprint -Identifier $ExpectedOrganizationId
                sourceJournalSha256 = $sourceJournalSha256
                sourceJournalDispatchCount = [int]$journal.dispatchCount
                sourceJournalRetryCount = [int]$journal.retryCount
                artifactSha256 = [string]$journal.artifactSha256
                packageRecordIdentitySha256 = [string]$snapshot.PackageIdFingerprint
                packageInstallationEstablished = [bool]$packageInstallationEstablished
                packageInstallationEvidenceSource = if ($packageInstallationEstablished) {
                    'PAC_SUCCESS_REPORTED_AND_RECONCILED_TOPOLOGY'
                } else { 'INSUFFICIENT_SOURCE_DISPATCH_EVIDENCE' }
                sourceDispatchModifiedOnAdvanced = if ($null -eq $sourceDispatchPredicates) {
                    $false
                } else { [bool]$sourceDispatchPredicates.modifiedOnAdvanced }
                currentPreDispatchModifiedOnAvailable =
                    [bool]$journal.preflightTopology.PSObject.Properties['ModifiedOn']
                packageVersion = [string]$snapshot.PackageVersion
                assemblyVersion = [string]$snapshot.AssemblyVersion
                serverPackageBytesAvailable = [bool]$snapshot.ServerPackageBytesAvailable
                exactInstalledPackageBytesVerified = $false
                preflightTopology = $journal.preflightTopology
                packageTopologyPredicates = $predicates
                securityBaselineSha256 = [string]$snapshot.SecurityBaselineSha256
                protectedBaselineSha256 = $protectedBaselineHash
                rollbackArtifactSha256 = [string]$rollbackArtifact.Sha256
                rollbackAssemblySha256 = [string]$rollbackArtifact.DllSha256
                configurationClassification = [string]$configurationReconciliation.Classification
                normalBusinessConfiguration = $configurationReconciliation.RecoveryConfiguration
                finalClassification = $classification
                packageDispatchCountThisRun = 0
                configurationDispatchCountThisRun = 0
                networkOperations = [int]($script:ReadRequestCount + $script:PacIdentityCheckCount)
            }
            Write-NewJournal -Path $ReconciliationOutputPath -Journal $reconciliation
            if ((Get-Sha256FromBytes -Bytes (
                    [IO.File]::ReadAllBytes([IO.Path]::GetFullPath($JournalPath))
                )) -cne $sourceJournalSha256) {
                Stop-PackageUpdater 'PACKAGE_SOURCE_JOURNAL_CHANGED'
            }
            $reconciliationOutputHash = (Get-FileHash -LiteralPath $ReconciliationOutputPath `
                -Algorithm SHA256).Hash.ToLowerInvariant()
            return [pscustomobject]@{
                Result = $classification
                Classification = $classification
                DispatchCount = [int]$journal.dispatchCount
                CurrentRunDispatchCount = 0
                ConfigurationDispatchCount = 0
                RetryCount = 0
                ReadOnlyRequestCount = $script:ReadRequestCount
                PacVersionCheckCount = $script:PacVersionCheckCount
                PacIdentityCheckCount = $script:PacIdentityCheckCount
                NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount
                ReconciliationOutputPath = [IO.Path]::GetFullPath($ReconciliationOutputPath)
                ReconciliationOutputSha256 = $reconciliationOutputHash
                SourceJournalSha256Before = $sourceJournalSha256
                SourceJournalSha256After = $sourceJournalSha256
                ServerPackageBytesAvailable = [bool]$snapshot.ServerPackageBytesAvailable
                ExactInstalledPackageBytesVerified = $false
                Topology = $predicates
                JournalWritten = $false
                ReconciliationOutputWritten = $true
            }
        } else {
            $journal.finalClassification = 'READ_ONLY_RECONCILIATION_COMPLETE_OUTCOME_STILL_AMBIGUOUS'
        }
        $journal.reconciliation = $predicates
        Save-ExistingJournal -Path $JournalPath -Journal $journal
        return [pscustomobject]@{
            Result = $journal.finalClassification
            DispatchCount = [int]$journal.dispatchCount
            CurrentRunDispatchCount = 0
            RetryCount = 0
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            PacIdentityCheckCount = $script:PacIdentityCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount
            Topology = $predicates
        }
    }

    $packages = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
    $package = Resolve-PackageMatch -Rows $packages -UniqueName $ExpectedPackageUniqueName
    $packageCount = @(Get-PagedRows -Path 'pluginpackages?$select=pluginpackageid').Count
    $before = Get-TopologySnapshot -PackageRow $package -PackageCountBefore $packageCount -Before $null
    Assert-PreflightTopology -Snapshot $before
    if ($TargetProfile -ceq 'DEV' -or ($TargetProfile -ceq 'PROD' -and $AssemblyOnlyPatch)) {
        $null = Assert-DevelopmentDeploymentBaseline -PackageSnapshot $before
    }

    $journal = New-PackageUpdaterJournal -Profile $TargetProfile `
        -UniqueName $ExpectedPackageUniqueName -ArtifactSha256 $artifact.Sha256 `
        -EnvironmentId $ExpectedEnvironmentId -OrganizationId $ExpectedOrganizationId `
        -DevelopmentSourceAheadOfFrozenRelease ([bool]$DevelopmentSourceAheadOfFrozenRelease)
    $journal.packageRecordIdentitySha256 = $before.PackageIdFingerprint
    $journal.preflightTopology = [ordered]@{
        packageRecordIdentitySha256 = $before.PackageIdFingerprint
        packageVersion = [string]$before.PackageVersion
        assemblyVersion = [string]$before.AssemblyVersion
        modifiedOn = ([DateTimeOffset]$before.ModifiedOn).ToUniversalTime().ToString('o')
        packageAssemblyIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($before.AssemblyId.ToLowerInvariant()))
        handlerTypeIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($before.HandlerTypeId.ToLowerInvariant()))
        apiMetadataSha256 = $before.ApiMetadataSha256
        legacyAssemblyIdentitySha256 = Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($before.LegacyAssemblyId.ToLowerInvariant()))
        legacyAssemblySha256 = $before.LegacyAssemblySha256
        packageCount = $before.PackageCount
        predicates = Get-SanitizedTopologyPredicates -Snapshot $before
    }
    if ($AssemblyOnlyPatch) {
        $journal.preflightTopology.securityBaselineSha256 = $before.SecurityBaselineSha256
        $journal.assemblyOnlyPatch = $true
        $fresh = Invoke-DataverseGet -Path "pluginpackages($($before.PackageId))?`$select=pluginpackageid,modifiedon"
        if (-not (Test-PackageModifiedOnMatchesBaseline -CurrentModifiedOn $fresh.modifiedon `
                -BaselineModifiedOn $before.ModifiedOn) -or
            (Get-FileHash -LiteralPath $ArtifactPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $artifact.Sha256) {
            Stop-PackageUpdater 'PACKAGE_MODIFIED_SINCE_BASELINE'
        }
        Assert-UnchangedPatchSecurity -Snapshot (Get-UnchangedSecuritySnapshot)
    } elseif (Test-SecurityPreservingDevelopmentUpdate) {
        $journal.preflightTopology.securityBaselineSha256 = $before.SecurityBaselineSha256
        $journal.preflightTopology.normalCreateGate = [string]$before.NormalCreateGate
        $fresh = Invoke-DataverseGet -Path "pluginpackages($($before.PackageId))?`$select=pluginpackageid,modifiedon"
        if (-not (Test-PackageModifiedOnMatchesBaseline -CurrentModifiedOn $fresh.modifiedon `
                -BaselineModifiedOn $before.ModifiedOn) -or
            (Get-FileHash -LiteralPath $ArtifactPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $artifact.Sha256) {
            Stop-PackageUpdater 'PACKAGE_MODIFIED_SINCE_BASELINE'
        }
        Assert-UnchangedPatchSecurity -Snapshot (Get-UnchangedSecuritySnapshot) `
            -ExpectedSha256 ([string]$script:Manifest.securityPreservingUpdate.securityBaselineSha256)
    }

    if ($TargetProfile -ceq 'PROD' -and $Mode -ceq 'Apply') {
        if ($null -eq $rollbackArtifact) {
            Stop-PackageUpdater 'PACKAGE_ROLLBACK_ARTIFACT_VALIDATION_FAILED'
        }
        $baseline = Get-Content -LiteralPath $ExpectedDevelopmentBaselinePath -Raw | ConvertFrom-Json
        $previousConfiguration = Get-NormalBusinessConfiguration
        $configuration = $before.NormalBusinessConfiguration
        if ($baseline.Classification -cne 'PRODUCTION' -or
            [string]$baseline.NormalCreateGate -cne $previousConfiguration.Value -or
            -not (Test-NormalBusinessConfiguration -Value $previousConfiguration.Value -Version 'v1') -or
            [string]::IsNullOrWhiteSpace($previousConfiguration.ETag) -or
            $previousConfiguration.ETag -ceq '*' -or
            $previousConfiguration.ValueSha256 -cne [string]$configuration.ValueSha256 -or
            (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($previousConfiguration.ValueRecordId))) -cne
                [string]$configuration.ValueRecordIdentitySha256 -or
            (Get-Sha256FromBytes -Bytes ([Text.Encoding]::UTF8.GetBytes($previousConfiguration.DefinitionId))) -cne
                [string]$configuration.DefinitionIdentitySha256) {
            Stop-PackageUpdater 'PACKAGE_CONFIGURATION_PREFLIGHT_FAILED'
        }
        $journal.rollbackArtifactSha256 = $rollbackArtifact.Sha256
        $journal.rollbackAssemblySha256 = $rollbackArtifact.DllSha256
        $journal.protectedBaselineSha256 = (Get-FileHash -LiteralPath $ExpectedDevelopmentBaselinePath `
            -Algorithm SHA256).Hash.ToLowerInvariant()
        $journal.normalBusinessConfiguration = [ordered]@{
            previousValueProtected = Protect-LocalConfigurationValue -Value $previousConfiguration.Value
            previousValueSha256 = $previousConfiguration.ValueSha256
            previousValueEtagSha256 = Get-Sha256FromBytes -Bytes (
                [Text.Encoding]::UTF8.GetBytes($previousConfiguration.ETag)
            )
            valueRecordIdentitySha256 = $configuration.ValueRecordIdentitySha256
            definitionIdentitySha256 = $configuration.DefinitionIdentitySha256
            policySha256 = $normalPolicy.Sha256
            activationState = 'NOT_DISPATCHED'
            recoveryState = 'NOT_DISPATCHED'
        }
    }

    $arguments = New-PacPluginPushArguments `
        -NormalizedOrganizationUrl (ConvertTo-NormalizedOrganizationUrl -Value $OrganizationUrl) `
        -ExistingPackageId $before.PackageId -PackageFile $artifact.FullPath
    $state = Invoke-OneShotDispatchStateMachine -Path $JournalPath -Journal $journal `
        -Dispatch { Invoke-PacPluginPush -Executable $PacPath -Arguments $arguments } `
        -Reconcile {
            $afterRows = @(Get-PagedRows -Path "pluginpackages?`$select=pluginpackageid,name,uniquename,version,modifiedon&`$filter=uniquename eq '$ExpectedPackageUniqueName'")
            $afterPackage = Resolve-PackageMatch -Rows $afterRows -UniqueName $ExpectedPackageUniqueName
            $after = Get-TopologySnapshot -PackageRow $afterPackage -PackageCountBefore $before.PackageCount -Before $before
            if ($AssemblyOnlyPatch -or (Test-SecurityPreservingDevelopmentUpdate)) {
                $security = Get-UnchangedSecuritySnapshot
                Assert-UnchangedPatchSecurity -Snapshot $security
                $after | Add-Member -NotePropertyName SecurityBaselineSha256 -NotePropertyValue $security.Sha256
                $after | Add-Member -NotePropertyName SecurityBaselineUnchanged -NotePropertyValue $true
            }
            if ($TargetProfile -ceq 'PROD' -and $AssemblyOnlyPatch) {
                Assert-ProductionPostPatchBaseline -Snapshot $after
            }
            $after
        }
    if ($state.Result -ceq 'DEPLOYMENT_CONFIRMED') {
        $state | Add-Member -NotePropertyName Topology -NotePropertyValue (Get-Content -LiteralPath $JournalPath -Raw | ConvertFrom-Json).reconciliation
    }
    if ($TargetProfile -ceq 'PROD' -and $Mode -ceq 'Apply' -and
        $state.Result -ceq 'DEPLOYMENT_CONFIRMED') {
        $configurationState = Set-NormalBusinessConfiguration `
            -TargetValue $normalPolicy.Value `
            -ExpectedCurrentSha256 ([string]$journal.normalBusinessConfiguration.previousValueSha256) `
            -Phase activation -Journal $journal -JournalPath $JournalPath
        if ($configurationState.Result -cne 'V2_CONFIGURATION_VERIFIED') {
            return [pscustomobject]@{
                Result = $configurationState.Result
                PackageResult = $state.Result
                DispatchCount = [int]$state.DispatchCount
                ConfigurationDispatchCount = [int]$configurationState.DispatchCount
                RetryCount = 0
                JournalWritten = $true
                RawConfigurationLogged = $false
            }
        }
        return [pscustomobject]@{
            Result = 'CORE_1_0_16_AND_V2_CONFIGURATION_CONFIRMED'
            PackageResult = $state.Result
            PackageSha256 = $artifact.Sha256
            ConfigurationSha256 = $normalPolicy.Sha256
            DispatchCount = [int]$state.DispatchCount
            ConfigurationDispatchCount = [int]$configurationState.DispatchCount
            RetryCount = 0
            JournalWritten = $true
            RawConfigurationLogged = $false
        }
    }
    $state
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        Invoke-PackageUpdaterMain
    } catch {
        $code = [string]$_.Exception.Message
        if ($code -notmatch '^[A-Z0-9_]+$') { $code = 'PACKAGE_UPDATER_INTERNAL_FAILURE' }
        $result = if ($script:DispatchCount -gt 0 -or
            $script:ConfigurationDispatchCount -gt 0 -or $script:PriorDispatchCount -gt 0) {
            'DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION'
        } elseif ($code -in @(
            'PACKAGE_UPDATE_REJECTED',
            'DEPLOYMENT_CONFIRMED',
            'PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED',
            'READ_ONLY_RECONCILIATION_COMPLETE_OUTCOME_STILL_AMBIGUOUS'
        )) { $code } else { 'DEPLOYMENT_NOT_DISPATCHED' }
        [pscustomobject]@{
            Result = $result
            FailureCode = $code
            DispatchCount = $script:DispatchCount
            PriorDispatchCount = $script:PriorDispatchCount
            RetryCount = 0
            ReadOnlyRequestCount = $script:ReadRequestCount
            PacVersionCheckCount = $script:PacVersionCheckCount
            PacIdentityChecks = $script:PacIdentityCheckCount
            NetworkOperations = $script:ReadRequestCount + $script:PacIdentityCheckCount + $script:DispatchCount
            CredentialsLogged = $false
            RawFaultTextLogged = $false
            ConfigurationDispatchCount = $script:ConfigurationDispatchCount
        }
        exit 1
    }
}
