#requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$manifestPath = Join-Path $root 'docs/P0_RUNTIME_RELEASE_QUALIFICATION_E03.json'
$scriptPath = Join-Path $root 'scripts/Test-BsoRsReleaseQualification.ps1'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$fixture = Join-Path ([IO.Path]::GetTempPath()) "bso-rs-e03-$([guid]::NewGuid().ToString('N'))"
$evidenceRoot = Join-Path $fixture 'evidence'
$evidencePath = Join-Path $evidenceRoot 'qualification.json'
$evidenceSignaturePath = Join-Path $evidenceRoot 'qualification.p7s'
$checkCount = 0

function Assert-Test([bool]$Condition, [string]$Name) {
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:checkCount++
}

function Write-CmsSignature([string]$ContentPath, [string]$SignaturePath) {
    $content = [IO.File]::ReadAllBytes($ContentPath)
    $cms = [System.Security.Cryptography.Pkcs.SignedCms]::new(
        [System.Security.Cryptography.Pkcs.ContentInfo]::new($content), $true)
    $signer = [System.Security.Cryptography.Pkcs.CmsSigner]::new($script:certificate)
    $signer.IncludeOption = [Security.Cryptography.X509Certificates.X509IncludeOption]::EndCertOnly
    $cms.ComputeSignature($signer)
    [IO.File]::WriteAllBytes($SignaturePath, $cms.Encode())
}

function Save-Evidence {
    $json = ConvertTo-Json -InputObject $script:evidence -Depth 20
    [IO.File]::WriteAllText($evidencePath, $json + "`n", [Text.UTF8Encoding]::new($false))
    Write-CmsSignature $evidencePath $evidenceSignaturePath
}

function Invoke-Qualification([string]$Thumbprint = $script:certificate.Thumbprint) {
    $output = @(& pwsh -NoLogo -NoProfile -File $scriptPath `
        -EvidencePath $evidencePath `
        -EvidenceSignaturePath $evidenceSignaturePath `
        -TrustedSignerThumbprint $Thumbprint 2>$null)
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = [string]::Join("`n", $output) }
}

function New-EvidenceFixture {
    if (Test-Path -LiteralPath $evidenceRoot) {
        Remove-Item -LiteralPath $evidenceRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $evidenceRoot -Force | Out-Null
    $sourceHeads = [ordered]@{
        pr46Dependency = $manifest.createdFrom.pr46Dependency
        pr48Baseline = $manifest.createdFrom.pr48Baseline
        pr54Head = $manifest.createdFrom.pr54Head
        pr58Head = $manifest.createdFrom.pr58Head
        pr60Head = $manifest.createdFrom.pr60Head
        mainBaseline = $manifest.createdFrom.mainBaseline
    }
    $tracks = [Collections.Generic.List[object]]::new()
    foreach ($track in $manifest.tracks) {
        $trackRoot = Join-Path $evidenceRoot $track.id
        New-Item -ItemType Directory -Path $trackRoot -Force | Out-Null
        $inventory = [ordered]@{
            components = @($track.components)
            stagedResources = @($track.stagedInventory)
        }
        $inventoryPath = Join-Path $trackRoot 'component-inventory.json'
        [IO.File]::WriteAllText(
            $inventoryPath,
            (ConvertTo-Json -InputObject $inventory -Depth 5) + "`n",
            [Text.UTF8Encoding]::new($false))
        $proofs = [Collections.Generic.List[object]]::new()
        $requiredKinds = switch ($track.id) {
            'manual-scheduling-console' {
                @('installedBaseline', 'componentInventory', 'targetPreflight', 'rollback', 'businessSmoke')
                break
            }
            'readonly-freebusy' {
                @('installedBaseline', 'componentInventory', 'targetPreflight', 'rollback', 'businessSmoke',
                    'trustedIdentity', 'apiDiff')
                break
            }
            'booking-runtime' {
                @('installedBaseline', 'componentInventory', 'targetPreflight', 'rollback', 'businessSmoke',
                    'schemaApproval', 'authorizationApproval', 'registrationInventory')
                break
            }
        }
        foreach ($kind in $requiredKinds) {
            $proofPath = if ($kind -ceq 'componentInventory') {
                $inventoryPath
            } else {
                $path = Join-Path $trackRoot "$kind.json"
                [IO.File]::WriteAllText($path, "{`"proof`":`"$kind`",`"synthetic`":true}`n",
                    [Text.UTF8Encoding]::new($false))
                $path
            }
            $proofs.Add([ordered]@{
                kind = $kind
                path = [IO.Path]::GetRelativePath($evidenceRoot, $proofPath).Replace('\', '/')
                sha256 = (Get-FileHash -LiteralPath $proofPath -Algorithm SHA256).Hash.ToLowerInvariant()
            })
        }
        $artifactPath = Join-Path $trackRoot 'candidate.artifact'
        [IO.File]::WriteAllText($artifactPath, "synthetic-only-$($track.id)", [Text.UTF8Encoding]::new($false))
        $artifactSignaturePath = "$artifactPath.p7s"
        Write-CmsSignature $artifactPath $artifactSignaturePath
        $tracks.Add([ordered]@{
            id = $track.id
            status = 'PASS'
            proofs = @($proofs)
            artifacts = @([ordered]@{
                path = [IO.Path]::GetRelativePath($evidenceRoot, $artifactPath).Replace('\', '/')
                sha256 = (Get-FileHash -LiteralPath $artifactPath -Algorithm SHA256).Hash.ToLowerInvariant()
                signaturePath = [IO.Path]::GetRelativePath($evidenceRoot, $artifactSignaturePath).Replace('\', '/')
            })
        })
    }
    $script:evidence = [ordered]@{
        evidenceVersion = 1
        deploymentEligible = $false
        peerHeadsIntegrated = $false
        sourceHeads = $sourceHeads
        runtimeGates = [ordered]@{
            isOperational = $false
            stage2Enabled = $false
            terminalDispatchEnabled = $false
            bookingApiRegistered = $false
            bookingKeysActive = $false
            bookingFlowActive = $false
        }
        tracks = @($tracks)
    }
    Save-Evidence
}

try {
    Add-Type -AssemblyName System.Security.Cryptography.Pkcs
    $rsa = [Security.Cryptography.RSA]::Create(2048)
    $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
        'CN=synthetic release qualification test',
        $rsa,
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $script:certificate = $request.CreateSelfSigned(
        [DateTimeOffset]::UtcNow.AddMinutes(-5),
        [DateTimeOffset]::UtcNow.AddDays(1))

    $plan = @(& pwsh -NoLogo -NoProfile -File $scriptPath -PlanOnly)
    Assert-Test ($LASTEXITCODE -eq 0) 'Plan-only execution succeeds'
    $planResult = [string]::Join("`n", $plan) | ConvertFrom-Json
    Assert-Test ($planResult.Result -ceq 'OFFLINE_PLAN_ONLY' -and
        $planResult.DeploymentEligible -eq $false -and
        $planResult.Tracks.Count -eq 3) 'Plan is complete but never deployment eligible'
    Assert-Test (@($planResult.Tracks | Where-Object Id -ceq 'manual-scheduling-console').Components.Count -eq 3) `
        'Console delta is exactly three changed resources'
    $consolePlan = @($planResult.Tracks | Where-Object Id -ceq 'manual-scheduling-console')[0]
    Assert-Test ($consolePlan.StagedInventory.Count -eq 6 -and
        $consolePlan.StagedInventory -contains 'candidate-console.css') `
        'Console stage consumes the CSS-inclusive six-resource PR60 inventory'

    New-EvidenceFixture
    $valid = Invoke-Qualification
    Assert-Test ($valid.ExitCode -eq 1) 'Complete synthetic evidence remains blocked by policy'
    $validResult = $valid.Output | ConvertFrom-Json
    Assert-Test ($validResult.Result -ceq 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED' -and
        $validResult.DeploymentEligible -eq $false -and $validResult.Tracks.Count -eq 3) `
        'Synthetic signatures validate evidence without authorizing release'

    $savedHeads = $script:evidence.sourceHeads.pr58Head
    $script:evidence.sourceHeads.pr58Head = '0000000000000000000000000000000000000000'
    Save-Evidence
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Stale current-source pin is rejected'
    $script:evidence.sourceHeads.pr58Head = $savedHeads
    Save-Evidence

    $script:evidence.runtimeGates.stage2Enabled = $true
    Save-Evidence
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Accidental Stage 2 enablement is rejected'
    $script:evidence.runtimeGates.stage2Enabled = $false
    Save-Evidence

    $freeBusy = @($script:evidence.tracks | Where-Object id -ceq 'readonly-freebusy')[0]
    $freeBusy.proofs = @($freeBusy.proofs | Where-Object kind -cne 'trustedIdentity')
    Save-Evidence
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Missing trusted identity evidence is rejected'
    New-EvidenceFixture

    $consoleInventoryProof = @($script:evidence.tracks[0].proofs | Where-Object kind -ceq 'componentInventory')[0]
    $consoleInventoryPath = Join-Path $evidenceRoot $consoleInventoryProof.path
    $inventory = Get-Content -LiteralPath $consoleInventoryPath -Raw | ConvertFrom-Json
    $inventory.components += 'os_/bso/unexpected.js'
    [IO.File]::WriteAllText($consoleInventoryPath, (ConvertTo-Json $inventory -Depth 5) + "`n",
        [Text.UTF8Encoding]::new($false))
    $consoleInventoryProof.sha256 = (Get-FileHash -LiteralPath $consoleInventoryPath -Algorithm SHA256).Hash.ToLowerInvariant()
    Save-Evidence
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Extra component in inventory is rejected'
    New-EvidenceFixture

    $runtimeArtifactPath = Join-Path $evidenceRoot $script:evidence.tracks[2].artifacts[0].path
    [IO.File]::AppendAllText($runtimeArtifactPath, 'tampered')
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Tampered artifact is rejected'
    New-EvidenceFixture

    $runtimeSignaturePath = Join-Path $evidenceRoot $script:evidence.tracks[2].artifacts[0].signaturePath
    [IO.File]::AppendAllText($runtimeSignaturePath, 'tampered')
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Tampered detached artifact signature is rejected'
    New-EvidenceFixture

    $proof = $script:evidence.tracks[0].proofs[0]
    $proof.path = '../outside.json'
    Save-Evidence
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Unsafe evidence path is rejected'
    New-EvidenceFixture

    [IO.File]::WriteAllText($evidencePath, 'tampered after signing', [Text.UTF8Encoding]::new($false))
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Tampered signed evidence manifest is rejected'
    New-EvidenceFixture

    $extraPath = Join-Path $evidenceRoot 'unexpected.txt'
    [IO.File]::WriteAllText($extraPath, 'synthetic', [Text.UTF8Encoding]::new($false))
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Extra evidence-root file is rejected'
    Remove-Item -LiteralPath $extraPath

    $extraDirectory = Join-Path $evidenceRoot 'unexpected-directory'
    New-Item -ItemType Directory -Path $extraDirectory | Out-Null
    Assert-Test ((Invoke-Qualification).Output -notmatch 'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') `
        'Extra evidence-root directory is rejected'
    Remove-Item -LiteralPath $extraDirectory

    $wrongThumbprint = ('0' * 40)
    Assert-Test ((Invoke-Qualification -Thumbprint $wrongThumbprint).Output -notmatch
        'OFFLINE_EVIDENCE_VERIFIED_RELEASE_BLOCKED') 'Untrusted signer pin is rejected'

    Write-Output "Release qualification: $checkCount checks passed"
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
